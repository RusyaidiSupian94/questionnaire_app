using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Api.Data;
using Api.Services;

namespace Api.Endpoints;

public static class BatchEndpoints
{
    private static readonly string[] Statuses = ["draft", "active", "closed"];
    private static readonly string[] QuestionTypes = ["single", "multiple", "text"];

    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/batches").RequireAuthorization("Admin").WithTags("Batches");

        g.MapGet("/", async (AppDbContext db) =>
        {
            var batches = await db.Batches.OrderByDescending(b => b.CreatedAt).ToListAsync();
            var qCounts = await db.Questions.Where(q => q.IsActive).GroupBy(q => q.BatchId)
                .Select(x => new { x.Key, Count = x.Count() }).ToDictionaryAsync(x => x.Key, x => x.Count);
            var invCounts = await db.BatchInvitations.GroupBy(i => i.BatchId)
                .Select(x => new { x.Key, Count = x.Count() }).ToDictionaryAsync(x => x.Key, x => x.Count);
            var subCounts = await db.Submissions.Where(s => s.Status == "submitted").GroupBy(s => s.BatchId)
                .Select(x => new { x.Key, Count = x.Count() }).ToDictionaryAsync(x => x.Key, x => x.Count);

            return Results.Ok(batches.Select(b => new
            {
                b.Id, b.Title, b.Description, b.StartAt, b.EndAt, b.Status, b.IsScored,
                questionCount = qCounts.GetValueOrDefault(b.Id),
                invitedCount = invCounts.GetValueOrDefault(b.Id),
                submittedCount = subCounts.GetValueOrDefault(b.Id)
            }));
        });

        g.MapGet("/{id:int}", async (int id, AppDbContext db) =>
        {
            var b = await db.Batches.FirstOrDefaultAsync(x => x.Id == id);
            if (b == null) return Results.NotFound();
            var questions = await db.Questions.Where(q => q.BatchId == id && q.IsActive)
                .Include(q => q.Options).ThenInclude(o => o.Answer)
                .OrderBy(q => q.SortOrder).ThenBy(q => q.Id).ToListAsync();
            return Results.Ok(new
            {
                b.Id, b.Title, b.Description, b.StartAt, b.EndAt, b.Status, b.IsScored,
                questions = questions.Select(QuestionDto)
            });
        });

        g.MapPost("/", async (BatchRequest r, ClaimsPrincipal me, AppDbContext db) =>
        {
            var error = ValidateBatch(r);
            if (error != null) return Results.BadRequest(new { message = error });
            var b = new Batch
            {
                Title = r.Title.Trim(),
                Description = r.Description?.Trim(),
                StartAt = r.StartAt,
                EndAt = r.EndAt,
                Status = "draft",
                IsScored = r.IsScored,
                CreatedBy = me.UserId()
            };
            db.Batches.Add(b);
            await db.SaveChangesAsync();
            return Results.Ok(new { b.Id });
        });

        g.MapPut("/{id:int}", async (int id, BatchRequest r, AppDbContext db) =>
        {
            var b = await db.Batches.FirstOrDefaultAsync(x => x.Id == id);
            if (b == null) return Results.NotFound();
            var error = ValidateBatch(r);
            if (error != null) return Results.BadRequest(new { message = error });

            var status = r.Status ?? b.Status;
            if (status == "active" && !await db.Questions.AnyAsync(q => q.BatchId == id && q.IsActive))
                return Results.BadRequest(new { message = "Tambah sekurang-kurangnya satu soalan sebelum mengaktifkan batch." });

            // Changing scoring mode after answers exist would make stored scores inconsistent.
            if (r.IsScored != b.IsScored && await db.Submissions.AnyAsync(s => s.BatchId == id))
                return Results.Conflict(new { message = "Mod markah tidak boleh diubah selepas ada jawapan." });

            b.Title = r.Title.Trim();
            b.Description = r.Description?.Trim();
            b.StartAt = r.StartAt;
            b.EndAt = r.EndAt;
            b.Status = status;
            b.IsScored = r.IsScored;
            b.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Results.Ok(new { b.Id });
        });

        // Only an untouched draft batch can be deleted.
        g.MapDelete("/{id:int}", async (int id, AppDbContext db) =>
        {
            var b = await db.Batches.FirstOrDefaultAsync(x => x.Id == id);
            if (b == null) return Results.NotFound();
            var used = b.Status != "draft"
                || await db.Submissions.AnyAsync(s => s.BatchId == id)
                || await db.BatchInvitations.AnyAsync(i => i.BatchId == id)
                || await db.EmailLogs.AnyAsync(l => l.BatchId == id);
            if (used) return Results.Conflict(new { message = "Hanya batch draft tanpa jemputan atau jawapan boleh dipadam. Tutup (closed) batch ini sebaliknya." });

            var qIds = await db.Questions.Where(q => q.BatchId == id).Select(q => q.Id).ToListAsync();
            await db.MappingAnswers.Where(m => qIds.Contains(m.QuestionId)).ExecuteDeleteAsync();
            await db.Questions.Where(q => q.BatchId == id).ExecuteDeleteAsync();
            await db.EmailContents.Where(c => c.BatchId == id).ExecuteDeleteAsync();
            db.Batches.Remove(b);
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Batch dipadam." });
        });

        // Copies a batch with its active questions, options (answers, correct flags, scores) and its own email templates.
        // The copy is a draft with no recipients and no responses. Dates are only copied if given in the request.
        g.MapPost("/{id:int}/copy", async (int id, CopyBatchRequest? r, ClaimsPrincipal me, AppDbContext db) =>
        {
            var src = await db.Batches.FirstOrDefaultAsync(b => b.Id == id);
            if (src == null) return Results.NotFound();
            if (r?.StartAt != null && r.EndAt != null && r.EndAt < r.StartAt)
                return Results.BadRequest(new { message = "Tarikh tamat mesti selepas tarikh mula." });
            var questions = await db.Questions.Where(q => q.BatchId == id && q.IsActive)
                .Include(q => q.Options).OrderBy(q => q.SortOrder).ThenBy(q => q.Id).ToListAsync();
            var templates = await db.EmailContents.Where(c => c.BatchId == id).ToListAsync();
            var copy = new Batch
            {
                Title = string.IsNullOrWhiteSpace(r?.Title) ? $"{src.Title} (salinan)" : r!.Title!.Trim(),
                Description = src.Description,
                StartAt = r?.StartAt,
                EndAt = r?.EndAt,
                Status = "draft",
                IsScored = src.IsScored,
                CreatedBy = me.UserId()
            };
            foreach (var q in questions)
            {
                copy.Questions.Add(new Question
                {
                    Text = q.Text,
                    Type = q.Type,
                    SortOrder = q.SortOrder,
                    IsRequired = q.IsRequired,
                    MaxScore = q.MaxScore,
                    // Answers come from the shared library, so the copy points at the same answer rows.
                    Options = q.Options.Select(o => new MappingAnswer
                    {
                        AnswerId = o.AnswerId,
                        SortOrder = o.SortOrder,
                        IsCorrect = o.IsCorrect,
                        Score = o.Score
                    }).ToList()
                });
            }
            await using var tx = await db.Database.BeginTransactionAsync();
            db.Batches.Add(copy);
            await db.SaveChangesAsync();
            foreach (var t in templates)
                db.EmailContents.Add(new EmailContent { BatchId = copy.Id, Type = t.Type, Subject = t.Subject, Body = t.Body });
            await db.SaveChangesAsync();
            await tx.CommitAsync();
            return Results.Ok(new { copy.Id, questionCount = questions.Count });
        });

        // ---- questions
        g.MapPost("/{id:int}/questions", async (int id, QuestionRequest r, AppDbContext db) =>
        {
            if (!await db.Batches.AnyAsync(b => b.Id == id)) return Results.NotFound();
            var error = ValidateQuestion(r);
            if (error != null) return Results.BadRequest(new { message = error });

            var q = new Question
            {
                BatchId = id,
                Text = r.Text.Trim(),
                Type = r.Type,
                SortOrder = r.SortOrder,
                IsRequired = r.IsRequired,
                MaxScore = r.MaxScore
            };
            db.Questions.Add(q);
            await db.SaveChangesAsync();

            if (r.Type != "text")
            {
                var optError = await ApplyOptionsAsync(db, q, r.Options ?? []);
                if (optError != null) return Results.Conflict(new { message = optError });
            }
            return Results.Ok(new { q.Id });
        });

        var qg = app.MapGroup("/api/questions").RequireAuthorization("Admin").WithTags("Batches");

        qg.MapPut("/{id:int}", async (int id, QuestionRequest r, AppDbContext db) =>
        {
            var q = await db.Questions.FirstOrDefaultAsync(x => x.Id == id);
            if (q == null) return Results.NotFound();
            var error = ValidateQuestion(r);
            if (error != null) return Results.BadRequest(new { message = error });

            var hasResults = await db.Results.AnyAsync(x => x.QuestionId == id);
            if (hasResults && r.Type != q.Type)
                return Results.Conflict(new { message = "Jenis soalan tidak boleh diubah kerana sudah ada jawapan." });

            q.Text = r.Text.Trim();
            q.Type = r.Type;
            q.SortOrder = r.SortOrder;
            q.IsRequired = r.IsRequired;
            q.MaxScore = r.MaxScore;
            q.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();

            var newOptions = r.Type == "text" ? new List<OptionRequest>() : r.Options ?? new List<OptionRequest>();
            var optError = await ApplyOptionsAsync(db, q, newOptions);
            if (optError != null) return Results.Conflict(new { message = optError });
            return Results.Ok(new { q.Id });
        });

        qg.MapDelete("/{id:int}", async (int id, AppDbContext db) =>
        {
            var q = await db.Questions.FirstOrDefaultAsync(x => x.Id == id);
            if (q == null) return Results.NotFound();

            if (await db.Results.AnyAsync(x => x.QuestionId == id))
            {
                // Keep history: hide the question instead of deleting it.
                q.IsActive = false;
                q.UpdatedAt = DateTime.UtcNow;
                await db.SaveChangesAsync();
                return Results.Ok(new { message = "Soalan dinyahaktifkan kerana sudah ada jawapan." });
            }

            await db.MappingAnswers.Where(m => m.QuestionId == id).ExecuteDeleteAsync();
            db.Questions.Remove(q);
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Soalan dipadam." });
        });

        // Answer library, used for suggestions when building options.
        app.MapGet("/api/answers", async (AppDbContext db) =>
            Results.Ok(await db.Answers.Where(a => a.IsActive).OrderBy(a => a.Text).Select(a => new { a.Id, a.Text }).ToListAsync()))
            .RequireAuthorization("Admin").WithTags("Batches");
    }

    private static object QuestionDto(Question q) => new
    {
        q.Id, q.Text, q.Type, q.SortOrder, q.IsRequired, q.MaxScore,
        options = q.Options.OrderBy(o => o.SortOrder).Select(o => new
        {
            answerId = o.AnswerId, text = o.Answer!.Text, o.SortOrder, o.IsCorrect, o.Score
        })
    };

    private static string? ValidateBatch(BatchRequest r)
    {
        if (string.IsNullOrWhiteSpace(r.Title)) return "Tajuk diperlukan.";
        if (r.Status != null && !Statuses.Contains(r.Status)) return "Status tidak sah.";
        if (r.StartAt != null && r.EndAt != null && r.EndAt < r.StartAt) return "Tarikh tamat mesti selepas tarikh mula.";
        return null;
    }

    private static string? ValidateQuestion(QuestionRequest r)
    {
        if (string.IsNullOrWhiteSpace(r.Text)) return "Teks soalan diperlukan.";
        if (!QuestionTypes.Contains(r.Type)) return "Jenis soalan tidak sah.";
        if (r.Type != "text")
        {
            var opts = r.Options ?? [];
            if (opts.Count < 2) return "Soalan pilihan memerlukan sekurang-kurangnya 2 pilihan jawapan.";
            if (opts.Any(o => string.IsNullOrWhiteSpace(o.Text))) return "Teks pilihan jawapan diperlukan.";
            var texts = opts.Select(o => o.Text.Trim()).ToList();
            if (texts.Distinct().Count() != texts.Count) return "Pilihan jawapan tidak boleh sama.";
        }
        return null;
    }

    /// <summary>Syncs a question's options with the requested list, reusing answers from the library by exact text.</summary>
    private static async Task<string?> ApplyOptionsAsync(AppDbContext db, Question q, List<OptionRequest> requested)
    {
        var existing = await db.MappingAnswers.Include(m => m.Answer).Where(m => m.QuestionId == q.Id).ToListAsync();
        var wanted = requested.Select(o => (Text: o.Text.Trim(), Opt: o)).ToList();
        var wantedTexts = wanted.Select(w => w.Text).ToHashSet();

        var toRemove = existing.Where(m => !wantedTexts.Contains(m.Answer!.Text)).ToList();
        if (toRemove.Count > 0)
        {
            var removedIds = toRemove.Select(m => m.AnswerId).ToList();
            var inUse = await db.Results.AnyAsync(r => r.QuestionId == q.Id && r.AnswerId != null && removedIds.Contains(r.AnswerId.Value));
            if (inUse) return "Pilihan jawapan yang sudah dipilih responden tidak boleh dibuang.";
            db.MappingAnswers.RemoveRange(toRemove);
        }

        foreach (var (text, opt) in wanted)
        {
            var current = existing.FirstOrDefault(m => m.Answer!.Text == text);
            if (current != null)
            {
                current.SortOrder = opt.SortOrder;
                current.IsCorrect = opt.IsCorrect;
                current.Score = opt.Score;
                continue;
            }
            var answer = await db.Answers.FirstOrDefaultAsync(a => a.Text == text) ?? new Answer { Text = text };
            db.MappingAnswers.Add(new MappingAnswer
            {
                QuestionId = q.Id,
                Answer = answer,
                SortOrder = opt.SortOrder,
                IsCorrect = opt.IsCorrect,
                Score = opt.Score
            });
        }
        await db.SaveChangesAsync();
        return null;
    }
}
