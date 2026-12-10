---
paths:
  - "src/YourApp.Domain/**/*.cs"
  - "src/YourApp.Application/**/*.cs"
  - "src/YourApp.Api/**/*.cs"
---

# Clean Architecture & CQRS Boundaries

- **Strict Dependency Rule:**
  - `Domain` must not reference other projects or any NuGet package.
  - `Application` may only reference the `Domain` project, plus FluentValidation and DI abstractions. Never use EF Core or `DbContext` there.
- **Commands:** Mutate state and return `Result<T>`, where `T` is usually the affected resource's ID—never a domain entity. Load and save through repository interfaces and `IUnitOfWork`.
- **Queries:** Read-only, returning DTOs. Read through an `I<Feature>Reader` interface defined in `Application`; `Infrastructure` implements it by projecting directly to the DTO.
- **Validation:** Validators check the shape of the input (required, length, range). Business invariants belong in `Domain` factory methods and entity methods, which return `Result`.
- **Registration:** Register each handler in `Application/DependencyInjection.cs`. `AddCommandHandler` also runs the command's validators before the handler.
- **Endpoints (`Api`):** Keep endpoints thin. Bind the request, call the injected handler, and map the result to `TypedResults`; map errors to problem details in one shared place.
