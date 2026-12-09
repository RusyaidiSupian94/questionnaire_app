using Microsoft.EntityFrameworkCore;
using Api.Services;

namespace Api.Data;

public static class DbInitializer
{
    public static async Task InitAsync(IServiceProvider services)
    {
        using var scope = services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var cfg = scope.ServiceProvider.GetRequiredService<IConfiguration>();
        var log = scope.ServiceProvider.GetRequiredService<ILoggerFactory>().CreateLogger("DbInitializer");

        await EnsureSchemaAsync(db, log);
        await EnsureRolesAsync(db);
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

    /// <summary>The schema script seeds these, but re-check so a half-created database is repaired.</summary>
    private static async Task EnsureRolesAsync(AppDbContext db)
    {
        foreach (var (code, name) in new[] { ("SUPER_ADMIN", "Super Admin"), ("ADMIN", "Admin") })
        {
            if (!await db.Roles.AnyAsync(r => r.Code == code))
                db.Roles.Add(new Role { Code = code, Name = name });
        }
        await db.SaveChangesAsync();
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

    /// <summary>
    /// Creates the first super admin. Steps run one at a time so each row has a real id before it is referenced:
    /// department, position, user, employee, and only then the SUPER_ADMIN row in mapping_role with that employee_id.
    /// Safe to run on every start: it also repairs a super admin employee that is missing its role.
    /// </summary>
    private static async Task SeedSuperAdminAsync(AppDbContext db, IConfiguration cfg, ILogger log)
    {
        var superRole = await db.Roles.FirstAsync(r => r.Code == "SUPER_ADMIN");

        // Someone already holds the role: nothing to do.
        if (await db.MappingRoles.AnyAsync(m => m.RoleId == superRole.Id)) return;

        var email = cfg["Seed:SuperAdmin:Email"]?.Trim().ToLowerInvariant();
        var password = cfg["Seed:SuperAdmin:Password"];
        if (string.IsNullOrWhiteSpace(email) || string.IsNullOrWhiteSpace(password))
        {
            log.LogWarning("No super admin exists and Seed:SuperAdmin is not configured. None was created.");
            return;
        }

        await using var tx = await db.Database.BeginTransactionAsync();

        var employee = await db.Employees.FirstOrDefaultAsync(e => e.Email == email);
        if (employee == null)
        {
            var dept = await db.Departments.FirstOrDefaultAsync();
            if (dept == null)
            {
                dept = new Department { Name = "General" };
                db.Departments.Add(dept);
                await db.SaveChangesAsync();
            }

            var pos = await db.Positions.FirstOrDefaultAsync();
            if (pos == null)
            {
                pos = new Position { Name = "Administrator" };
                db.Positions.Add(pos);
                await db.SaveChangesAsync();
            }

            var user = await db.Users.FirstOrDefaultAsync(u => u.Email == email);
            if (user == null)
            {
                user = new User { Email = email, PasswordHash = PasswordHasher.Hash(password) };
                db.Users.Add(user);
                await db.SaveChangesAsync();
            }

            employee = new Employee
            {
                UserId = user.Id,
                DepartmentId = dept.Id,
                PositionId = pos.Id,
                EmployeeNo = cfg["Seed:SuperAdmin:EmployeeNo"] ?? "SA001",
                Name = cfg["Seed:SuperAdmin:Name"] ?? "Super Admin",
                Email = email
            };
            db.Employees.Add(employee);
            await db.SaveChangesAsync();   // employee.Id is now the real database id
        }

        // Default role for the super admin employee, using the saved employee id.
        db.MappingRoles.Add(new MappingRole { EmployeeId = employee.Id, RoleId = superRole.Id });
        await db.SaveChangesAsync();

        await tx.CommitAsync();
        log.LogWarning("Seeded super admin {Email} (employee_id={EmployeeId}). Change the password after first login.", email, employee.Id);
    }
}
