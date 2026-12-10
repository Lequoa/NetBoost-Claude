# .NET Clean Architecture template for Claude Code

A starting point for .NET 10 Web APIs using Clean Architecture and CQRS, with Claude Code rules, skills, permissions and a format hook.

## Set up a new project

You need the .NET 10 SDK, Docker (for integration tests) and, on Windows, Git Bash (for the format hook).

1. Copy this folder, including the hidden files but not `.git`, to your new project's location. If you copied `.git` too, delete it from the copy so the project doesn't inherit the template's history.
2. From that copy, replace the `YourApp` placeholder and create the projects:
   ```powershell
   powershell -ExecutionPolicy Bypass -File ./setup.ps1 -Name Contoso.Orders
   ```
   On macOS or Linux, use `pwsh ./setup.ps1 -Name Contoso.Orders`.
3. Restore the EF Core tool and build:
   ```powershell
   dotnet tool restore
   dotnet build Contoso.Orders.slnx
   ```
4. Delete `setup.ps1`, `add-to-existing.ps1` and `existing-solution/`, replace this README with your own, and run `git init`.

`dotnet test` reports exit code 8 for a test project with no tests, so expect that until you add the first unit and integration tests.

## Add to an existing solution

This adds only the Claude Code files. It doesn't change your code, project files, packages or build settings. Run it from this folder, starting with a dry run:

```powershell
powershell -ExecutionPolicy Bypass -File ./add-to-existing.ps1 -Path C:\Code\Shop -WhatIf
powershell -ExecutionPolicy Bypass -File ./add-to-existing.ps1 -Path C:\Code\Shop
```

- It detects your projects, main libraries and test runner, and writes instructions to match. Check the generated `CLAUDE.md`.
- If a file already exists with different content, the new version is saved beside it as `<name>.new` for you to merge.
- If a project isn't detected, name it: `-Domain`, `-Application`, `-Infrastructure`, `-Api` or `-UnitTests`. Use `-Solution` if there are several solutions.
- The architecture rule and `cqrs-slice` need a Domain and an Application project. The format hook needs an `.editorconfig`; leave it out with `-NoFormatHook`.

The instructions it writes come from `existing-solution/*.tmpl`. The EF Core files, settings and hook come from `.claude/`.

## What's included

| Path | Purpose |
|---|---|
| `CLAUDE.md` | Stack, structure and commands; loaded in every session |
| `.claude/rules/` | Coding rules, loaded when Claude works on matching files |
| `.claude/skills/cqrs-slice/` | `/cqrs-slice CreateOrder Orders` creates a feature slice, with its endpoint and tests |
| `.claude/skills/ef-migration/` | `/ef-migration AddOrders` creates and checks a migration; only you can start it |
| `.claude/hooks/format-cs.sh` | Formats each `.cs` file after Claude edits it |
| `.claude/settings.json` | Shared permissions and hooks; personal overrides go in `.claude/settings.local.json` |
| `Directory.Build.props` | Shared build settings; warnings are errors |
| `Directory.Packages.props` | All NuGet package versions |
| `global.json` | .NET SDK version and test runner |
| `.config/dotnet-tools.json` | Pinned `dotnet-ef` version |
