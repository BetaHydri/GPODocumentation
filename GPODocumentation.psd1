@{
    RootModule            = 'GPODocumentation.psm1'
    ModuleVersion         = '1.18.1'
    GUID                  = '6f0d3c1e-4b52-4a7e-9d0b-2c5a8e7f1a43'
    Author                = 'Jan Tiedemann'
    Copyright             = '(c) 2026 Jan Tiedemann. Licensed under the MIT License.'
    Description           = 'Create revision-proof Active Directory GPO documentation (inventory, links and precedence per OU, settings, change log, backup), evaluate security filtering and WMI filters, compare GPOs or the applied GPOs of servers, document a whole forest and rate domain controller and member server hardening against security benchmarks (Microsoft baseline, CIS, DISA STIG, BSI IT-Grundschutz) with score, HTML report and CSV. Supports other forests/domains with a dedicated credential.'
    PowerShellVersion     = '5.1'
    FunctionsToExport     = @(
        'New-GPODocumentation'
        'Invoke-GPODocumentationBatch'
        'Send-GPODocumentationNotification'
        'Compare-GPODocumentation'
        'Compare-GPO'
        'Compare-GPOReportFile'
        'Compare-GroupPolicySettings'
        'Get-EmptyGPO'
        'Get-GPOCpassword'
        'Get-GPORegistryPolicy'
        'Get-GPOEffectivePolicy'
        'Invoke-GPOSecurityBenchmark'
        'New-GPOBenchmarkCatalog'
        'Test-GPODocumentationIntegrity'
        'Write-GPORunManifest'
        'Remove-GPOOldRun'
        'Show-GPODocumentationSummary'
        'Show-GPORunComparison'
        'Show-GPOSettingComparison'
        'Resolve-GPOTarget'
        'Invoke-AsCredential'
    )
    CmdletsToExport       = @()
    VariablesToExport     = @()
    AliasesToExport       = @()
    PrivateData           = @{
        PSData = @{
            Tags         = @('GroupPolicy', 'GPO', 'ActiveDirectory', 'Documentation', 'Compare', 'Audit', 'Report', 'Security', 'Benchmark', 'Hardening', 'CIS', 'STIG', 'BSI', 'Compliance', 'Windows', 'PSEdition_Desktop', 'PSEdition_Core')
            LicenseUri   = 'https://github.com/BetaHydri/GPODocumentation/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/BetaHydri/GPODocumentation'
            ReleaseNotes = 'https://github.com/BetaHydri/GPODocumentation/blob/main/CHANGELOG.md'
        }
    }
}
