using System.Security.Cryptography;
using System.Text;
using QuestionnaireApi.Data;

namespace QuestionnaireApi.Services;

public class AccountService(AppDbContext db, EmailService email, IConfiguration cfg)
{
    public string PublicBase => (cfg["App:PublicBaseUrl"] ?? "http://localhost:5000").TrimEnd('/');

    public static string NewToken() =>
        Convert.ToBase64String(RandomNumberGenerator.GetBytes(32)).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    public static string HashToken(string token) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    public string SetPasswordLink(string rawToken) => $"{PublicBase}/#/set-password/{rawToken}";
    public string RespondLink(string token) => $"{PublicBase}/#/respond/{token}";

    public async Task<string> CreatePasswordTokenAsync(int userId)
    {
        var raw = NewToken();
        db.PasswordTokens.Add(new PasswordToken
        {
            UserId = userId,
            TokenHash = HashToken(raw),
            ExpiresAt = DateTime.UtcNow.AddHours(24)
        });
        await db.SaveChangesAsync();
        return raw;
    }

    /// <summary>Creates a token and emails the "set password" link. The link is returned so Development can show it.</summary>
    public async Task<(bool Sent, string Link, string? Error)> SendSetPasswordAsync(User user, Employee employee)
    {
        var raw = await CreatePasswordTokenAsync(user.Id);
        var link = SetPasswordLink(raw);
        var vars = new Dictionary<string, string> { ["name"] = employee.Name, ["link"] = link };
        var (ok, error, _) = await email.SendTemplateAsync(null, "set_password", user.Email, employee.Name, vars);
        return (ok, link, error);
    }
}
