namespace QuestionnaireApi.Data;

public class User
{
    public int Id { get; set; }
    public string Email { get; set; } = "";
    public string PasswordHash { get; set; } = "!";   // "!" = password not set yet
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public Employee? Employee { get; set; }
}

public class PasswordToken
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public string TokenHash { get; set; } = "";
    public DateTime ExpiresAt { get; set; }
    public DateTime? UsedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

/// <summary>Shared shape of Department and Position. Not mapped itself.</summary>
public abstract class Lookup
{
    public int Id { get; set; }
    public string Name { get; set; } = "";
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

public class Department : Lookup { }
public class Position : Lookup { }

public class Employee
{
    public int Id { get; set; }
    public int UserId { get; set; }
    public string EmployeeNo { get; set; } = "";
    public string Name { get; set; } = "";
    public string Email { get; set; } = "";
    public int DepartmentId { get; set; }
    public int PositionId { get; set; }
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

    public User? User { get; set; }
    public Department? Department { get; set; }
    public Position? Position { get; set; }
    public List<MappingRole> Roles { get; set; } = new();
}

public class Role
{
    public int Id { get; set; }
    public string Code { get; set; } = "";
    public string Name { get; set; } = "";
}

public class MappingRole
{
    public int EmployeeId { get; set; }
    public int RoleId { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public Role? Role { get; set; }
}

public class Batch
{
    public int Id { get; set; }
    public string Title { get; set; } = "";
    public string? Description { get; set; }
    public DateTime? StartAt { get; set; }
    public DateTime? EndAt { get; set; }
    public string Status { get; set; } = "draft";   // draft | active | closed
    public bool IsScored { get; set; }
    public int CreatedBy { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public List<Question> Questions { get; set; } = new();
}

public class Question
{
    public int Id { get; set; }
    public int BatchId { get; set; }
    public string Text { get; set; } = "";
    public string Type { get; set; } = "single";   // single | multiple | text
    public int SortOrder { get; set; }
    public bool IsRequired { get; set; } = true;
    public double? MaxScore { get; set; }
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public List<MappingAnswer> Options { get; set; } = new();
}

public class Answer
{
    public int Id { get; set; }
    public string Text { get; set; } = "";
    public bool IsActive { get; set; } = true;
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

public class MappingAnswer
{
    public int QuestionId { get; set; }
    public int AnswerId { get; set; }
    public int SortOrder { get; set; }
    public bool IsCorrect { get; set; }
    public double? Score { get; set; }
    public Question? Question { get; set; }
    public Answer? Answer { get; set; }
}

public class BatchInvitation
{
    public int Id { get; set; }
    public int BatchId { get; set; }
    public int UserId { get; set; }
    public string Token { get; set; } = "";
    public DateTime? SentAt { get; set; }
    public DateTime? LastRemindedAt { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public Batch? Batch { get; set; }
    public User? User { get; set; }
}

public class Submission
{
    public int Id { get; set; }
    public int BatchId { get; set; }
    public int UserId { get; set; }
    public string Status { get; set; } = "draft";   // draft | submitted
    public DateTime StartedAt { get; set; } = DateTime.UtcNow;
    public DateTime? SubmittedAt { get; set; }
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public double? TotalScore { get; set; }
    public User? User { get; set; }
    public List<Result> Results { get; set; } = new();
}

public class Result
{
    public int Id { get; set; }
    public int SubmissionId { get; set; }
    public int QuestionId { get; set; }
    public int? AnswerId { get; set; }
    public string? AnswerText { get; set; }
    public double? Score { get; set; }
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
    public Submission? Submission { get; set; }
}

public class EmailConfig
{
    public int Id { get; set; } = 1;
    public string SmtpHost { get; set; } = "";
    public int SmtpPort { get; set; } = 587;
    public string? Username { get; set; }
    public string? PasswordEncrypted { get; set; }
    public string FromEmail { get; set; } = "";
    public string? FromName { get; set; }
    public bool UseTls { get; set; } = true;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

public class EmailContent
{
    public int Id { get; set; }
    public int? BatchId { get; set; }
    public string Type { get; set; } = "invite";   // invite | reminder | thanks | set_password
    public string Subject { get; set; } = "";
    public string Body { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
    public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
}

public class EmailLog
{
    public int Id { get; set; }
    public int EmailContentId { get; set; }
    public int? BatchId { get; set; }
    public int UserId { get; set; }
    public string Status { get; set; } = "sent";   // sent | failed
    public string? Error { get; set; }
    public DateTime SentAt { get; set; } = DateTime.UtcNow;
    public int? SentBy { get; set; }
}
