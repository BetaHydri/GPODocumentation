@{
    RootModule            = 'GPODocumentation.psm1'
    ModuleVersion         = '1.3.0'
    GUID                  = '6f0d3c1e-4b52-4a7e-9d0b-2c5a8e7f1a43'
    Author                = 'Jan Tiedemann'
    Copyright             = '(c) 2026 Jan Tiedemann. Licensed under the MIT License.'
    Description           = 'Create revision-proof Active Directory GPO documentation (inventory, links and precedence per OU, settings, change log, backup) and compare GPOs or the applied GPOs of servers. Supports documenting other forests/domains with a dedicated credential.'
    PowerShellVersion     = '5.1'
    FunctionsToExport     = @(
        'New-GPODocumentation'
        'Show-GPODocumentationSummary'
        'Show-GPORunComparison'
        'Show-GPOSettingComparison'
        'Get-EmptyGPO'
        'Compare-GPODocumentation'
        'Import-GPORun'
        'Compare-GPORunData'
        'New-GPORunComparePage'
        'Compare-GPO'
        'Compare-GroupPolicySettings'
        'Resolve-GPOTarget'
        'Invoke-AsCredential'
        'Get-AppliedGroupPolicies'
        'Get-GroupPolicySettings'
        'Get-GPOSettingRow'
        'Compare-GPOSettingRow'
        'New-GPOComparePage'
        'Get-GPOInventory'
        'Get-GPOContainerInventory'
        'Get-GPOSiteContainerInventory'
        'ConvertFrom-GPLink'
        'ConvertFrom-GPOReportXml'
        'Export-GPOReportSet'
        'Backup-GPOSet'
        'ConvertTo-GPOLinkRow'
        'Get-GPOEffectiveOrder'
        'Get-GPOFinding'
        'New-GPOSnapshot'
        'Compare-GPOSnapshot'
        'Save-GPOSnapshot'
        'Get-LatestGPOSnapshot'
        'Import-GPOMetadata'
        'Update-GPOMetadataFile'
        'Add-GPOChangeLog'
        'Get-GPOChangeLog'
        'New-GPODocumentPage'
        'New-GPOIndexPage'
        'ConvertTo-SafeFileName'
        'Write-Utf8File'
    )
    CmdletsToExport       = @()
    VariablesToExport     = @()
    AliasesToExport       = @()
    PrivateData           = @{
        PSData = @{
            Tags         = @('GroupPolicy', 'GPO', 'ActiveDirectory', 'Documentation', 'Compare', 'Audit', 'Report', 'Windows')
            LicenseUri   = 'https://github.com/BetaHydri/GPODocumentation/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/BetaHydri/GPODocumentation'
        }
    }
}
