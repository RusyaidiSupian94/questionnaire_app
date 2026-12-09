using Microsoft.AspNetCore.OpenApi;
using Microsoft.OpenApi;

namespace QuestionnaireApi.Services;

/// <summary>
/// Adds the title and the "Bearer" JWT scheme to the OpenAPI document so Swagger UI shows an Authorize button.
/// Written against Microsoft.OpenApi 2.x (the version used by Microsoft.AspNetCore.OpenApi on .NET 10+).
/// </summary>
internal sealed class ApiDocumentTransformer : IOpenApiDocumentTransformer
{
    public Task TransformAsync(OpenApiDocument document, OpenApiDocumentTransformerContext context, CancellationToken cancellationToken)
    {
        document.Info ??= new OpenApiInfo();
        document.Info.Title = "Questionnaire API";
        document.Info.Version = "v1";
        document.Info.Description = "Log masuk melalui POST /api/auth/login, salin nilai 'token', kemudian tekan Authorize dan tampal token itu.";

        document.Components ??= new OpenApiComponents();
        document.Components.SecuritySchemes ??= new Dictionary<string, IOpenApiSecurityScheme>();
        document.Components.SecuritySchemes["Bearer"] = new OpenApiSecurityScheme
        {
            Type = SecuritySchemeType.Http,
            Scheme = "bearer",
            BearerFormat = "JWT",
            Description = "JWT dari /api/auth/login. Tampal token sahaja, tanpa perkataan 'Bearer'."
        };

        document.Security ??= new List<OpenApiSecurityRequirement>();
        document.Security.Add(new OpenApiSecurityRequirement
        {
            [new OpenApiSecuritySchemeReference("Bearer", document)] = new List<string>()
        });

        return Task.CompletedTask;
    }
}
