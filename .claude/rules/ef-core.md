---
paths:
  - "src/YourApp.Infrastructure/**/*.cs"
---

# Entity Framework Core Guardrails

- **Read Optimization:** Always append `.AsNoTracking()` (or `.AsNoTrackingWithIdentityResolution()`) to read-only queries.
- **Projections:** Project directly to DTOs using `.Select(...)` in queries rather than fetching full entity graphs into memory.
- **Configuration:** Define entity mappings using `IEntityTypeConfiguration<T>` classes in `Infrastructure/Persistence/Configurations/` rather than cluttering `OnModelCreating`.
- **Migrations:** Never hand-edit generated `*.Designer.cs` or `*ModelSnapshot.cs` files. Always inspect generated migration `Up()` and `Down()` methods for unintended table drops or column rebuilds before finishing.
