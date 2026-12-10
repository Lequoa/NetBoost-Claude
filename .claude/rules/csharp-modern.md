---
paths:
  - "**/*.cs"
---

# Modern C# 14 & .NET 10 Standards

`.editorconfig` enforces file-scoped namespaces, braces, accessibility modifiers and unused usings. These rules cover the rest.

- **Types:** Prefer `record` or `readonly record struct` for DTOs, Commands, Queries, and Value Objects.
- **Constructors & Modifiers:** Use primary constructors for dependency injection. Mark classes `sealed` unless explicitly designed for inheritance. Default to `internal` visibility for handlers, validators and infrastructure implementations.
- **Syntax:** Use collection expressions (`[]`), target-typed `new()`, and pattern matching (`is`, `switch` expressions) over verbose `if-else` blocks.
- **Nullability:** Never use the null-forgiving operator (`!`) to silence warnings; handle nulls explicitly or use `ArgumentNullException.ThrowIfNull()`.
- **Async:** Suffix asynchronous methods with `Async` (except test methods) and always accept and forward `CancellationToken cancellationToken = default`.
- **Forbidden:** Never use `#region` directives.
