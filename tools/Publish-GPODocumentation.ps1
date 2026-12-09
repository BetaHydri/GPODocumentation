#Requires -Version 5.1
<#
.SYNOPSIS
    Stages the GPODocumentation module and publishes it to the PowerShell Gallery (used by .github/workflows/publish.yml).
.DESCRIPTION
    Copies only what belongs to the released module (module and manifest, licence, READMEs, changelog, docs and examples)
    into <StagingPath>\GPODocumentation, validates the manifest and, with -Publish, pushes the package to the PowerShell
    Gallery. Without -Publish nothing is uploaded, so the script is a safe dry run that also works locally.
    Safeguards: the manifest version must match -Tag (v1.2.3), and a version that already exists in the gallery is skipped
    instead of failing, so a re-run of the pipeline is harmless.
.PARAMETER StagingPath
    Folder that receives the module folder (default: output in the repository).
.PARAMETER Tag
    Git tag of the build (for example v1.12.0). When given, the manifest version must equal the tag without the "v".
.PARAMETER Publish
    Upload the module. Needs the API key in the environment variable named by -ApiKeyVariable.
.PARAMETER ApiKeyVariable
    Name of the environment variable that holds the PowerShell Gallery API key (default: GALLERY_API_KEY).
.PARAMETER Repository
    Target repository (default: PSGallery).
.EXAMPLE
    .\tools\Publish-GPODocumentation.ps1 -Tag v1.12.0
    Stages and validates only.
.EXAMPLE
    $env:GALLERY_API_KEY = '<key>'; .\tools\Publish-GPODocumentation.ps1 -Tag v1.12.0 -Publish
#>
[CmdletBinding()]
param(
    [string]$StagingPath = (Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'output'),
    [string]$Tag,
    [switch]$Publish,
    [string]$ApiKeyVariable = 'GALLERY_API_KEY',
    [string]$Repository = 'PSGallery'
)

$ErrorActionPreference = 'Stop'
$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
$moduleName = 'GPODocumentation'
$manifestPath = Join-Path $repositoryRoot "$moduleName.psd1"

$manifest = Import-PowerShellDataFile -Path $manifestPath
$version = [string]$manifest.ModuleVersion
Write-Host ('Module {0} {1}' -f $moduleName, $version)

if ($Tag) {
    $tagVersion = $Tag -replace '^refs/tags/', '' -replace '^v', ''
    if ($tagVersion -ne $version) {
        throw "The tag '$Tag' does not match the manifest version '$version'. Update ModuleVersion in $moduleName.psd1 (and CHANGELOG.md) before tagging."
    }
}

$moduleFolder = Join-Path $StagingPath $moduleName
if (Test-Path -LiteralPath $moduleFolder) { Remove-Item -LiteralPath $moduleFolder -Recurse -Force }
$null = New-Item -ItemType Directory -Path $moduleFolder -Force

foreach ($file in "$moduleName.psm1", "$moduleName.psd1", 'LICENSE', 'README.md', 'README.de.md', 'CHANGELOG.md') {
    Copy-Item -LiteralPath (Join-Path $repositoryRoot $file) -Destination $moduleFolder
}
foreach ($folder in 'docs', 'Examples', 'Benchmarks') {
    Copy-Item -LiteralPath (Join-Path $repositoryRoot $folder) -Destination $moduleFolder -Recurse
}

$staged = Test-ModuleManifest -Path (Join-Path $moduleFolder "$moduleName.psd1") -ErrorAction Stop
$exported = @($staged.ExportedFunctions.Keys)
Write-Host ('Staged {0} files in {1}, {2} exported commands' -f @(Get-ChildItem -Path $moduleFolder -Recurse -File).Count, $moduleFolder, $exported.Count)

if (-not $Publish) {
    Write-Host 'Dry run: nothing was published (use -Publish).'
    return
}

$apiKey = [Environment]::GetEnvironmentVariable($ApiKeyVariable)
if ([string]::IsNullOrWhiteSpace($apiKey)) {
    throw "The environment variable '$ApiKeyVariable' is empty. Map the secret to it (see .github/workflows/publish.yml)."
}

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$existing = Find-Module -Name $moduleName -Repository $Repository -RequiredVersion $version -ErrorAction SilentlyContinue
if ($existing) {
    Write-Host "Version $version already exists in $Repository, nothing to publish."
    return
}

Publish-Module -Path $moduleFolder -NuGetApiKey $apiKey -Repository $Repository -ErrorAction Stop
Write-Host "Published $moduleName $version to $Repository."
