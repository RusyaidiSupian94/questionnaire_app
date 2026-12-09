using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using QuestionnaireApi.Data;
using QuestionnaireApi.Endpoints;
using QuestionnaireApi.Services;

var builder = WebApplication.CreateBuilder(args);
var cfg = builder.Configuration;

Directory.CreateDirectory("App_Data");

var jwtKey = cfg["Jwt:Key"];
if (string.IsNullOrWhiteSpace(jwtKey) || jwtKey.Length < 32)
    throw new InvalidOperationException("Jwt:Key must be set and at least 32 characters (use env var Jwt__Key).");
if (builder.Environment.IsProduction() && jwtKey.StartsWith("DEV-ONLY"))
    throw new InvalidOperationException("Set a real Jwt__Key for Production.");

builder.Services.AddDbContext<AppDbContext>(o =>
    o.UseSqlite(cfg.GetConnectionString("Default") ?? "Data Source=App_Data/questionnaire.db"));

builder.Services.AddDataProtection()
    .SetApplicationName("QuestionnaireApi")
    .PersistKeysToFileSystem(new DirectoryInfo("App_Data/keys"));

builder.Services.AddOpenApi(o => o.AddDocumentTransformer<ApiDocumentTransformer>());

builder.Services.AddScoped<TokenService>();
builder.Services.AddScoped<EmailService>();
builder.Services.AddScoped<AccountService>();

builder.Services.ConfigureHttpJsonOptions(o => o.SerializerOptions.Converters.Add(new UtcDateTimeConverter()));

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.MapInboundClaims = false;
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = cfg["Jwt:Issuer"],
            ValidateAudience = true,
            ValidAudience = cfg["Jwt:Audience"],
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromMinutes(1),
            NameClaimType = "name",
            RoleClaimType = "role"
        };
    });

builder.Services.AddAuthorizationBuilder()
    .AddPolicy("Admin", p => p.RequireRole("ADMIN", "SUPER_ADMIN"))
    .AddPolicy("SuperAdmin", p => p.RequireRole("SUPER_ADMIN"));

builder.Services.AddRateLimiter(o =>
{
    o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    o.AddPolicy("auth", ctx => RateLimitPartition.GetFixedWindowLimiter(
        ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
        _ => new FixedWindowRateLimiterOptions { PermitLimit = 20, Window = TimeSpan.FromMinutes(1) }));
});

// Only needed when the Flutter app is served from another origin (e.g. `flutter run`).
// The built app is served from wwwroot by this API, so it is same-origin and needs no CORS.
var origins = cfg.GetSection("Cors:Origins").Get<string[]>() ?? [];
builder.Services.AddCors(o => o.AddDefaultPolicy(p =>
{
    if (builder.Environment.IsDevelopment()) p.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod();
    else if (origins.Length > 0) p.WithOrigins(origins).AllowAnyHeader().AllowAnyMethod();
}));

var app = builder.Build();

await DbInitializer.InitAsync(app.Services);

app.UseDefaultFiles();
app.UseStaticFiles();
app.UseCors();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

// Swagger UI at /swagger, OpenAPI JSON at /openapi/v1.json. On in Development; set Swagger__Enabled=true to expose elsewhere.
if (app.Environment.IsDevelopment() || cfg.GetValue<bool>("Swagger:Enabled"))
{
    app.MapOpenApi();
    app.UseSwaggerUI(c =>
    {
        c.SwaggerEndpoint("/openapi/v1.json", "Questionnaire API v1");
        c.RoutePrefix = "swagger";
        c.EnablePersistAuthorization();
    });
}

app.MapGet("/api/health", () => Results.Ok(new { status = "ok", time = DateTime.UtcNow })).WithTags("Health");

AuthEndpoints.Map(app);
MasterEndpoints.Map(app);
BatchEndpoints.Map(app);
InvitationEndpoints.Map(app);
RespondEndpoints.Map(app);
EmailEndpoints.Map(app);
ReportEndpoints.Map(app);

app.Run();
