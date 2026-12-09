using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Endpoints;

public static class EmailEndpoints
{
    private static readonly string[] Types = ["invite", "reminder", "thanks", "set_password"];

    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/email").RequireAuthorization("Admin").WithTags("Email");

        // ---- SMTP config (the password is never returned)
        g.MapGet("/config", async (AppDbContext db) =>
        {
            var c = await db.EmailConfigs.FirstOrDefaultAsync();
            if (c == null) return Results.Ok(new { configured = false });
            return Results.Ok(new
            {
                configured = true,
                c.SmtpHost, c.SmtpPort, c.Username, c.FromEmail, c.FromName, c.UseTls,
                hasPassword = !string.IsNullOrEmpty(c.PasswordEncrypted)
            });
        });

        g.MapPut("/config", async (EmailConfigRequest r, AppDbContext db, EmailService email) =>
        {
            if (string.IsNullOrWhiteSpace(r.SmtpHost) || r.SmtpPort is < 1 or > 65535 || string.IsNullOrWhiteSpace(r.FromEmail))
                return Results.BadRequest(new { message = "SMTP host, port dan email penghantar diperlukan." });

            var c = await db.EmailConfigs.FirstOrDefaultAsync();
            if (c == null)
            {
                c = new EmailConfig { Id = 1 };
                db.EmailConfigs.Add(c);
            }
            c.SmtpHost = r.SmtpHost.Trim();
            c.SmtpPort = r.SmtpPort;
            c.Username = string.IsNullOrWhiteSpace(r.Username) ? null : r.Username.Trim();
            c.FromEmail = r.FromEmail.Trim();
            c.FromName = r.FromName?.Trim();
            c.UseTls = r.UseTls;
            if (!string.IsNullOrEmpty(r.Password)) c.PasswordEncrypted = email.Protect(r.Password);   // blank = keep current
            if (c.Username == null) c.PasswordEncrypted = null;
            c.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Konfigurasi disimpan." });
        });

        g.MapPost("/test", async (TestEmailRequest r, EmailService email) =>
        {
            if (string.IsNullOrWhiteSpace(r.To) || !r.To.Contains('@'))
                return Results.BadRequest(new { message = "Alamat email tidak sah." });
            var (ok, error) = await email.SendAsync(r.To.Trim(), r.To.Trim(), "Ujian email soal selidik",
                "<p>Email ujian berjaya dihantar.</p>");
            return ok ? Results.Ok(new { message = "Email ujian dihantar." })
                      : Results.BadRequest(new { message = error });
        });

        // ---- templates: default (batchId null) plus the batch override, if a batchId is given
        g.MapGet("/contents", async (AppDbContext db, int? batchId) =>
        {
            var list = await db.EmailContents
                .Where(c => c.BatchId == null || c.BatchId == batchId)
                .OrderBy(c => c.Type).ThenBy(c => c.BatchId)
                .Select(c => new { c.Id, c.BatchId, c.Type, c.Subject, c.Body })
                .ToListAsync();
            return Results.Ok(list);
        });

        g.MapPut("/contents", async (EmailContentRequest r, AppDbContext db) =>
        {
            if (!Types.Contains(r.Type)) return Results.BadRequest(new { message = "Jenis template tidak sah." });
            if (string.IsNullOrWhiteSpace(r.Subject) || string.IsNullOrWhiteSpace(r.Body))
                return Results.BadRequest(new { message = "Subjek dan kandungan diperlukan." });
            if (r.BatchId != null && !await db.Batches.AnyAsync(b => b.Id == r.BatchId))
                return Results.NotFound();

            var c = await db.EmailContents.FirstOrDefaultAsync(x => x.BatchId == r.BatchId && x.Type == r.Type);
            if (c == null)
            {
                c = new EmailContent { BatchId = r.BatchId, Type = r.Type };
                db.EmailContents.Add(c);
            }
            c.Subject = r.Subject.Trim();
            c.Body = r.Body;
            c.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Results.Ok(new { c.Id });
        });

        // Only batch overrides can be removed; the defaults stay.
        g.MapDelete("/contents/{id:int}", async (int id, AppDbContext db) =>
        {
            var c = await db.EmailContents.FirstOrDefaultAsync(x => x.Id == id);
            if (c == null) return Results.NotFound();
            if (c.BatchId == null) return Results.BadRequest(new { message = "Template default tidak boleh dipadam." });
            if (await db.EmailLogs.AnyAsync(l => l.EmailContentId == id))
                return Results.Conflict(new { message = "Template ini sudah digunakan dalam log email." });
            db.EmailContents.Remove(c);
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Template dipadam." });
        });

        g.MapGet("/logs", async (AppDbContext db, int? batchId, int? take) =>
        {
            var q = db.EmailLogs.AsQueryable();
            if (batchId != null) q = q.Where(l => l.BatchId == batchId);
            var n = Math.Clamp(take ?? 200, 1, 1000);
            var rows = await (
                from l in q
                join u in db.Users on l.UserId equals u.Id
                join c in db.EmailContents on l.EmailContentId equals c.Id
                orderby l.SentAt descending
                select new { l.Id, l.BatchId, to = u.Email, type = c.Type, l.Status, l.Error, l.SentAt }
            ).Take(n).ToListAsync();
            return Results.Ok(rows);
        });
    }
}

public record TestEmailRequest(string To);
