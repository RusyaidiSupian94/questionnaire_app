using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;

namespace QuestionnaireApi.Endpoints;

/// <summary>
/// Reports are built from the batch's own questions, so columns and charts follow whatever the admin set up.
/// Filters: departmentId, positionId, status (submitted | all).
/// </summary>
public static class ReportEndpoints
{
    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/reports/batches/{batchId:int}").RequireAuthorization("Admin").WithTags("Reports");
        g.MapGet("/summary", Summary);
        g.MapGet("/responses", Responses);
    }

    private static IQueryable<Submission> FilteredSubmissions(AppDbContext db, int batchId, int? departmentId, int? positionId, string? status)
    {
        var q = db.Submissions.Where(s => s.BatchId == batchId);
        if (status != "all") q = q.Where(s => s.Status == "submitted");
        if (departmentId != null || positionId != null)
        {
            q = q.Where(s => db.Employees.Any(e => e.UserId == s.UserId
                && (departmentId == null || e.DepartmentId == departmentId)
                && (positionId == null || e.PositionId == positionId)));
        }
        return q;
    }

    private static async Task<IResult> Summary(int batchId, AppDbContext db, int? departmentId, int? positionId, string? status)
    {
        var batch = await db.Batches.FirstOrDefaultAsync(b => b.Id == batchId);
        if (batch == null) return Results.NotFound();

        var questions = await db.Questions.Where(q => q.BatchId == batchId && q.IsActive)
            .Include(q => q.Options).ThenInclude(o => o.Answer)
            .OrderBy(q => q.SortOrder).ThenBy(q => q.Id).ToListAsync();

        var subs = await FilteredSubmissions(db, batchId, departmentId, positionId, status)
            .Include(s => s.User).ThenInclude(u => u!.Employee).ThenInclude(e => e!.Department)
            .ToListAsync();
        var subIds = subs.Select(s => s.Id).ToList();
        var results = await db.Results.Where(r => subIds.Contains(r.SubmissionId)).ToListAsync();

        var invited = await db.BatchInvitations.CountAsync(i => i.BatchId == batchId
            && db.Employees.Any(e => e.UserId == i.UserId
                && (departmentId == null || e.DepartmentId == departmentId)
                && (positionId == null || e.PositionId == positionId)));
        var submittedCount = subs.Count(s => s.Status == "submitted");

        var subById = subs.ToDictionary(s => s.Id);
        var perQuestion = questions.Select(q =>
        {
            var rows = results.Where(r => r.QuestionId == q.Id).ToList();
            var respondents = rows.Select(r => r.SubmissionId).Distinct().Count();

            object details;
            if (q.Type == "text")
            {
                details = new
                {
                    texts = rows.Where(r => !string.IsNullOrEmpty(r.AnswerText)).Select(r =>
                    {
                        var e = subById[r.SubmissionId].User!.Employee!;
                        return new { employee = e.Name, department = e.Department?.Name, text = r.AnswerText };
                    }).ToList()
                };
            }
            else
            {
                details = new
                {
                    options = q.Options.OrderBy(o => o.SortOrder).Select(o =>
                    {
                        var count = rows.Count(r => r.AnswerId == o.AnswerId);
                        return new
                        {
                            answerId = o.AnswerId,
                            text = o.Answer!.Text,
                            o.IsCorrect,
                            count,
                            percent = respondents == 0 ? 0 : Math.Round(100.0 * count / respondents, 1)
                        };
                    }).ToList()
                };
            }
            return new { q.Id, q.Text, q.Type, respondents, details };
        }).ToList();

        var scores = subs.Where(s => s.Status == "submitted" && s.TotalScore != null).Select(s => s.TotalScore!.Value).ToList();

        return Results.Ok(new
        {
            batch = new { batch.Id, batch.Title, batch.Status, batch.IsScored },
            invited,
            submitted = submittedCount,
            responseRate = invited == 0 ? 0 : Math.Round(100.0 * submittedCount / invited, 1),
            score = batch.IsScored && scores.Count > 0
                ? new { average = Math.Round(scores.Average(), 2), min = scores.Min(), max = scores.Max() }
                : null,
            questions = perQuestion
        });
    }

    private static async Task<IResult> Responses(int batchId, AppDbContext db, int? departmentId, int? positionId, string? status)
    {
        var batch = await db.Batches.FirstOrDefaultAsync(b => b.Id == batchId);
        if (batch == null) return Results.NotFound();

        var questions = await db.Questions.Where(q => q.BatchId == batchId && q.IsActive)
            .Include(q => q.Options).ThenInclude(o => o.Answer)
            .OrderBy(q => q.SortOrder).ThenBy(q => q.Id).ToListAsync();

        var subs = await FilteredSubmissions(db, batchId, departmentId, positionId, status)
            .Include(s => s.User).ThenInclude(u => u!.Employee).ThenInclude(e => e!.Department)
            .Include(s => s.User).ThenInclude(u => u!.Employee).ThenInclude(e => e!.Position)
            .Include(s => s.Results)
            .OrderBy(s => s.User!.Employee!.Name)
            .ToListAsync();

        var answerText = questions.SelectMany(q => q.Options).GroupBy(o => o.AnswerId).ToDictionary(x => x.Key, x => x.First().Answer!.Text);

        var rows = subs.Select(s =>
        {
            var e = s.User!.Employee!;
            var answers = new Dictionary<string, string>();
            foreach (var grp in s.Results.GroupBy(r => r.QuestionId))
            {
                var parts = grp.Select(r => r.AnswerId != null
                    ? answerText.GetValueOrDefault(r.AnswerId.Value, "?")
                    : r.AnswerText ?? "").Where(t => t.Length > 0);
                answers[grp.Key.ToString()] = string.Join("; ", parts);
            }
            return new
            {
                submissionId = s.Id,
                employeeNo = e.EmployeeNo,
                name = e.Name,
                department = e.Department?.Name,
                position = e.Position?.Name,
                s.Status,
                s.SubmittedAt,
                s.TotalScore,
                answers
            };
        }).ToList();

        return Results.Ok(new
        {
            batch = new { batch.Id, batch.Title, batch.IsScored },
            columns = questions.Select(q => new { questionId = q.Id, q.Text, q.Type }),
            rows
        });
    }
}
