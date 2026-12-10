<#
.SYNOPSIS
  Turns this template into a solution: replaces the YourApp placeholder and creates the projects.
.EXAMPLE
  ./setup.ps1 -Name Contoso.Orders
#>
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$')]
    [string]$Name
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

if (Test-Path (Join-Path $root 'src')) {
    throw "'src' already exists. Run setup only on a fresh copy of the template."
}

function Write-File([string]$Path, [string]$Content) {
    $full = Join-Path $root $Path
    New-Item -ItemType Directory -Force (Split-Path $full) | Out-Null
    # UTF-8 without BOM, also in Windows PowerShell 5.1
    [IO.File]::WriteAllText($full, $Content.Trim() + "`n")
}

# 1. Replace the placeholder in the Claude instructions
$files = @(Get-Item (Join-Path $root 'CLAUDE.md')) +
    @(Get-ChildItem (Join-Path $root '.claude') -Recurse -File -Filter *.md)
foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file.FullName)
    [IO.File]::WriteAllText($file.FullName, $text.Replace('YourApp', $Name))
}

# 2. Create the projects. Shared settings and test packages come from Directory.Build.props.
Write-File "src/$Name.Domain/$Name.Domain.csproj" @"
<Project Sdk="Microsoft.NET.Sdk">
</Project>
"@

Write-File "src/$Name.Application/$Name.Application.csproj" @"
<Project Sdk="Microsoft.NET.Sdk">

  <ItemGroup>
    <ProjectReference Include="../$Name.Domain/$Name.Domain.csproj" />
    <PackageReference Include="FluentValidation.DependencyInjectionExtensions" />
  </ItemGroup>

</Project>
"@

Write-File "src/$Name.Infrastructure/$Name.Infrastructure.csproj" @"
<Project Sdk="Microsoft.NET.Sdk">

  <ItemGroup>
    <ProjectReference Include="../$Name.Application/$Name.Application.csproj" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.SqlServer" />
  </ItemGroup>

</Project>
"@

Write-File "src/$Name.Api/$Name.Api.csproj" @"
<Project Sdk="Microsoft.NET.Sdk.Web">

  <ItemGroup>
    <ProjectReference Include="../$Name.Application/$Name.Application.csproj" />
    <ProjectReference Include="../$Name.Infrastructure/$Name.Infrastructure.csproj" />
    <PackageReference Include="Microsoft.EntityFrameworkCore.Design" PrivateAssets="all" />
  </ItemGroup>

</Project>
"@

Write-File "src/$Name.Api/Program.cs" @'
var builder = WebApplication.CreateBuilder(args);

builder.Services.AddProblemDetails();

var app = builder.Build();

app.UseExceptionHandler();

app.Run();
'@

Write-File "tests/$Name.Application.UnitTests/$Name.Application.UnitTests.csproj" @"
<Project Sdk="Microsoft.NET.Sdk">

  <ItemGroup>
    <ProjectReference Include="../../src/$Name.Application/$Name.Application.csproj" />
    <PackageReference Include="Moq" />
  </ItemGroup>

</Project>
"@

Write-File "tests/$Name.Api.IntegrationTests/$Name.Api.IntegrationTests.csproj" @"
<Project Sdk="Microsoft.NET.Sdk">

  <ItemGroup>
    <ProjectReference Include="../../src/$Name.Api/$Name.Api.csproj" />
    <PackageReference Include="Microsoft.AspNetCore.Mvc.Testing" />
    <PackageReference Include="Testcontainers.MsSql" />
  </ItemGroup>

</Project>
"@

# 3. Create the solution
Write-File "$Name.slnx" @"
<Solution>
  <Folder Name="/src/">
    <Project Path="src/$Name.Api/$Name.Api.csproj" />
    <Project Path="src/$Name.Application/$Name.Application.csproj" />
    <Project Path="src/$Name.Domain/$Name.Domain.csproj" />
    <Project Path="src/$Name.Infrastructure/$Name.Infrastructure.csproj" />
  </Folder>
  <Folder Name="/tests/">
    <Project Path="tests/$Name.Api.IntegrationTests/$Name.Api.IntegrationTests.csproj" />
    <Project Path="tests/$Name.Application.UnitTests/$Name.Application.UnitTests.csproj" />
  </Folder>
</Solution>
"@

Write-Host "Created $Name.slnx. Next: dotnet tool restore; dotnet build $Name.slnx"
