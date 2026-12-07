# Reference: commands, notes and tests

English | [Deutsch](reference.de.md)

[Documentation index](README.md) > Reference

All exported commands with the document that explains them, the general notes, and how to run the tests.

## Command reference

Main commands (all have comment-based help: `Get-Help <command> -Full`):

| Command | Purpose | Document |
| --- | --- | --- |
| `New-GPODocumentation` | Documents a domain: index, GPO pages, CSV files, backup, change log | [Output](output.md) |
| `Invoke-GPODocumentationBatch` | Documents several domains / forests from one admin host (JSON configuration, secret references) and reports each to a ticket system | [Batch operation](batch.md) |
| `Compare-GPODocumentation` | Compares two documentation runs (what changed?) | [Comparing](compare.md) |
| `Compare-GPO` | Compares two GPOs of a domain | [Comparing](compare.md) |
| `Compare-GPOReportFile` | Compares two GPOs offline from report XML files or backup folders | [Comparing](compare.md) |
| `Compare-GroupPolicySettings` | Compares the applied GPOs of two member servers | [Comparing](compare.md) |
| `Get-EmptyGPO` | Finds GPOs without settings (linked ones without effect) | [Comparing](compare.md) |
| `Get-GPOSettingConflict` | Settings configured differently in GPOs of the same container | [Findings](findings.md) |
| `Get-GPOCpassword` | SYSVOL scan for GPP `cpassword` (MS14-025) | [Findings](findings.md) |
| `Get-GPORegistryPolicy` | Reads a `registry.pol` file (key, value name, type, data) | [Settings](settings.md) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | Verify or write the SHA-256 manifest of a run | [Automation](automation.md) |
| `Remove-GPOOldRun` | Deletes old runs, keeps the newest n | [Automation](automation.md) |
| `Send-GPODocumentationNotification` | Sends changes and new critical findings to Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk or any JSON webhook | [Notifications](notifications.md) |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Console summaries of existing results | [Console and validation](console-and-validation.md) |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Target domain detection and alternate network credentials | [Cross-forest](cross-forest.md) |

Building blocks (exported for reuse and for the tests): `Get-GPOInventory`, `Get-GPOContainerInventory`,
`Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertFrom-GPOReportXml`, `Export-GPOReportSet`, `Backup-GPOSet`,
`ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOFinding`, `Get-GPOSettingRow`, `Compare-GPOSettingRow`,
`Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-AppliedGroupPolicies`,
`Get-GroupPolicySettings`, `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`,
`Import-GPOMetadata`, `Update-GPOMetadataFile`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`,
`Get-GPOChangeActor`, `Add-GPOChangeOrigin`, `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState`,
`Read-GPOBatchConfig`, `Resolve-GPOBatchReference`, `Import-GPORun`,
`Compare-GPORunData`, `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `New-GPORunComparePage`,
`ConvertTo-SafeFileName`, `Write-Utf8File`.

The release history is in [CHANGELOG.md](../CHANGELOG.md). A sample configuration for the batch mode is in
[Examples/batch-config.sample.json](../Examples/batch-config.sample.json).

## Notes

- Fields that AD cannot know (owner, purpose, test, approval) come from `GPOMetadata.csv`. Rows are created
  automatically for new GPOs and are never overwritten (see [Manual fields](metadata.md)).
- The change log records *what* changed since the last run. `RecordedBy` is the account that generated the
  documentation; *when*, *where* and (optionally) *by whom* a change was made are in `ChangedAt`, `ChangedOnDc` and
  `ChangedBy` (see "Who changed a GPO?" in [Change origin](change-origin.md)).
- "Created by" is the GPO owner.
- Effective precedence considers Enforced and Block Inheritance. Security filtering, WMI filters and site
  links are not part of that calculation.
- Setting values are flattened generically (`path=value`), so every extension type is covered. Use the native
  report for the formatted view.

## Tests

```powershell
.\tools\Invoke-Tests.ps1            # installs Pester 5.7.1 and PSScriptAnalyzer if needed, runs all tests, exit code 1 on failure
Invoke-Pester -Path .\GPODocumentation.Tests.ps1, .\GPODocumentation.Contract.Tests.ps1, .\GPODocumentation.Batch.Tests.ps1
```

Every push and pull request runs the tests on PowerShell 7 and on Windows PowerShell 5.1 (GitHub Actions,
[ci.yml](../.github/workflows/ci.yml)) and checks the documentation links (`tools/Test-DocLinks.ps1`: relative links and
the German/English twin of every document).

- `GPODocumentation.Tests.ps1`: unit tests of the logic (parsing, comparison, rendering, validation).
- `GPODocumentation.Batch.Tests.ps1`: batch operation (JSON configuration, secret references, targets, notifications).
- `GPODocumentation.Contract.Tests.ps1`: protects against calling `GroupPolicy`/`ActiveDirectory` cmdlets with
  parameters that do not exist. A static check parses the module and verifies every named and splatted parameter
  against the real cmdlet (or the documented parameter list when RSAT is not installed). End-to-end tests run the
  whole documentation, both comparisons and `Get-EmptyGPO` against mocks that keep the real parameter sets and
  fail on any warning. No RSAT and no domain are needed.

## See also

- [Documentation index](README.md)
- [Release history](../CHANGELOG.md)
- [License](../LICENSE)
