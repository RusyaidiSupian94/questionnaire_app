using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using QuestionnaireApi.Data;
using QuestionnaireApi.Services;

namespace QuestionnaireApi.Endpoints;

public static class MasterEndpoints
{
    public static void Map(IEndpointRouteBuilder app)
    {
        MapLookup<Department>(app, "/api/departments");
        MapLookup<Position>(app, "/api/positions");
        MapEmployees(app);
        MapAdmins(app);
    }

    // ---------------------------------------------------------------- department / position
    private static void MapLookup<T>(IEndpointRouteBuilder app, string path) where T : Lookup, new()
    {
        var g = app.MapGroup(path).RequireAuthorization("Admin").WithTags(typeof(T).Name == "Department" ? "Departments" : "Positions");

        g.MapGet("/", async (AppDbContext db) =>
            Results.Ok(await db.Set<T>().OrderBy(x => x.Name).Select(x => new { x.Id, x.Name, x.IsActive }).ToListAsync()));

        g.MapPost("/", async (LookupRequest r, AppDbContext db) =>
        {
            var name = r.Name?.Trim();
            if (string.IsNullOrEmpty(name)) return Results.BadRequest(new { message = "Nama diperlukan." });
            if (await db.Set<T>().AnyAsync(x => x.Name == name)) return Results.Conflict(new { message = "Nama sudah wujud." });
            var e = new T { Name = name };
            db.Set<T>().Add(e);
            await db.SaveChangesAsync();
            return Results.Ok(new { e.Id, e.Name, e.IsActive });
        });

        g.MapPut("/{id:int}", async (int id, LookupRequest r, AppDbContext db) =>
        {
            var e = await db.Set<T>().FirstOrDefaultAsync(x => x.Id == id);
            if (e == null) return Results.NotFound();
            var name = r.Name?.Trim();
            if (string.IsNullOrEmpty(name)) return Results.BadRequest(new { message = "Nama diperlukan." });
            if (await db.Set<T>().AnyAsync(x => x.Name == name && x.Id != id)) return Results.Conflict(new { message = "Nama sudah wujud." });
            e.Name = name;
            e.IsActive = r.IsActive ?? e.IsActive;
            e.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Results.Ok(new { e.Id, e.Name, e.IsActive });
        });
    }

    // ---------------------------------------------------------------- employees
    private static object EmployeeDto(Employee e) => new
    {
        e.Id,
        e.EmployeeNo,
        e.Name,
        e.Email,
        e.DepartmentId,
        Department = e.Department?.Name,
        e.PositionId,
        Position = e.Position?.Name,
        e.IsActive,
        Roles = e.Roles.Select(r => r.Role!.Code).ToList(),
        HasPassword = e.User != null && e.User.PasswordHash != "!"
    };

    private static IQueryable<Employee> EmployeeQuery(AppDbContext db) =>
        db.Employees.Include(e => e.Department).Include(e => e.Position).Include(e => e.User)
            .Include(e => e.Roles).ThenInclude(r => r.Role);

    private static async Task<string?> ValidateEmployeeAsync(AppDbContext db, EmployeeRequest r, int? existingId)
    {
        if (string.IsNullOrWhiteSpace(r.EmployeeNo)) return "No pekerja diperlukan.";
        if (string.IsNullOrWhiteSpace(r.Name)) return "Nama diperlukan.";
        var email = (r.Email ?? "").Trim().ToLowerInvariant();
        if (!email.Contains('@') || email.Length < 5) return "Email tidak sah.";

        var no = r.EmployeeNo.Trim();
        if (await db.Employees.AnyAsync(e => e.EmployeeNo == no && e.Id != existingId)) return "No pekerja sudah digunakan.";
        if (await db.Employees.AnyAsync(e => e.Email == email && e.Id != existingId)) return "Email sudah digunakan.";
        if (!await db.Departments.AnyAsync(d => d.Id == r.DepartmentId)) return "Department tidak sah.";
        if (!await db.Positions.AnyAsync(p => p.Id == r.PositionId)) return "Position tidak sah.";
        return null;
    }

    private static void MapEmployees(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/employees").RequireAuthorization("Admin").WithTags("Employees");

        g.MapGet("/", async (AppDbContext db, string? search, int? departmentId, int? positionId) =>
        {
            var q = EmployeeQuery(db).AsQueryable();
            if (!string.IsNullOrWhiteSpace(search))
            {
                var s = search.Trim().ToLower();
                q = q.Where(e => e.Name.ToLower().Contains(s) || e.EmployeeNo.ToLower().Contains(s) || e.Email.Contains(s));
            }
            if (departmentId != null) q = q.Where(e => e.DepartmentId == departmentId);
            if (positionId != null) q = q.Where(e => e.PositionId == positionId);
            var list = await q.OrderBy(e => e.Name).ToListAsync();
            return Results.Ok(list.Select(EmployeeDto));
        });

        g.MapGet("/{id:int}", async (int id, AppDbContext db) =>
        {
            var e = await EmployeeQuery(db).FirstOrDefaultAsync(x => x.Id == id);
            return e == null ? Results.NotFound() : Results.Ok(EmployeeDto(e));
        });

        g.MapPost("/", async (EmployeeRequest r, AppDbContext db, AccountService accounts, IWebHostEnvironment env) =>
        {
            var error = await ValidateEmployeeAsync(db, r, null);
            if (error != null) return Results.BadRequest(new { message = error });

            var email = r.Email.Trim().ToLowerInvariant();
            var user = new User { Email = email, PasswordHash = "!" };
            var emp = new Employee
            {
                User = user,
                EmployeeNo = r.EmployeeNo.Trim(),
                Name = r.Name.Trim(),
                Email = email,
                DepartmentId = r.DepartmentId,
                PositionId = r.PositionId
            };
            db.Employees.Add(emp);
            await db.SaveChangesAsync();

            var (sent, link, mailError) = await accounts.SendSetPasswordAsync(user, emp);
            return Results.Ok(new
            {
                id = emp.Id,
                emailSent = sent,
                emailError = mailError,
                setPasswordLink = env.IsDevelopment() ? link : null
            });
        });

        g.MapPut("/{id:int}", async (int id, EmployeeRequest r, AppDbContext db) =>
        {
            var emp = await db.Employees.Include(e => e.User).FirstOrDefaultAsync(e => e.Id == id);
            if (emp == null) return Results.NotFound();
            var error = await ValidateEmployeeAsync(db, r, id);
            if (error != null) return Results.BadRequest(new { message = error });

            var email = r.Email.Trim().ToLowerInvariant();
            emp.EmployeeNo = r.EmployeeNo.Trim();
            emp.Name = r.Name.Trim();
            emp.Email = email;
            emp.DepartmentId = r.DepartmentId;
            emp.PositionId = r.PositionId;
            emp.IsActive = r.IsActive ?? emp.IsActive;
            emp.UpdatedAt = DateTime.UtcNow;
            emp.User!.Email = email;
            emp.User.IsActive = emp.IsActive;
            emp.User.UpdatedAt = DateTime.UtcNow;
            await db.SaveChangesAsync();
            return Results.Ok(new { id = emp.Id });
        });

        g.MapPost("/{id:int}/send-setup-email", async (int id, AppDbContext db, AccountService accounts, IWebHostEnvironment env) =>
        {
            var emp = await db.Employees.Include(e => e.User).FirstOrDefaultAsync(e => e.Id == id);
            if (emp == null) return Results.NotFound();
            var (sent, link, mailError) = await accounts.SendSetPasswordAsync(emp.User!, emp);
            return Results.Ok(new { emailSent = sent, emailError = mailError, setPasswordLink = env.IsDevelopment() ? link : null });
        });
    }

    // ---------------------------------------------------------------- admins (super admin only)
    private static void MapAdmins(IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/admins").RequireAuthorization("SuperAdmin").WithTags("Admins");

        g.MapGet("/", async (AppDbContext db) =>
        {
            var list = await EmployeeQuery(db).Where(e => e.Roles.Any()).OrderBy(e => e.Name).ToListAsync();
            return Results.Ok(list.Select(EmployeeDto));
        });

        // Grant ADMIN to an existing employee.
        g.MapPost("/{employeeId:int}", async (int employeeId, AppDbContext db) =>
        {
            var emp = await db.Employees.Include(e => e.Roles).FirstOrDefaultAsync(e => e.Id == employeeId);
            if (emp == null) return Results.NotFound();
            var role = await db.Roles.FirstAsync(r => r.Code == "ADMIN");
            if (emp.Roles.Any(r => r.RoleId == role.Id)) return Results.Ok(new { message = "Sudah admin." });
            emp.Roles.Add(new MappingRole { RoleId = role.Id });
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Admin ditambah." });
        });

        // Revoke ADMIN. SUPER_ADMIN cannot be removed here, and nobody can remove themselves.
        g.MapDelete("/{employeeId:int}", async (int employeeId, ClaimsPrincipal me, AppDbContext db) =>
        {
            var emp = await db.Employees.Include(e => e.Roles).ThenInclude(r => r.Role)
                .FirstOrDefaultAsync(e => e.Id == employeeId);
            if (emp == null) return Results.NotFound();
            if (emp.UserId == me.UserId()) return Results.BadRequest(new { message = "Tidak boleh membuang role sendiri." });
            if (emp.Roles.Any(r => r.Role!.Code == "SUPER_ADMIN"))
                return Results.BadRequest(new { message = "Super admin tidak boleh dibuang melalui API ini." });

            var mr = emp.Roles.FirstOrDefault(r => r.Role!.Code == "ADMIN");
            if (mr == null) return Results.NotFound();
            db.MappingRoles.Remove(mr);
            await db.SaveChangesAsync();
            return Results.Ok(new { message = "Admin dibuang." });
        });
    }
}
