---
name: cqrs-slice
description: Scaffolds a new Clean Architecture CQRS Command or Query with its handler, validator, registration, Minimal API endpoint, and xUnit + Moq unit tests. Use when creating a new feature slice or endpoint.
argument-hint: "[CommandOrQueryName] [FeatureFolder]"
---

# Scaffold CQRS Slice

Create a complete vertical feature slice for **$ARGUMENTS** following the solution's Clean Architecture rules.

## 1. Inspect Existing Conventions First

Read **one** existing Command or Query folder in `src/YourApp.Application/`, its registration and its endpoint, and match them.

If there is no slice yet, read [references/example-slice.md](references/example-slice.md). Create its shared files first, then adapt its example slice. Do not copy the example `Order` feature itself.

## 2. Files to Generate

Create only the files needed for the requested Command or Query:

1. **Domain (`src/YourApp.Domain/<Feature>/`)**, only if the slice needs it
   - Entity, its errors and repository interface. Enforce business invariants here, returning `Result`.

2. **Application (`src/YourApp.Application/<Feature>/<Name>/`)**
   - `<Name>Command.cs` (or `<Name>Query.cs`): `public sealed record`.
   - `<Name>CommandHandler.cs` (or `<Name>QueryHandler.cs`): `internal sealed class` with a primary constructor. Inject interfaces, never `DbContext`, and forward the `CancellationToken`.
   - `<Name>CommandValidator.cs`: input checks only (required, length, range).
   - Register the handler in `src/YourApp.Application/DependencyInjection.cs`.

3. **Infrastructure (`src/YourApp.Infrastructure/`)**, only if the slice adds an interface or entity
   - Implement and register new repository or reader interfaces, and add the `IEntityTypeConfiguration<T>`.
   - If the schema changes, ask the user to run `/ef-migration <MigrationName>`. Do not create the migration here.

4. **Endpoint (`src/YourApp.Api/Endpoints/<Feature>Endpoints.cs`)**
   - Add the route to the feature's group, returning `TypedResults`. For a new feature, also map the group in `Program.cs`.

5. **Unit Tests (`tests/YourApp.Application.UnitTests/<Feature>/`)**
   - `<Name>CommandHandlerTests.cs` (or `<Name>QueryHandlerTests.cs`): cover the happy path and at least one failure. For Commands, verify mutations with `Times.Once` on success and `Times.Never` on failure.

## 3. Verification

While iterating, run only the new test class:

```bash
dotnet test --project tests/YourApp.Application.UnitTests/YourApp.Application.UnitTests.csproj --filter-class "*.<TestClassName>"
```

Then fix `using` order and style, and build the solution, because the unit test project does not include the endpoint:

```bash
dotnet format YourApp.slnx
dotnet build YourApp.slnx --nologo -v minimal
```
