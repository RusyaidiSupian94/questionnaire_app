using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Endpoints;

public static class InvitationEndpoints
{
    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/batches/{batchId:int}").RequireAuthorization("Admin").WithTags("Invitations");

        g.MapGet("/invitations", async (int batchId, AppDbContext db, AccountService accounts) =>
        {
            if (!await db.Batches.AnyAsync(b => b.Id == batchId)) return Results.NotFound();

            var invs = await db.BatchInvitations.Where(i => i.BatchId == batchId)
                .Include(i => i.User).ThenInclude(u => u!.Employee).ThenInclude(e => e!.Department)
                .Include(i => i.User).ThenInclude(u => u!.Employee).ThenInclude(e => e!.Position)
                .ToListAsync();
            var subs = await db.Submissions.Where(s => s.BatchId == batchId)
                .ToDictionaryAsync(s => s.UserId);

            var rows = invs.OrderBy(i => i.User!.Employee!.Name).Select(i =>
            {
                subs.TryGetValue(i.UserId, out var s);
                var e = i.User!.Employee!;
                return new
                {
                    i.Id,
                    employeeId = e.Id,
                    employeeNo = e.EmployeeNo,
                    name = e.Name,
                    email = e.Email,
                    department = e.Department?.Name,
                    position = e.Position?.Name,
                    i.SentAt,
                    i.LastRemindedAt,
                    status = s == null ? "not_started" : s.Status,   // not_started | draft | submitted
                    submittedAt = s?.SubmittedAt,
                    link = accounts.RespondLink(i.Token)
                };
            });
            return Results.Ok(rows);
        });

        g.MapPost("/invitations", async (int batchId, InvitationRequest r, AppDbContext db) =>
        {
            if (!await db.Batches.AnyAsync(b => b.Id == batchId)) return Results.NotFound();

            var q = db.Employees.Where(e => e.IsActive);
            if (r.All != true)
            {
                var eIds = r.EmployeeIds ?? new List<int>();
                var dIds = r.DepartmentIds ?? new List<int>();
                var pIds = r.PositionIds ?? new List<int>();
                if (eIds.Count + dIds.Count + pIds.Count == 0)
                    return Results.BadRequest(new { message = "Pilih employee, department, position atau semua." });
                q = q.Where(e => eIds.Contains(e.Id) || dIds.Contains(e.DepartmentId) || pIds.Contains(e.PositionId));
            }

            var userIds = await q.Select(e => e.UserId).ToListAsync();
            var already = (await db.BatchInvitations.Where(i => i.BatchId == batchId).Select(i => i.UserId).ToListAsync()).ToHashSet();
            var added = 0;
            foreach (var uid in userIds.Where(u => !already.Contains(u)))
            {
                db.BatchInvitations.Add(new BatchInvitation { BatchId = batchId, UserId = uid, Token = AccountService.NewToken() });
                added++;
            }
            await db.SaveChangesAsync();
            return Results.Ok(new { added, skippedExisting = userIds.Count - added });
        });

        g.MapDelete("/invitations/{id:int}", async (int batchId, int id, AppDbContext db) =>
        {
            var inv = await db.BatchInvitations.FirstOrDefaultAsync(i => i.Id == id && i.BatchId == batchId);
            if (inv == null) return Results.NotFound();
            if (await db.Submissions.AnyAsync(s => s.BatchId == batchId && s.UserId == inv.UserId))
                return Results.Conflict(new { message = "Responden ini sudah mula menjawab." });
            db.BatchInvitations.Remove(inv);
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Jemputan dibuang." });
        });

        g.MapPost("/send", async (int batchId, SendEmailRequest r, ClaimsPrincipal me, AppDbContext db,
            EmailService email, AccountService accounts, IConfiguration cfg) =>
        {
            if (r.Type is not ("invite" or "reminder"))
                return Results.BadRequest(new { message = "Jenis mesti 'invite' atau 'reminder'." });
            var batch = await db.Batches.FirstOrDefaultAsync(b => b.Id == batchId);
            if (batch == null) return Results.NotFound();
            if (batch.Status != "active")
                return Results.Conflict(new { message = "Batch mesti berstatus aktif untuk menghantar email." });

            var invs = await db.BatchInvitations.Where(i => i.BatchId == batchId)
                .Include(i => i.User).ThenInclude(u => u!.Employee).ToListAsync();
            if (r.InvitationIds is { Count: > 0 }) invs = invs.Where(i => r.InvitationIds.Contains(i.Id)).ToList();

            if (r.Type == "reminder")
            {
                var submittedUsers = (await db.Submissions
                    .Where(s => s.BatchId == batchId && s.Status == "submitted").Select(s => s.UserId).ToListAsync()).ToHashSet();
                invs = invs.Where(i => !submittedUsers.Contains(i.UserId)).ToList();
            }

            var sent = 0;
            var errors = new List<string>();
            var senderId = me.UserId();
            foreach (var inv in invs)
            {
                var emp = inv.User!.Employee!;
                var vars = new Dictionary<string, string>
                {
                    ["name"] = emp.Name,
                    ["batch_title"] = batch.Title,
                    ["end_at"] = FormatDate(batch.EndAt, cfg),
                    ["link"] = accounts.RespondLink(inv.Token)
                };
                var (ok, error, content) = await email.SendTemplateAsync(batchId, r.Type, inv.User.Email, emp.Name, vars);
                if (content != null)
                {
                    db.EmailLogs.Add(new EmailLog
                    {
                        EmailContentId = content.Id,
                        BatchId = batchId,
                        UserId = inv.UserId,
                        Status = ok ? "sent" : "failed",
                        Error = error,
                        SentBy = senderId
                    });
                }
                if (ok)
                {
                    sent++;
                    if (r.Type == "invite") inv.SentAt = DateTime.UtcNow;
                    else inv.LastRemindedAt = DateTime.UtcNow;
                }
                else errors.Add($"{emp.Email}: {error}");
                await db.SaveChangesAsync();
            }
            return Results.Ok(new { total = invs.Count, sent, failed = errors.Count, errors });
        });
    }

    public static string FormatDate(DateTime? utc, IConfiguration cfg)
    {
        if (utc == null) return "-";
        var d = DateTime.SpecifyKind(utc.Value, DateTimeKind.Utc);
        try
        {
            var tz = TimeZoneInfo.FindSystemTimeZoneById(cfg["App:TimeZone"] ?? "Asia/Kuala_Lumpur");
            return TimeZoneInfo.ConvertTimeFromUtc(d, tz).ToString("dd/MM/yyyy HH:mm");
        }
        catch (TimeZoneNotFoundException)
        {
            return d.ToString("dd/MM/yyyy HH:mm") + " UTC";
        }
        catch (InvalidTimeZoneException)
        {
            return d.ToString("dd/MM/yyyy HH:mm") + " UTC";
        }
    }
}
