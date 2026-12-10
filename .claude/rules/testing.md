---
paths:
  - "tests/**/*.cs"
---

# Testing Rules (xUnit v3 & Moq)

- **Naming Convention:** Name test methods using `MethodName_StateUnderTest_ExpectedBehavior` (e.g., `HandleAsync_WhenOrderNotFound_ReturnsFailureResult`).
- **Structure:** Strictly separate tests into `// Arrange`, `// Act`, and `// Assert` sections.
- **Cancellation:** Pass `TestContext.Current.CancellationToken` to async calls; the xUnit analyzer fails the build otherwise.
- **Internal types:** `Directory.Build.props` exposes `internal` types to `<Project>.UnitTests`. Don't make a handler public just to test it.
- **Mocking with Moq:**
  - Mock interfaces (`Mock<IRepository>`), never concrete classes or `DbContext` directly.
  - Use `It.IsAny<CancellationToken>()` when setting up or verifying async repository/service calls.
  - Verify state mutations (`Verify(x => x.AddAsync(...), Times.Once)`) on command handler tests.
- **Integration tests (`YourApp.Api.IntegrationTests`):**
  - Call endpoints over HTTP through `WebApplicationFactory<Program>`, against SQL Server in a Testcontainers `MsSqlContainer`. Never use the EF Core in-memory provider.
  - Share one container per test collection, and apply migrations once when it starts.
  - Each test creates its own data and must not depend on test order.
