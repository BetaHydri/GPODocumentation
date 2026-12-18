<#
.SYNOPSIS
    Sample: convert a DISA STIG and a Microsoft security baseline into catalog files and rate a documentation run against them.
.DESCRIPTION
    Shows the whole path from the downloaded sources to a benchmark result:

    1. DISA STIG (free, public): download the ZIP of your Windows Server version from https://www.cyber.mil/stigs/downloads
       (the ZIP can be used as it is) and pass it with -StigZip.
    2. Microsoft security baseline: download the baseline of your Windows Server version from the Microsoft Security Compliance Toolkit,
       extract the ZIP and pass the extracted folder (it contains the GPO backups) with -BaselineFolder.
    3. Both are converted with New-GPOBenchmarkCatalog into <CatalogFolder>\<Name>.catalog.json. The rules of the STIG that Group Policy
       cannot test are listed in <Name>.catalog.skipped.csv (they stay manual checks).
    4. With -RunPath (a run folder of New-GPODocumentation) the run is rated offline against the new catalogs; the domain is not touched.

    Run the conversion again when the publisher releases a new version (a STIG every quarter) and keep the old catalog file for comparison.
    The example does not download anything itself: the download addresses change with every release.
.PARAMETER CatalogFolder
    Folder for the catalog files (default: .\Catalogs).
.PARAMETER StigZip
    STIG ZIP of DISA (or its XCCDF file), for example U_MS_Windows_Server_2025_V1R4_STIG.zip.
.PARAMETER StigName
    Profile name of the STIG catalog. Put the version in it so that old and new can be rated side by side (default: STIG-WS2025).
.PARAMETER BaselineFolder
    Extracted Microsoft baseline (the folder that contains the GPO backups).
.PARAMETER BaselineName
    Profile name of the baseline catalog (default: MS-WS2025).
.PARAMETER RunPath
    Optional run folder of New-GPODocumentation, for example D:\Docs\corp.local\20261209-080000. It is rated against the new catalogs.
.PARAMETER Force
    Replace catalog files that already exist (for example after a new release with the same profile name).
.EXAMPLE
    .\New-BenchmarkCatalogs.sample.ps1 -StigZip D:\Downloads\U_MS_Windows_Server_2025_V1R4_STIG.zip -BaselineFolder D:\Baselines\WS2025 -CatalogFolder D:\Catalogs

    Creates D:\Catalogs\STIG-WS2025.catalog.json and D:\Catalogs\MS-WS2025.catalog.json.
.EXAMPLE
    .\New-BenchmarkCatalogs.sample.ps1 -StigZip .\stig.zip -BaselineFolder .\WS2025 -RunPath D:\Docs\corp.local\20261209-080000

    Converts both and rates the run against them; the result object (scores per system and profile) is returned.
#>
[CmdletBinding()]
param(
    [string]$CatalogFolder = (Join-Path (Get-Location).Path 'Catalogs'),
    [string]$StigZip,
    [string]$StigName = 'STIG-WS2025',
    [string]$BaselineFolder,
    [string]$BaselineName = 'MS-WS2025',
    [string]$RunPath,
    [switch]$Force
)

if (-not $StigZip -and -not $BaselineFolder) { throw 'Specify -StigZip and/or -BaselineFolder.' }
# From a clone of the repository: Import-Module .\GPODocumentation.psd1 first.
if (-not (Get-Module GPODocumentation)) { Import-Module GPODocumentation -ErrorAction Stop }

$catalog = @()
if ($StigZip) {
    $catalog += New-GPOBenchmarkCatalog -StigPath $StigZip -Name $StigName -OutputPath $CatalogFolder -Force:$Force
}
if ($BaselineFolder) {
    $catalog += New-GPOBenchmarkCatalog -BaselinePath $BaselineFolder -Name $BaselineName -OutputPath $CatalogFolder -Force:$Force
}
$catalog | Format-Table Name, Rules, Skipped, Path -AutoSize | Out-String | Write-Host

if ($RunPath) {
    # -CatalogPath replaces the built-in catalog, so the profiles of the new catalogs are named with -Profile.
    Invoke-GPOSecurityBenchmark -RunPath $RunPath -CatalogPath @($catalog.Path) -Profile @($catalog.Name) -OutputPath (Join-Path $RunPath 'BenchmarkCatalogs')
}

# The same catalogs in other places:
#   Live, one server:     Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath <file> -Profile <Name>
#   Every documentation:  New-GPODocumentation -OutputPath D:\Docs -Benchmark -CatalogPath <file> -BenchmarkProfile <Name>
#   Batch file:           "benchmark": true, "catalogPath": [ "<file>" ], "benchmarkProfile": [ "<Name>" ]
#   Next to the built-in: -CatalogPath (Join-Path (Get-Module GPODocumentation).ModuleBase 'Benchmarks'), <file>
