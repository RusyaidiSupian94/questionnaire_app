using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Data;

public static class DbInitializer
{
    public static async Task InitAsync(IServiceProvider services)
    {
        using var scope = services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var cfg = scope.ServiceProvider.GetRequiredService<IConfiguration>();
        var log = scope.ServiceProvider.GetRequiredService<ILoggerFactory>().CreateLogger("DbInitializer");

        await EnsureSchemaAsync(db, log);
        await SeedEmailTemplatesAsync(db);
        await SeedSuperAdminAsync(db, cfg, log);
    }

    private static async Task EnsureSchemaAsync(AppDbContext db, ILogger log)
    {
        var conn = db.Database.GetDbConnection();
        await conn.OpenAsync();
        try
        {
            using (var check = conn.CreateCommand())
            {
                check.CommandText = "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name='user'";
                if (Convert.ToInt32(await check.ExecuteScalarAsync()) > 0) return;
            }

            log.LogInformation("Empty database detected. Applying schema.sqlite.sql");
            var script = await File.ReadAllTextAsync(Path.Combine(AppContext.BaseDirectory, "schema.sqlite.sql"));
            using var cmd = conn.CreateCommand();
            cmd.CommandText = script;
            await cmd.ExecuteNonQueryAsync();
        }
        finally
        {
            await conn.CloseAsync();
        }
    }

    private static async Task SeedEmailTemplatesAsync(AppDbContext db)
    {
        var defaults = new (string Type, string Subject, string Body)[]
        {
            ("invite", "Jemputan: {{batch_title}}",
                "<p>Salam {{name}},</p><p>Anda dijemput menjawab soal selidik <b>{{batch_title}}</b>.</p>" +
                "<p>Tarikh tutup: {{end_at}}</p><p><a href=\"{{link}}\">Klik di sini untuk menjawab</a></p>"),
            ("reminder", "Peringatan: {{batch_title}}",
                "<p>Salam {{name}},</p><p>Ini peringatan untuk menjawab soal selidik <b>{{batch_title}}</b>.</p>" +
                "<p>Tarikh tutup: {{end_at}}</p><p><a href=\"{{link}}\">Klik di sini untuk menjawab</a></p>"),
            ("thanks", "Terima kasih: {{batch_title}}",
                "<p>Salam {{name}},</p><p>Terima kasih. Jawapan anda untuk <b>{{batch_title}}</b> telah diterima.</p>"),
            ("set_password", "Tetapkan kata laluan anda",
                "<p>Salam {{name}},</p><p>Akaun anda telah dicipta. " +
                "<a href=\"{{link}}\">Klik di sini untuk menetapkan kata laluan</a>. Pautan sah selama 24 jam.</p>")
        };

        foreach (var d in defaults)
        {
            if (await db.EmailContents.AnyAsync(c => c.BatchId == null && c.Type == d.Type)) continue;
            db.EmailContents.Add(new EmailContent { Type = d.Type, Subject = d.Subject, Body = d.Body });
        }
        await db.SaveChangesAsync();
    }

    private static async Task SeedSuperAdminAsync(AppDbContext db, IConfiguration cfg, ILogger log)
    {
        if (await db.Users.AnyAsync()) return;

        var email = cfg["Seed:SuperAdmin:Email"];
        var password = cfg["Seed:SuperAdmin:Password"];
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(password))
        {
            log.LogWarning("No users exist and Seed:SuperAdmin is not configured. No super admin was created.");
            return;
        }

        var dept = await db.Departments.FirstOrDefaultAsync() ?? new Department { Name = "General" };
        var pos = await db.Positions.FirstOrDefaultAsync() ?? new Position { Name = "Administrator" };
        var role = await db.Roles.FirstAsync(r => r.Code == "SUPER_ADMIN");

        var user = new User { Email = email.Trim().ToLowerInvariant(), PasswordHash = PasswordHasher.Hash(password) };
        var emp = new Employee
        {
            User = user,
            Department = dept,
            Position = pos,
            EmployeeNo = cfg["Seed:SuperAdmin:EmployeeNo"] ?? "SA001",
            Name = cfg["Seed:SuperAdmin:Name"] ?? "Super Admin",
            Email = user.Email
        };
        emp.Roles.Add(new MappingRole { RoleId = role.Id });
        db.Employees.Add(emp);
        await db.SaveChangesAsync();
        log.LogWarning("Seeded super admin {Email}. Change the password after first login.", user.Email);
    }
}
