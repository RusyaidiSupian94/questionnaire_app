using System.Security.Claims;
using System.Text;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;
using QuestionnaireApi.Data;

namespace QuestionnaireApi.Services;

public class TokenService(IConfiguration cfg)
{
    public (string Token, DateTime ExpiresAt) Create(User user, Employee employee, IEnumerable<string> roles)
    {
        var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(cfg["Jwt:Key"]!));
        var expires = DateTime.UtcNow.AddMinutes(cfg.GetValue("Jwt:ExpiryMinutes", 480));

        var identity = new ClaimsIdentity();
        identity.AddClaim(new Claim("sub", user.Id.ToString()));
        identity.AddClaim(new Claim("email", user.Email));
        identity.AddClaim(new Claim("name", employee.Name));
        identity.AddClaim(new Claim("emp", employee.Id.ToString()));
        foreach (var r in roles) identity.AddClaim(new Claim("role", r));

        var descriptor = new SecurityTokenDescriptor
        {
            Subject = identity,
            Issuer = cfg["Jwt:Issuer"],
            Audience = cfg["Jwt:Audience"],
            Expires = expires,
            SigningCredentials = new SigningCredentials(key, SecurityAlgorithms.HmacSha256)
        };
        return (new JsonWebTokenHandler().CreateToken(descriptor), expires);
    }
}

public static class ClaimsExtensions
{
    public static int UserId(this ClaimsPrincipal p) => int.Parse(p.FindFirst("sub")!.Value);
    public static bool IsSuperAdmin(this ClaimsPrincipal p) => p.IsInRole("SUPER_ADMIN");
}
