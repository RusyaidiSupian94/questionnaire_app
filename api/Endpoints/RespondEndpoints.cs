using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Endpoints;

/// <summary>Endpoints used by the logged-in employee who opened the link from the email.</summary>
public static class RespondEndpoints
{
    private const int MaxTextLength = 4000;

    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/respond").RequireAuthorization().WithTags("Respond");
        g.MapGet("/mine", Mine);
        g.MapGet("/{token}", Get);
        g.MapPut("/{token}", Save);
    }

    private record Resolved(BatchInvitation Invitation, Batch Batch, Employee Employee, bool CanEdit);

    /// <summary>Checks that the token exists, belongs to the logged-in user, and that user's email still matches the employee record.</summary>
    private static async Task<(IResult? Error, Resolved? Value)> ResolveAsync(string token, ClaimsPrincipal me, AppDbContext db)
    {
        var inv = await db.BatchInvitations.Include(i => i.Batch).FirstOrDefaultAsync(i => i.Token == token);
        if (inv?.Batch == null || inv.Batch.Status == "draft")
            return (Results.NotFound(new { message = "Pautan tidak dijumpai." }), null);

        var uid = me.UserId();
        if (inv.UserId != uid)
            return (Results.Json(new { message = "Pautan ini bukan untuk akaun anda. Sila log masuk dengan akaun yang dijemput." }, statusCode: 403), null);

        var emp = await db.Employees.Include(e => e.User).FirstOrDefaultAsync(e => e.UserId == uid);
        if (emp == null || !emp.IsActive || emp.User == null ||
            !string.Equals(emp.Email, emp.User.Email, StringComparison.OrdinalIgnoreCase))
            return (Results.Json(new { message = "Email akaun tidak sepadan dengan rekod pekerja." }, statusCode: 403), null);

        var now = DateTime.UtcNow;
        var b = inv.Batch;
        var canEdit = b.Status == "active" && (b.StartAt == null || now >= b.StartAt) && (b.EndAt == null || now <= b.EndAt);
        return (null, new Resolved(inv, b, emp, canEdit));
    }

    private static async Task<IResult> Mine(ClaimsPrincipal me, AppDbContext db)
    {
        var uid = me.UserId();
        var invs = await db.BatchInvitations.Where(i => i.UserId == uid && i.Batch!.Status != "draft")
            .Include(i => i.Batch).OrderByDescending(i => i.CreatedAt).ToListAsync();
        var subs = await db.Submissions.Where(s => s.UserId == uid).ToDictionaryAsync(s => s.BatchId);
        var now = DateTime.UtcNow;

        return Results.Ok(invs.Select(i =>
        {
            subs.TryGetValue(i.BatchId, out var s);
            var b = i.Batch!;
            return new
            {
                token = i.Token,
                batchId = b.Id,
                b.Title,
                b.EndAt,
                status = s == null ? "not_started" : s.Status,
                canEdit = b.Status == "active" && (b.StartAt == null || now >= b.StartAt) && (b.EndAt == null || now <= b.EndAt)
            };
        }));
    }

    private static async Task<IResult> Get(string token, ClaimsPrincipal me, AppDbContext db)
    {
        var (error, r) = await ResolveAsync(token, me, db);
        if (error != null) return error;

        var questions = await db.Questions.Where(q => q.BatchId == r!.Batch.Id && q.IsActive)
            .Include(q => q.Options).ThenInclude(o => o.Answer)
            .OrderBy(q => q.SortOrder).ThenBy(q => q.Id).ToListAsync();

        var sub = await db.Submissions.Include(s => s.Results)
            .FirstOrDefaultAsync(s => s.BatchId == r!.Batch.Id && s.UserId == me.UserId());

        var answers = (sub?.Results ?? new List<Result>()).GroupBy(x => x.QuestionId).Select(grp => new
        {
            questionId = grp.Key,
            answerIds = grp.Where(x => x.AnswerId != null).Select(x => x.AnswerId!.Value).ToList(),
            text = grp.Select(x => x.AnswerText).FirstOrDefault(t => t != null)
        });

        return Results.Ok(new
        {
            batch = new { r!.Batch.Id, r.Batch.Title, r.Batch.Description, r.Batch.EndAt, r.Batch.IsScored },
            canEdit = r.CanEdit,
            employee = new { r.Employee.Name, r.Employee.EmployeeNo },
            submission = sub == null ? null : new { sub.Status, sub.SubmittedAt },
            // Correct answers and scores are intentionally not sent to respondents.
            questions = questions.Select(q => new
            {
                q.Id, q.Text, q.Type, q.IsRequired,
                options = q.Options.OrderBy(o => o.SortOrder).Select(o => new { id = o.AnswerId, text = o.Answer!.Text })
            }),
            answers
        });
    }

    private static async Task<IResult> Save(string token, SaveResponseRequest req, ClaimsPrincipal me,
        AppDbContext db, EmailService email, AccountService accounts, IConfiguration cfg)
    {
        var (error, r) = await ResolveAsync(token, me, db);
        if (error != null) return error;
        if (!r!.CanEdit) return Results.Conflict(new { message = "Batch ini tidak lagi menerima jawapan." });

        var batch = r.Batch;
        var uid = me.UserId();
        var questions = await db.Questions.Where(q => q.BatchId == batch.Id && q.IsActive)
            .Include(q => q.Options).ToListAsync();
        var qById = questions.ToDictionary(q => q.Id);

        var items = new Dictionary<int, AnswerItem>();
        foreach (var a in req.Answers ?? new List<AnswerItem>())
        {
            if (!qById.ContainsKey(a.QuestionId))
                return Results.BadRequest(new { message = $"Soalan {a.QuestionId} tidak tergolong dalam batch ini." });
            items[a.QuestionId] = a;
        }

        var existing = await db.Submissions.FirstOrDefaultAsync(s => s.BatchId == batch.Id && s.UserId == uid);
        var wasSubmitted = existing?.Status == "submitted";
        var mustBeComplete = req.Submit || wasSubmitted;

        var newResults = new List<Result>();
        var problems = new List<string>();
        double total = 0;

        foreach (var q in questions)
        {
            items.TryGetValue(q.Id, out var item);
            var ids = (item?.AnswerIds ?? new List<int>()).Distinct().ToList();
            var text = item?.Text?.Trim();
            var optionByAnswer = q.Options.ToDictionary(o => o.AnswerId);
            bool answered;

            switch (q.Type)
            {
                case "text":
                    if (text is { Length: > MaxTextLength })
                        return Results.BadRequest(new { message = $"Jawapan teks terlalu panjang (maks {MaxTextLength} aksara)." });
                    answered = !string.IsNullOrEmpty(text);
                    if (answered) newResults.Add(new Result { QuestionId = q.Id, AnswerText = text });
                    break;

                case "single":
                case "multiple":
                    if (q.Type == "single" && ids.Count > 1)
                        return Results.BadRequest(new { message = $"Soalan '{q.Text}' hanya membenarkan satu jawapan." });
                    if (ids.Any(id => !optionByAnswer.ContainsKey(id)))
                        return Results.BadRequest(new { message = $"Pilihan tidak sah untuk soalan '{q.Text}'." });
                    answered = ids.Count > 0;

                    double qScore = 0;
                    foreach (var id in ids)
                    {
                        var opt = optionByAnswer[id];
                        double? rowScore = null;
                        if (batch.IsScored)
                        {
                            rowScore = opt.Score ?? (opt.IsCorrect ? (q.MaxScore ?? 1) : 0);
                            qScore += rowScore.Value;
                        }
                        newResults.Add(new Result { QuestionId = q.Id, AnswerId = id, Score = rowScore });
                    }
                    if (batch.IsScored)
                    {
                        if (q.MaxScore != null) qScore = Math.Min(qScore, q.MaxScore.Value);
                        total += Math.Max(qScore, 0);
                    }
                    break;

                default:
                    answered = false;
                    break;
            }

            if (mustBeComplete && q.IsRequired && !answered)
                problems.Add($"Soalan wajib dijawab: {q.Text}");
        }

        if (problems.Count > 0)
            return Results.BadRequest(new { message = "Sila lengkapkan soalan wajib.", errors = problems });

        await using var tx = await db.Database.BeginTransactionAsync();
        var sub = existing;
        if (sub == null)
        {
            sub = new Submission { BatchId = batch.Id, UserId = uid };
            db.Submissions.Add(sub);
            await db.SaveChangesAsync();
        }
        else
        {
            await db.Results.Where(x => x.SubmissionId == sub.Id).ExecuteDeleteAsync();
        }

        foreach (var nr in newResults) nr.SubmissionId = sub.Id;
        db.Results.AddRange(newResults);

        var firstSubmit = req.Submit && !wasSubmitted;
        if (firstSubmit)
        {
            sub.Status = "submitted";
            sub.SubmittedAt = DateTime.UtcNow;
        }
        sub.TotalScore = batch.IsScored ? total : null;
        sub.UpdatedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        await tx.CommitAsync();

        if (firstSubmit)
        {
            // Best effort: a failed "thank you" email must not fail the submission.
            var vars = new Dictionary<string, string>
            {
                ["name"] = r.Employee.Name,
                ["batch_title"] = batch.Title,
                ["end_at"] = InvitationEndpoints.FormatDate(batch.EndAt, cfg),
                ["link"] = accounts.RespondLink(r.Invitation.Token)
            };
            var (ok, mailError, content) = await email.SendTemplateAsync(batch.Id, "thanks", r.Employee.Email, r.Employee.Name, vars);
            if (content != null)
            {
                db.EmailLogs.Add(new EmailLog
                {
                    EmailContentId = content.Id, BatchId = batch.Id, UserId = uid,
                    Status = ok ? "sent" : "failed", Error = mailError
                });
                await db.SaveChangesAsync();
            }
        }

        return Results.Ok(new { status = sub.Status, submittedAt = sub.SubmittedAt });
    }
}
