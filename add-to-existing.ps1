<#
.SYNOPSIS
  Adds the Claude Code setup (CLAUDE.md, rules, skills, permissions, format hook) to an existing .NET solution.
.DESCRIPTION
  Detects the solution's projects, packages and test runner, and writes instructions that match them.
  Does not touch source code, project files, package versions or build settings.
  Never overwrites a file: if one exists with different content, the new version is saved beside it as <name>.new.
.PARAMETER Path
  The repository root, where CLAUDE.md and .claude will go.
.PARAMETER Solution
  The .sln or .slnx, relative to Path. Needed only if there is more than one.
.PARAMETER Domain
  Project name, if it is not detected. The same applies to Application, Infrastructure, Api and UnitTests.
.PARAMETER NoFormatHook
  Leaves out the hook that formats each .cs file Claude edits.
.EXAMPLE
  ./add-to-existing.ps1 -Path C:\Code\Shop -WhatIf
.EXAMPLE
  ./add-to-existing.ps1 -Path C:\Code\Shop -Domain Shop.Core -Api Shop.Host
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string]$Path,
    [string]$Solution,
    [string]$Domain,
    [string]$Application,
    [string]$Infrastructure,
    [string]$Api,
    [string]$UnitTests,
    [switch]$NoFormatHook
)

$ErrorActionPreference = 'Stop'
$template = $PSScriptRoot
$root = (Resolve-Path -LiteralPath $Path).ProviderPath.TrimEnd('\', '/')
if ($root -eq $template.TrimEnd('\', '/')) { throw 'Path is the template itself. Point it at your existing solution.' }

$notes = New-Object System.Collections.Generic.List[string]
$report = New-Object System.Collections.Generic.List[object]

function Get-RelativePath([string]$Full) {
    $relative = $Full.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
    if ($relative) { $relative } else { '.' }
}

function Read-Template([string]$RelativePath) {
    [IO.File]::ReadAllText((Join-Path $template $RelativePath)).Replace("`r`n", "`n")
}

function Add-File([string]$RelativePath, [string]$Content) {
    $target = Join-Path $root $RelativePath
    $status = 'created'
    if (Test-Path -LiteralPath $target) {
        if ([IO.File]::ReadAllText($target).Replace("`r`n", "`n") -ceq $Content) {
            $report.Add([pscustomobject]@{ Status = 'unchanged'; File = $RelativePath })
            return
        }
        $target += '.new'
        $RelativePath += '.new'
        $status = 'TO MERGE'
    }
    if ($PSCmdlet.ShouldProcess($target, 'Write file')) {
        [IO.Directory]::CreateDirectory((Split-Path $target)) | Out-Null
        [IO.File]::WriteAllText($target, $Content)   # UTF-8 without BOM
    }
    $report.Add([pscustomobject]@{ Status = $status; File = $RelativePath })
}

# --- 1. Find the solution and its projects ---

if ($Solution) {
    $solutionFile = Get-Item -LiteralPath (Join-Path $root $Solution)
}
else {
    $found = @()
    foreach ($folder in @($root, (Join-Path $root 'src'))) {
        if (-not $found -and (Test-Path -LiteralPath $folder)) {
            $found = @(Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Extension -in '.sln', '.slnx' })
        }
    }
    if ($found.Count -eq 0) { throw "No .sln or .slnx found in '$root' or its src folder. Pass -Solution." }
    if ($found.Count -gt 1) { throw "Several solutions found ($($found.Name -join ', ')). Pass -Solution." }
    $solutionFile = $found[0]
}
$solutionPath = Get-RelativePath $solutionFile.FullName

$allText = ''       # every project and shared props file, for solution-wide facts
$seenProps = @{}
$projects = foreach ($match in [regex]::Matches([IO.File]::ReadAllText($solutionFile.FullName), '"([^"]+\.csproj)"')) {
    $full = [IO.Path]::GetFullPath((Join-Path $solutionFile.DirectoryName $match.Groups[1].Value.Replace('\', '/')))
    if (-not (Test-Path -LiteralPath $full)) { $notes.Add("Project not found on disk: $full"); continue }
    if (-not $full.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
        $notes.Add("Skipped a project outside Path: $full"); continue
    }

    $text = [IO.File]::ReadAllText($full)
    $allText += $text
    $folder = Split-Path $full
    while ($folder.Length -ge $root.Length) {
        $props = Join-Path $folder 'Directory.Build.props'
        if (-not $seenProps[$props] -and (Test-Path -LiteralPath $props)) { $allText += [IO.File]::ReadAllText($props) }
        $seenProps[$props] = $true
        $folder = Split-Path $folder
    }

    $name = [IO.Path]::GetFileNameWithoutExtension($full)
    [pscustomobject]@{
        Name   = $name
        File   = Get-RelativePath $full
        Folder = Get-RelativePath (Split-Path $full)
        IsWeb  = $text -match 'Microsoft\.NET\.Sdk\.Web"'
        IsTest = $name -match 'Tests?$' -or $text -match '"(Microsoft\.NET\.Test\.Sdk|xunit(\.v3)?|NUnit|MSTest)"|MSTest\.Sdk'
    }
}
$projects = @($projects)
if ($projects.Count -eq 0) { throw "No C# projects found in $solutionPath." }

function Find-Project([string]$Role, [string]$Override, [object[]]$Candidates) {
    if ($Override) {
        $project = $projects | Where-Object Name -eq $Override
        if (-not $project) { throw "-${Role}: there is no project named '$Override' in $solutionPath." }
        return $project
    }
    if ($Candidates.Count -gt 1) {
        $notes.Add("Several $Role projects found ($($Candidates.Name -join ', ')). Pass -$Role to choose one.")
    }
    if ($Candidates.Count -eq 1) { $Candidates[0] }
}

$code = @($projects | Where-Object { -not $_.IsTest })
$tests = @($projects | Where-Object IsTest)

$domainProject = Find-Project 'Domain' $Domain @($code | Where-Object Name -match '(^|\.)Domain$')
$applicationProject = Find-Project 'Application' $Application @($code | Where-Object Name -match '(^|\.)Application$')
$infrastructureProject = Find-Project 'Infrastructure' $Infrastructure @($code | Where-Object Name -match '(^|\.)(Infrastructure|Persistence)$')
$apiCandidates = @($code | Where-Object { $_.IsWeb -and $_.Name -match '(^|\.)(Web)?Api$' })
if ($apiCandidates.Count -eq 0) { $apiCandidates = @($code | Where-Object IsWeb) }
$apiProject = Find-Project 'Api' $Api $apiCandidates

$unitCandidates = @($tests | Where-Object Name -match 'Application\.?(Unit)?Tests?$')
if ($unitCandidates.Count -eq 0) { $unitCandidates = @($tests | Where-Object Name -match 'Unit\.?Tests?$') }
if ($unitCandidates.Count -eq 0 -and $tests.Count -eq 1) { $unitCandidates = $tests }
$unitProject = Find-Project 'UnitTests' $UnitTests $unitCandidates

# --- 2. Detect packages, frameworks and the test runner ---

$packages = @([regex]::Matches($allText, '<PackageReference\s[^>]*?Include="([^"]+)"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)

function Find-Package($Map) {
    $names = foreach ($pattern in $Map.Keys) { if ($packages -match $pattern) { $Map[$pattern] } }
    @($names | Select-Object -Unique) -join ', '
}

$frameworks = @([regex]::Matches($allText, '<TargetFrameworks?>([^<$]+)<') | ForEach-Object { $_.Groups[1].Value.Split(';') } | Where-Object { $_ } | Sort-Object -Unique) -join ', '
if (-not $frameworks) { $notes.Add('Could not detect the target framework.') }
$database = Find-Package ([ordered]@{
        '^Microsoft\.EntityFrameworkCore\.SqlServer$' = 'SQL Server'
        '^Npgsql\.EntityFrameworkCore'                = 'PostgreSQL'
        '^Microsoft\.EntityFrameworkCore\.Sqlite$'    = 'SQLite'
        'EntityFrameworkCore\.MySql|^MySql\.EntityFrameworkCore' = 'MySQL'
        '^Oracle\.EntityFrameworkCore'                = 'Oracle'
        '^Microsoft\.EntityFrameworkCore\.Cosmos$'    = 'Cosmos DB'
    })
$usesEf = [bool]($packages -match 'EntityFrameworkCore')
$dispatch = Find-Package ([ordered]@{ '^MediatR$' = 'MediatR'; '^Mediator\.' = 'Mediator (source generated)'; '^WolverineFx' = 'Wolverine'; '^MassTransit' = 'MassTransit' })
$validation = Find-Package ([ordered]@{ '^FluentValidation' = 'FluentValidation' })
$results = Find-Package ([ordered]@{ '^ErrorOr$' = 'ErrorOr'; '^FluentResults$' = 'FluentResults'; '^Ardalis\.Result' = 'Ardalis.Result'; '^OneOf$' = 'OneOf' })
$testStack = Find-Package ([ordered]@{
        '^xunit\.v3' = 'xUnit v3'; '^xunit(\.core)?$' = 'xUnit'; '^NUnit$' = 'NUnit'; '^MSTest' = 'MSTest'; '^TUnit$' = 'TUnit'
        '^Moq$' = 'Moq'; '^NSubstitute$' = 'NSubstitute'; '^FakeItEasy$' = 'FakeItEasy'
        '^FluentAssertions$' = 'FluentAssertions'; '^AwesomeAssertions$' = 'AwesomeAssertions'; '^Shouldly$' = 'Shouldly'
        '^Testcontainers' = 'Testcontainers'
    })

$globalJson = Join-Path $root 'global.json'
$newRunner = (Test-Path -LiteralPath $globalJson) -and ([IO.File]::ReadAllText($globalJson) -match '"runner"\s*:\s*"Microsoft\.Testing\.Platform"')

$testProjectFile = '<TestProject>.csproj'
if ($unitProject) { $testProjectFile = $unitProject.File }
if ($newRunner) {
    $testAll = "dotnet test --solution `"$solutionPath`""
    $testFilter = '--filter "FullyQualifiedName~<TestClassName>"'
    if ($testStack -match 'xUnit v3') { $testFilter = '--filter-class "*.<TestClassName>"' }
    $testOne = "dotnet test --project `"$testProjectFile`" $testFilter"
}
else {
    $testAll = "dotnet test `"$solutionPath`" --nologo -v minimal"
    $testOne = "dotnet test `"$testProjectFile`" --nologo -v minimal --filter `"FullyQualifiedName~<TestClassName>`""
}
$build = "dotnet build `"$solutionPath`" --nologo -v minimal"

# --- 3. Compose the instructions ---

$layered = $domainProject -and $applicationProject
$migrations = $usesEf -and $infrastructureProject -and $apiProject

$stack = @()
if ($frameworks) { $stack += "- **Target framework:** $frameworks" }
if ($layered) { $stack += '- **Architecture:** Layered (Domain, Application, outer layers)' }
if ($dispatch) { $stack += "- **Messaging:** $dispatch" }
if ($validation) { $stack += "- **Validation:** $validation" }
if ($results) { $stack += "- **Result type:** $results" }
if ($usesEf) {
    $line = '- **Data access:** Entity Framework Core'
    if ($database) { $line += " ($database)" }
    $stack += $line
}
if ($testStack) { $stack += "- **Testing:** $testStack" }

$structure = @()
$described = @()
foreach ($entry in @(
        @($domainProject, 'Entities, value objects and business rules'),
        @($applicationProject, 'Use cases and application interfaces'),
        @($infrastructureProject, 'Data access and external services'),
        @($apiProject, 'Web entry point and dependency injection'))) {
    if ($entry[0]) {
        $structure += "- ``$($entry[0].Folder)``: $($entry[1])"
        $described += $entry[0].Name
    }
}
$others = @($projects | Where-Object { $_.Name -notin $described })
if ($others.Count -le 15) {
    foreach ($project in $others) {
        $suffix = ''
        if ($project.IsTest) { $suffix = ': Tests' }
        $structure += "- ``$($project.Folder)``$suffix"
    }
}
else {
    $structure += "- $($others.Count) other projects: run ``dotnet sln `"$solutionPath`" list``"
}

$commands = @("- **Build:** ``$build``")
if ($tests.Count -gt 0) {
    $commands += "- **Test one class (while iterating):** ``$testOne``"
    $commands += "- **Test all (once, before finishing):** ``$testAll``"
}
if ($migrations) { $commands += '- **EF migrations:** ask the user to run `/ef-migration <MigrationName>`' }

$done = @()
if (Test-Path -LiteralPath (Join-Path $root 'Directory.Packages.props')) {
    $done += '- Package versions go in `Directory.Packages.props`, never in a `.csproj`.'
}

$configurations = $null
if ($infrastructureProject) {
    $configurations = "$($infrastructureProject.Folder)/Persistence/Configurations"
    $example = Get-ChildItem -LiteralPath (Join-Path $root $infrastructureProject.Folder) -Recurse -File -Filter *.cs |
        Where-Object { $_.FullName -notmatch '[\\/](bin|obj)[\\/]' } |
        Select-String -Pattern ':\s*IEntityTypeConfiguration<' -List | Select-Object -First 1
    if ($example) { $configurations = Get-RelativePath (Split-Path $example.Path) }
}

function Format-Globs([object[]]$Items) {
    $globs = foreach ($item in $Items) {
        if ($item) { '  - "' + ($item.Folder + '/').Replace('./', '') + '**/*.cs"' }
    }
    $globs -join "`n"
}

$tokens = @{
    Stack = $stack -join "`n"; Structure = $structure -join "`n"; Commands = $commands -join "`n"; Done = $done -join "`n"
    Frameworks = $frameworks; TestStack = $testStack; Build = $build; TestOne = $testOne
    LayerGlobs = Format-Globs @($domainProject, $applicationProject, $apiProject)
    TestGlobs = Format-Globs $tests
}
if (-not $frameworks) { $tokens.Frameworks = 'the framework set in each project file' }
if (-not $testStack) { $tokens.TestStack = 'see the test project files' }
if ($layered) { $tokens.Domain = $domainProject.Folder; $tokens.Application = $applicationProject.Folder }

function Expand-Template([string]$Name) {
    $text = Read-Template "existing-solution/$Name.tmpl"
    foreach ($key in $tokens.Keys) { $text = $text.Replace("{{$key}}", [string]$tokens[$key]) }
    $text.TrimEnd() + "`n"
}

# The EF files are shared with setup.ps1, so only their paths need to change.
function Convert-EfTemplate([string]$RelativePath) {
    $text = Read-Template $RelativePath
    $text = $text.Replace('src/YourApp.Infrastructure/Persistence/Configurations', $configurations)
    $text = $text.Replace('`Infrastructure/Persistence/Configurations/`', "``$configurations/``")
    $text = $text.Replace('src/YourApp.Infrastructure', $infrastructureProject.Folder)
    if ($apiProject) {
        $text = $text.Replace('src/YourApp.Api/YourApp.Api.csproj', $apiProject.File).Replace('src/YourApp.Api', $apiProject.Folder)
    }
    if ($database -and $database -notmatch 'SQL Server') { $text = $text.Replace(' (`nvarchar(max)` defaults)', '') }
    $manifests = @('.config/dotnet-tools.json', 'dotnet-tools.json') | ForEach-Object { Join-Path $root $_ }
    $hasTool = $manifests | Where-Object { (Test-Path -LiteralPath $_) -and [IO.File]::ReadAllText($_) -match '"dotnet-ef"' }
    if (-not $hasTool) { $text = $text.Replace("dotnet tool restore`n", '') }
    $text
}

# --- 4. Write the files ---

Add-File 'CLAUDE.md' (Expand-Template 'CLAUDE.md')
Add-File '.claude/rules/csharp-modern.md' (Expand-Template 'csharp-modern.md')
if ($tests.Count -gt 0) { Add-File '.claude/rules/testing.md' (Expand-Template 'testing.md') }
else { $notes.Add('No test projects found: skipped the testing rule.') }

if ($layered) {
    Add-File '.claude/rules/clean-arch-cqrs.md' (Expand-Template 'clean-arch-cqrs.md')
    Add-File '.claude/skills/cqrs-slice/SKILL.md' (Expand-Template 'cqrs-slice.md')
}
else {
    $notes.Add('No single Domain and Application project found: skipped the architecture rule and cqrs-slice skill. If the projects have other names, pass -Domain and -Application.')
}

if ($usesEf -and $infrastructureProject) { Add-File '.claude/rules/ef-core.md' (Convert-EfTemplate '.claude/rules/ef-core.md') }
if ($migrations) { Add-File '.claude/skills/ef-migration/SKILL.md' (Convert-EfTemplate '.claude/skills/ef-migration/SKILL.md') }
elseif ($usesEf) { $notes.Add('EF Core found, but not a single Infrastructure and Api project: skipped the ef-migration skill. Pass -Infrastructure and -Api.') }

# Without an .editorconfig, dotnet format would impose its defaults on your files.
$settings = Read-Template '.claude/settings.json'
if (-not $NoFormatHook -and -not (Test-Path -LiteralPath (Join-Path $root '.editorconfig'))) {
    $NoFormatHook = $true
    $notes.Add('No .editorconfig in Path: left out the format hook. To get it, add one, run this again and merge settings.json.new.')
}
if ($NoFormatHook) {
    $settings = [regex]::Replace($settings, ',\s*"hooks":\s*\{.*$', "`n}`n", 'Singleline')
    $settings | ConvertFrom-Json | Out-Null   # stop here if the result is not valid JSON
}
else {
    Add-File '.claude/hooks/format-cs.sh' (Read-Template '.claude/hooks/format-cs.sh')
    Add-File '.claude/hooks/.gitattributes' (Read-Template '.claude/hooks/.gitattributes')
}
Add-File '.claude/settings.json' $settings

$gitignore = Join-Path $root '.gitignore'
if (Test-Path -LiteralPath $gitignore) {
    $text = [IO.File]::ReadAllText($gitignore)
    if ($text -notmatch 'settings\.local\.json') {
        $newLine = "`n"
        if ($text.Contains("`r`n")) { $newLine = "`r`n" }
        $lines = @('', '# Claude Code personal settings', '.claude/settings.local.json', 'CLAUDE.local.md', '') -join $newLine
        if ($text -and -not $text.EndsWith("`n")) { $lines = $newLine + $lines }
        if ($PSCmdlet.ShouldProcess($gitignore, 'Append Claude Code entries')) { [IO.File]::AppendAllText($gitignore, $lines) }
        $report.Add([pscustomobject]@{ Status = 'appended'; File = '.gitignore' })
    }
}

# --- 5. Report ---

Write-Host "`nSolution: $solutionPath ($($projects.Count) projects)"
foreach ($role in @(
        @('Domain', $domainProject), @('Application', $applicationProject), @('Infrastructure', $infrastructureProject),
        @('Api', $apiProject), @('UnitTests', $unitProject))) {
    $value = '(none)'
    if ($role[1]) { $value = $role[1].Folder }
    Write-Host ('  {0,-15} {1}' -f $role[0], $value)
}
if ($WhatIfPreference) { Write-Host "`nDry run, nothing was written. Planned files:" } else { Write-Host "`nFiles:" }
foreach ($item in $report) { Write-Host ('  {0,-10} {1}' -f $item.Status, $item.File) }
if ($notes.Count -gt 0) {
    Write-Host "`nNotes:"
    foreach ($note in $notes) { Write-Host "  - $note" }
}
if ($report.Status -contains 'TO MERGE') {
    Write-Host "`nSome files already existed and were left as they are. Merge each .new file into the original, then delete it."
}
