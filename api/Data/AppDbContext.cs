using System.Text;
using Microsoft.EntityFrameworkCore;

namespace QuestionnaireApi.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options)
{
    public DbSet<User> Users => Set<User>();
    public DbSet<PasswordToken> PasswordTokens => Set<PasswordToken>();
    public DbSet<Department> Departments => Set<Department>();
    public DbSet<Position> Positions => Set<Position>();
    public DbSet<Employee> Employees => Set<Employee>();
    public DbSet<Role> Roles => Set<Role>();
    public DbSet<MappingRole> MappingRoles => Set<MappingRole>();
    public DbSet<Batch> Batches => Set<Batch>();
    public DbSet<Question> Questions => Set<Question>();
    public DbSet<Answer> Answers => Set<Answer>();
    public DbSet<MappingAnswer> MappingAnswers => Set<MappingAnswer>();
    public DbSet<BatchInvitation> BatchInvitations => Set<BatchInvitation>();
    public DbSet<Submission> Submissions => Set<Submission>();
    public DbSet<Result> Results => Set<Result>();
    public DbSet<EmailConfig> EmailConfigs => Set<EmailConfig>();
    public DbSet<EmailContent> EmailContents => Set<EmailContent>();
    public DbSet<EmailLog> EmailLogs => Set<EmailLog>();

    protected override void OnModelCreating(ModelBuilder mb)
    {
        mb.Ignore<Lookup>();
        mb.Entity<MappingRole>().HasKey(x => new { x.EmployeeId, x.RoleId });
        mb.Entity<MappingAnswer>().HasKey(x => new { x.QuestionId, x.AnswerId });
        mb.Entity<EmailConfig>().Property(x => x.Id).ValueGeneratedNever();

        // Map to the snake_case tables/columns defined in db/schema.sqlite.sql
        foreach (var entity in mb.Model.GetEntityTypes())
        {
            entity.SetTableName(Snake(entity.ClrType.Name));
            foreach (var p in entity.GetProperties())
                p.SetColumnName(Snake(p.Name));
        }
    }

    private static string Snake(string name)
    {
        var sb = new StringBuilder();
        for (var i = 0; i < name.Length; i++)
        {
            var c = name[i];
            if (char.IsUpper(c))
            {
                if (i > 0) sb.Append('_');
                sb.Append(char.ToLowerInvariant(c));
            }
            else sb.Append(c);
        }
        return sb.ToString();
    }
}
