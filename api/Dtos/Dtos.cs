namespace Api;

public record LoginRequest(string Email, string Password);
public record SetPasswordRequest(string Token, string Password);
public record ChangePasswordRequest(string CurrentPassword, string NewPassword);
public record ForgotRequest(string Email);

public record LookupRequest(string Name, bool? IsActive);
public record EmployeeRequest(string EmployeeNo, string Name, string Email, int DepartmentId, int PositionId, bool? IsActive);

public record CopyBatchRequest(string? Title, DateTime? StartAt, DateTime? EndAt);
public record BatchRequest(string Title, string? Description, DateTime? StartAt, DateTime? EndAt, string? Status, bool IsScored);
public record OptionRequest(string Text, bool IsCorrect, double? Score, int SortOrder);
public record QuestionRequest(string Text, string Type, int SortOrder, bool IsRequired, double? MaxScore, List<OptionRequest>? Options);

public record InvitationRequest(bool? All, List<int>? EmployeeIds, List<int>? DepartmentIds, List<int>? PositionIds);
public record SendEmailRequest(string Type, List<int>? InvitationIds);

public record EmailConfigRequest(string SmtpHost, int SmtpPort, string? Username, string? Password, string FromEmail, string? FromName, bool UseTls);
public record EmailContentRequest(int? BatchId, string Type, string Subject, string Body);

public record AnswerItem(int QuestionId, List<int>? AnswerIds, string? Text);
public record SaveResponseRequest(List<AnswerItem> Answers, bool Submit);
