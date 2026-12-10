---
name: ef-migration
description: Generates, inspects, and verifies an Entity Framework Core migration safely. Use when adding or modifying domain entities, value objects, or EF Core configurations.
argument-hint: "[MigrationName]"
disable-model-invocation: true
---

# Safe EF Core Migration Workflow

Generate and audit the EF Core migration **$ARGUMENTS**.

## 1. Pre-Flight Check

- Verify that any new or modified entity properties have matching `IEntityTypeConfiguration<T>` mappings in `src/YourApp.Infrastructure/Persistence/Configurations/`.
- Build the startup project first using minimal output to ensure no compile errors exist:
  ```bash
  dotnet build "src/YourApp.Api/YourApp.Api.csproj" --nologo -v minimal
  ```

## 2. Generate Migration

Run the exact EF Core CLI command targeting Infrastructure and Api:

```bash
dotnet tool restore
dotnet ef migrations add $ARGUMENTS --project "src/YourApp.Infrastructure" --startup-project "src/YourApp.Api"
```

## 3. Mandatory Safety Audit

Read **only** the newly generated `<Timestamp>_$ARGUMENTS.cs` file (do **not** read `*.Designer.cs` or `*ModelSnapshot.cs`). Check `Up()` and `Down()` for:
- Unintended `DropTable` or `DropColumn` calls (caused by accidental property renames).
- Missing string length limits (`nvarchar(max)` defaults) or missing foreign key indexes.
- Incomplete `Down()` rollback logic.

## 4. Report Summary

Summarize the exact schema changes (`CreateTable`, `AddColumn`, `CreateIndex`) in 3–5 bullet points so the developer can review before applying to the database.
