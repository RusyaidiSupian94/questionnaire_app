using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Endpoints;

public static class AuthEndpoints
{
    public static void Map(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/auth").WithTags("Auth");
        g.MapPost("/login", Login).RequireRateLimiting("auth");
        g.MapPost("/set-password", SetPassword).RequireRateLimiting("auth");
        g.MapPost("/forgot-password", Forgot).RequireRateLimiting("auth");
        g.MapGet("/me", Me).RequireAuthorization();
        g.MapPost("/change-password", ChangePassword).RequireAuthorization();
    }

    private static IQueryable<User> UsersWithRoles(AppDbContext db) =>
        db.Users.Include(u => u.Employee).ThenInclude(e => e!.Roles).ThenInclude(r => r.Role);

    private static object UserInfo(User u) => new
    {
        id = u.Id,
        email = u.Email,
        employeeId = u.Employee!.Id,
        name = u.Employee.Name,
        employeeNo = u.Employee.EmployeeNo,
        roles = u.Employee.Roles.Select(r => r.Role!.Code).ToList()
    };

    private static async Task<IResult> Login(LoginRequest req, AppDbContext db, TokenService tokens)
    {
        var email = (req.Email ?? "").Trim().ToLowerInvariant();
        var user = await UsersWithRoles(db).FirstOrDefaultAsync(u => u.Email == email);

        // Same message for every failure so the response does not reveal which emails exist.
        var invalid = Results.Json(new { message = "Email atau kata laluan tidak sah." }, statusCode: 401);
        if (user == null || user.Employee == null || !user.IsActive || !user.Employee.IsActive) return invalid;
        if (!PasswordHasher.Verify(req.Password ?? "", user.PasswordHash)) return invalid;

        var roles = user.Employee.Roles.Select(r => r.Role!.Code).ToList();
        var (token, expires) = tokens.Create(user, user.Employee, roles);
        return Results.Ok(new { token, expiresAt = expires, user = UserInfo(user) });
    }

    private static async Task<IResult> Me(ClaimsPrincipal principal, AppDbContext db)
    {
        var id = principal.UserId();
        var user = await UsersWithRoles(db).FirstOrDefaultAsync(u => u.Id == id);
        if (user?.Employee == null) return Results.Unauthorized();
        return Results.Ok(UserInfo(user));
    }

    private static async Task<IResult> SetPassword(SetPasswordRequest req, AppDbContext db)
    {
        if (string.IsNullOrEmpty(req.Token)) return Results.BadRequest(new { message = "Token diperlukan." });
        var pwError = ValidatePassword(req.Password);
        if (pwError != null) return Results.BadRequest(new { message = pwError });

        var hash = AccountService.HashToken(req.Token);
        var pt = await db.PasswordTokens.FirstOrDefaultAsync(t => t.TokenHash == hash);
        if (pt == null || pt.UsedAt != null || pt.ExpiresAt < DateTime.UtcNow)
            return Results.BadRequest(new { message = "Pautan tidak sah atau telah tamat tempoh." });

        var user = await db.Users.FirstAsync(u => u.Id == pt.UserId);
        user.PasswordHash = PasswordHasher.Hash(req.Password);
        user.UpdatedAt = DateTime.UtcNow;
        pt.UsedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        return Results.Ok(new { message = "Kata laluan telah ditetapkan." });
    }

    private static async Task<IResult> Forgot(ForgotRequest req, AppDbContext db, AccountService accounts)
    {
        var email = (req.Email ?? "").Trim().ToLowerInvariant();
        var user = await UsersWithRoles(db).FirstOrDefaultAsync(u => u.Email == email);
        if (user?.Employee != null && user.IsActive && user.Employee.IsActive)
            await accounts.SendSetPasswordAsync(user, user.Employee);

        // Always the same answer.
        return Results.Ok(new { message = "Jika email berdaftar, pautan tetapan kata laluan telah dihantar." });
    }

    private static async Task<IResult> ChangePassword(ChangePasswordRequest req, ClaimsPrincipal principal, AppDbContext db)
    {
        var pwError = ValidatePassword(req.NewPassword);
        if (pwError != null) return Results.BadRequest(new { message = pwError });

        var id = principal.UserId();
        var user = await db.Users.FirstAsync(u => u.Id == id);
        if (!PasswordHasher.Verify(req.CurrentPassword ?? "", user.PasswordHash))
            return Results.BadRequest(new { message = "Kata laluan semasa tidak betul." });

        user.PasswordHash = PasswordHasher.Hash(req.NewPassword);
        user.UpdatedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        return Results.Ok(new { message = "Kata laluan dikemas kini." });
    }

    public static string? ValidatePassword(string? p) =>
        string.IsNullOrEmpty(p) || p.Length < 8 ? "Kata laluan mesti sekurang-kurangnya 8 aksara." : null;
}
