#Requires -Version 5.1
<#
.SYNOPSIS
    Runs all Pester tests of GPODocumentation (also used by the GitHub Actions workflow).
.DESCRIPTION
    Installs Pester 5.7.1 and PSScriptAnalyzer for the current user when they are missing (skip with -SkipInstall),
    runs every *.Tests.ps1 file of the Tests folder, writes an NUnit result file and ends the process with a non-zero exit
    code when a test fails. Works in Windows PowerShell 5.1 and PowerShell 7. The tests need neither RSAT nor a domain.
.PARAMETER SkipInstall
    Do not install missing modules (use what is available).
.PARAMETER ResultPath
    Folder for TestResults.xml (default: TestResults in the repository).
.EXAMPLE
    pwsh -NoProfile -File .\tools\Invoke-Tests.ps1
.EXAMPLE
    powershell.exe -NoProfile -File .\tools\Invoke-Tests.ps1 -SkipInstall
#>
[CmdletBinding()]
param(
    [switch]$SkipInstall,
    [string]$ResultPath = (Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'TestResults')
)

$ErrorActionPreference = 'Stop'
$repository = Split-Path -Path $PSScriptRoot -Parent
$pesterVersion = [version]'5.7.1'

if (-not $SkipInstall) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not (Get-Module -ListAvailable -Name Pester | Where-Object Version -eq $pesterVersion)) {
        Install-Module -Name Pester -RequiredVersion $pesterVersion -Scope CurrentUser -Force -SkipPublisherCheck
    }
    if (-not (Get-Module -ListAvailable -Name PSScriptAnalyzer)) {
        Install-Module -Name PSScriptAnalyzer -Scope CurrentUser -Force -SkipPublisherCheck
    }
}

Import-Module -Name Pester -RequiredVersion $pesterVersion -Force
$null = New-Item -ItemType Directory -Path $ResultPath -Force

$configuration = New-PesterConfiguration
$configuration.Run.Path = Join-Path $repository 'Tests'
$configuration.Run.Exit = $true
$configuration.Output.Verbosity = 'Normal'
$configuration.TestResult.Enabled = $true
$configuration.TestResult.OutputFormat = 'NUnitXml'
$configuration.TestResult.OutputPath = Join-Path $ResultPath 'TestResults.xml'

'PowerShell {0} ({1}), Pester {2}, PSScriptAnalyzer {3}' -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, $pesterVersion,
$(if (Get-Module -ListAvailable -Name PSScriptAnalyzer) { 'available' } else { 'NOT available (the analyzer test is skipped)' })
Invoke-Pester -Configuration $configuration
