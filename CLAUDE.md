# Project Overview
- **Stack:** .NET 10, C# 14, ASP.NET Core Minimal APIs
- **Architecture:** Clean Architecture with CQRS. Endpoints inject our own `ICommandHandler` / `IQueryHandler` interfaces directly; there is no mediator library.
- **Errors:** Our own `Result` / `Result<T>` in `Domain` for expected failures; exceptions only for unexpected ones
- **Validation:** FluentValidation for input; business invariants live in `Domain`
- **Data Access:** Entity Framework Core 10 with SQL Server
- **Testing:** xUnit v3, Moq; integration tests use `WebApplicationFactory` and Testcontainers (needs Docker)

# Solution Structure
- `src/YourApp.Domain`: Entities, Value Objects, Domain Events, Repository Interfaces, `Result` (Zero external dependencies)
- `src/YourApp.Application`: Commands, Queries, Handlers, DTOs, Validators, Application Interfaces
- `src/YourApp.Infrastructure`: EF Core `DbContext`, Configurations, Migrations, Repository Implementations, External Services
- `src/YourApp.Api`: Minimal API endpoints, Middleware, Dependency Injection (`Program.cs`)
- `tests/YourApp.Application.UnitTests`: Handler, validator and domain tests
- `tests/YourApp.Api.IntegrationTests`: Endpoint tests against a real database

# Essential Commands
Keep the output flags; they save tokens. `global.json` selects Microsoft.Testing.Platform, so VSTest options such as `--filter` do not work.
- **Build:** `dotnet build YourApp.slnx --nologo -v minimal`
- **Test one class (while iterating):** `dotnet test --project tests/YourApp.Application.UnitTests/YourApp.Application.UnitTests.csproj --filter-class "*.<TestClassName>"`
- **Test all (once, before finishing):** `dotnet test --solution YourApp.slnx`
- **Format check:** `dotnet format YourApp.slnx --verify-no-changes`
- **EF migrations:** ask the user to run `/ef-migration <MigrationName>`

# Definition of Done
- Build and test all pass. Warnings are errors: fix the cause rather than suppressing them.
- If Docker isn't available, say that the integration tests were not run.
- Exit code 8 from `dotnet test` means a project ran zero tests: the filter matched nothing, or the project has no tests yet.
- Package versions go in `Directory.Packages.props`, never in a `.csproj`.
- Never create temporary `.csx` scripts.
