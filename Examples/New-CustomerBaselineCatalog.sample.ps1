<#
.SYNOPSIS
    Sample: turn the effective policy of a domain controller or member server OU into a customer baseline catalog and test systems against it.
.DESCRIPTION
    A customer applies several GPOs to its servers: first a Microsoft baseline, then its own GPOs that improve or override single settings.
    What really counts is the result after precedence. This script makes that result the customer's own baseline:

    1. Take a documentation run of the domain (New-GPODocumentation, optionally with -SkipBackup). The run holds the GPOs, their links and their settings.
    2. New-GPOBenchmarkCatalog -RunPath resolves the GPOs of the OU in precedence order and writes every testable computer setting with the
       value that wins as a check (<Name>.catalog.json). The reference of a check names the winning GPO and the GPOs it overrides.
    3. The script lists the settings where the customer overrides another GPO (typically the baseline), so you see what the customer changed on purpose.
    4. With -Computer the systems are tested live against the new catalog (-ReadSystemState also reads the real state of each system: Confirmed or Drift).
       With -RunPath of a later run, drift of the policy itself is found offline.
.PARAMETER RunPath
    Run folder of New-GPODocumentation, for example D:\Docs\corp.local\20261209-080000.
.PARAMETER Name
    Profile name of the customer baseline, for example CUST-DC. Put a date or version in it when you keep several.
.PARAMETER TargetOu
    Distinguished name of the OU whose effective policy is converted (default: the Domain Controllers OU of the run).
.PARAMETER CatalogFolder
    Folder for the catalog (default: .\Catalogs).
.PARAMETER ExcludeConditional
    Leave out settings that only come from GPOs with security filtering or a WMI filter (they do not apply to every system of the OU).
.PARAMETER Computer
    Optional computers to test live against the new catalog, for example DC01, DC02. Needs RSAT, a domain account and, with -ReadSystemState, local admin and WinRM.
.PARAMETER ReadSystemState
    With -Computer: also read the real state of each system and compare it with the GPO result.
.PARAMETER Force
    Replace an existing catalog.
.EXAMPLE
    .\New-CustomerBaselineCatalog.sample.ps1 -RunPath D:\Docs\corp.local\20261209-080000 -Name CUST-DC -CatalogFolder D:\Catalogs

    Creates D:\Catalogs\CUST-DC.catalog.json from the Domain Controllers OU and lists what the customer overrides.
.EXAMPLE
    .\New-CustomerBaselineCatalog.sample.ps1 -RunPath D:\Docs\corp.local\20261209-080000 -Name CUST-SRV -TargetOu 'OU=Server,DC=corp,DC=local' -Computer SRV01, SRV02 -ReadSystemState

    Customer baseline of the member server OU, and a live test of two servers including their real state.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RunPath,
    [Parameter(Mandatory)][string]$Name,
    [string]$TargetOu,
    [string]$CatalogFolder = (Join-Path (Get-Location).Path 'Catalogs'),
    [switch]$ExcludeConditional,
    [string[]]$Computer,
    [switch]$ReadSystemState,
    [switch]$Force
)

# From a clone of the repository: Import-Module .\GPODocumentation.psd1 first.
if (-not (Get-Module GPODocumentation)) { Import-Module GPODocumentation -ErrorAction Stop }

$parameters = @{ RunPath = $RunPath; Name = $Name; OutputPath = $CatalogFolder; Force = $Force; ExcludeConditional = $ExcludeConditional }
if ($TargetOu) { $parameters.TargetOu = $TargetOu }
$catalog = New-GPOBenchmarkCatalog @parameters
$catalog | Format-List Name, Source, Rules, Conditional, Path | Out-String | Write-Host

# What did the customer change compared with the GPOs below it (for example the Microsoft baseline)?
$rule = @((Get-Content -LiteralPath $catalog.Path -Raw -Encoding UTF8 | ConvertFrom-Json).Rules)
$override = @($rule | Where-Object { $_.Reference -match 'overrides:' })
Write-Host ('{0} of {1} checks override a setting of another GPO:' -f $override.Count, $rule.Count)
foreach ($item in $override) { Write-Host ('  {0}  <-  {1}' -f $item.Title, $item.Reference) }

if ($Computer) {
    # Live: every system is tested against the customer baseline; -CatalogPath replaces the built-in catalog, so name the profile.
    $live = @{ Computer = $Computer; CatalogPath = $catalog.Path; Profile = $Name }
    if ($ReadSystemState) { $live.ReadSystemState = $true }
    Invoke-GPOSecurityBenchmark @live
}

# Later: rate a newer run offline against the same customer baseline to see drift of the policy itself:
#   Invoke-GPOSecurityBenchmark -RunPath <newer run> -CatalogPath <catalog> -Profile <Name>
