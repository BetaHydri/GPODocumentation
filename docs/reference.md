# Reference: commands, notes and tests

English | [Deutsch](reference.de.md)

[Documentation index](README.md) > Reference

All exported commands with the document that explains them, the general notes, and how to run the tests.

## Command reference

The module exports 21 commands, the ones an administrator uses on their own. All have comment-based help with
description, examples and parameter descriptions (`Get-Help <command> -Full`; a test enforces this). Setting
conflicts are part of every run (`Conflicts.csv`, see [Findings](findings.md)) and are not a separate command.

All commands run on the host where you start them (your admin host) and query domain controllers or servers
remotely; nothing is installed or executed on the servers. `Compare-GPOReportFile`, `Compare-GPODocumentation`,
`Get-GPORegistryPolicy`, `Test-GPODocumentationIntegrity`, `Show-*` and `Remove-GPOOldRun` work on local files only and
need no domain. Details per comparison command: [Comparing](compare.md).

| Command | Purpose | Document |
| --- | --- | --- |
| `New-GPODocumentation` | Documents a domain: index, GPO pages, CSV files, backup, change log | [Output](output.md) |
| `Invoke-GPODocumentationBatch` | Documents several domains / forests from one admin host (JSON configuration, secret references) and reports each to a ticket system | [Batch operation](batch.md) |
| `Compare-GPODocumentation` | Compares two documentation runs (what changed?) | [Comparing](compare.md) |
| `Compare-GPO` | Compares two GPOs of a domain | [Comparing](compare.md) |
| `Compare-GPOReportFile` | Compares two GPOs offline from report XML files or backup folders | [Comparing](compare.md) |
| `Compare-GroupPolicySettings` | Compares the settings of the GPOs that apply to two member servers of one domain; runs on your admin host and queries the servers remotely (RSoP), reads the settings from the domain controller | [Comparing](compare.md) |
| `Get-EmptyGPO` | Finds GPOs without settings (linked ones without effect) | [Comparing](compare.md) |
| `Get-GPOCpassword` | SYSVOL scan for GPP `cpassword` (MS14-025) | [Findings](findings.md) |
| `Get-GPORegistryPolicy` | Reads a `registry.pol` file (key, value name, type, data) | [Settings](settings.md) |
| `Get-GPOEffectivePolicy` | Shows which GPOs apply to computers or users, with security filtering (groups, deny entries), disabled sections and WMI filters; from AD, no access to the client | [Effective policy](effective-policy.md) |
| `Invoke-GPOSecurityBenchmark` | Rates the hardening of domain controllers and member servers against Microsoft baseline, CIS, STIG or an imported baseline; score and grade, HTML report, CSV files for Excel; with `-ReadSystemState` also the real state of each system (`secedit`, `auditpol`) | [Security benchmark](benchmark.md) |
| `New-GPOBenchmarkCatalog` | Converts a Microsoft baseline (GPO backups), a DISA STIG (XCCDF or ZIP) or the effective policy of an OU in a documentation run (customer baseline) into a catalog file for `-CatalogPath`; lists the STIG rules that cannot be tested with Group Policy | [Keeping the benchmarks current](benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | Verify or write the SHA-256 manifest of a run | [Automation](automation.md) |
| `Remove-GPOOldRun` | Deletes old runs, keeps the newest n | [Automation](automation.md) |
| `Send-GPODocumentationNotification` | Sends changes and new critical findings to Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk or any JSON webhook | [Notifications](notifications.md) |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Console summaries of existing results | [Console and validation](console-and-validation.md) |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Target domain detection and alternate network credentials | [Cross-forest](cross-forest.md) |

### Internal functions (not exported)

Everything else is an internal building block and is not exported, so `Get-Command -Module GPODocumentation` shows
only the commands above. They are for developers; the tests reach them through `Tests/GPODocumentation.TestHelper.ps1`
and `InModuleScope`. If you really need one, call it with `& (Get-Module GPODocumentation) { <function> ... }`.

| Group | Functions | Purpose |
| --- | --- | --- |
| Data collection | `Get-GPOInventory`, `Get-GPOContainerInventory`, `Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOWmiFilterInventory`, `ConvertFrom-GPOWmiFilterRule` | Read GPOs, links, link targets (domain, OUs, sites) and WMI filters; compute the effective order |
| Effective policy | `Get-GPOComputerContext`, `Get-GPOUserContext`, `Test-GPOSecurityFilter`, `Test-GPOWmiFilter`, `Get-GPOAppliedPolicy`, `Invoke-GPOEffectivePolicyCore` | Token groups of a computer or user, security filtering, WMI filter evaluation, GPOs that apply to one computer or user |
| Security benchmark | `Get-GPOBenchmarkCatalog`, `ConvertFrom-GPOBaseline`, `ConvertFrom-GPOStig`, `ConvertTo-GPOBenchmarkCatalogDocument`, `Import-GPOBenchmarkDeviation`, `ConvertTo-GPOBenchmarkSetting`, `Get-GPOBenchmarkEffectiveSetting`, `Test-GPOBenchmarkExpectation`, `Get-GPOOuPolicy`, `Invoke-GPOBenchmarkTarget`, `Invoke-GPOBenchmarkAssessment`, `Invoke-GPOBenchmarkCore`, `Invoke-GPOBenchmarkForRun`, `Get-GPOBenchmarkScore`, `New-GPOBenchmarkPage`, `Write-GPOBenchmarkFile`, `Get-GPOSidDisplayName` | Catalog and baseline import, normalized settings, evaluation, scores, report and CSV files, SID names |
| System state | `Get-GPOSystemState`, `Get-GPOSystemStateRequest`, `ConvertFrom-GPOSecedit`, `ConvertFrom-GPOAuditpol`, `ConvertTo-GPOSystemState`, `Add-GPOBenchmarkSystemResult` | `-ReadSystemState`: read `secedit`, `auditpol /backup`, registry and services of a system, parse them language independent, compare with the GPO result |
| Reports and backup | `Export-GPOReportSet`, `ConvertFrom-GPOReportXml`, `Backup-GPOSet` | Native HTML/XML reports, report parsing, GPO backup |
| Settings | `Get-GPOSettingRow`, `Compare-GPOSettingRow`, `Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-GroupPolicySettings`, `Get-AppliedGroupPolicies` | Flatten and compare settings, read registry values (also in parallel), remote RSoP: which GPOs apply to a server |
| Analysis | `Get-GPOFinding`, `Get-GPOSettingConflict` | Security findings and setting conflicts |
| Snapshot and change log | `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`, `Get-GPOChangeActor`, `Add-GPOChangeOrigin` | Change detection between runs and the origin of a change |
| Manual fields | `Import-GPOMetadata`, `Update-GPOMetadataFile` | Read and maintain `GPOMetadata.csv` |
| Run comparison | `Import-GPORun`, `Compare-GPORunData`, `New-GPORunComparePage` | Load and compare two runs |
| Notifications | `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState` | Build notices and payloads, dedup memory |
| Batch | `Read-GPOBatchConfig`, `Resolve-GPOBatchReference` | Validate the JSON configuration, resolve secret references |
| HTML output | `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `Get-GPOText`, `Get-GPOBenchmarkText` | Render the pages; the texts of both languages (`-Language` `de` or `en`) are in two tables |
| Helpers | `ConvertTo-SafeFileName`, `Write-Utf8File`, `Assert-*` | File names, UTF-8 output, input validation |

The release history is in [CHANGELOG.md](../CHANGELOG.md). Samples: the batch mode configuration
[Examples/batch-config.sample.json](../Examples/batch-config.sample.json), the deviation register
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv) and the conversion of a STIG and a Microsoft baseline into catalogs with the rating of a run
[Examples/New-BenchmarkCatalogs.sample.ps1](../Examples/New-BenchmarkCatalogs.sample.ps1) and the customer baseline from the effective policy
[Examples/New-CustomerBaselineCatalog.sample.ps1](../Examples/New-CustomerBaselineCatalog.sample.ps1).

## Notes

- Fields that AD cannot know (owner, purpose, test, approval) come from `GPOMetadata.csv`. Rows are created
  automatically for new GPOs and are never overwritten (see [Manual fields](metadata.md)).
- The change log records *what* changed since the last run. `RecordedBy` is the account that generated the
  documentation; *when*, *where* and (optionally) *by whom* a change was made are in `ChangedAt`, `ChangedOnDc` and
  `ChangedBy` (see "Who changed a GPO?" in [Change origin](change-origin.md)).
- GPOs can only be linked to the **domain, OUs and sites**, not to other AD containers such as `CN=Users`. The tool
  therefore calls these three *link targets* (not "containers"); only they are read.
- "Created by" is the GPO owner.
- Parameter sets are used where a command has mutually exclusive modes: `Compare-GPODocumentation` (`Runs` / `Latest`) and
  `Invoke-GPOSecurityBenchmark` (`Run` / `Live`). `New-GPODocumentation` deliberately has none: `-Forest` and `-Benchmark` are independent options that
  can be combined, which sets can only express with mandatory switches, and a mandatory switch makes PowerShell *prompt* in an unattended run. The
  dependencies (`-ExcludeDomain` needs `-Forest`, the benchmark parameters need `-Benchmark`) are therefore checked at run time with a clear message.
- The HTML pages and the finding texts exist in German and English (`-Language`, see [Output](output.md#language-of-the-generated-pages)). The data the
  change detection reads is language neutral, see [Comparing](compare.md#changes-between-runs-and-the-language).
- Effective precedence considers Enforced and Block Inheritance. Security filtering, WMI filters and site
  links are not part of that calculation.
- Setting values are flattened generically (`path=value`), so every extension type is covered. Use the native
  report for the formatted view.

## Tests

```powershell
.\tools\Invoke-Tests.ps1            # installs Pester 5.7.1 and PSScriptAnalyzer if needed, runs all tests of the Tests folder, exit code 1 on failure
Invoke-Pester -Path .\Tests\GPODocumentation.Tests.ps1, .\Tests\GPODocumentation.Contract.Tests.ps1, .\Tests\GPODocumentation.Batch.Tests.ps1
```

Every push and pull request runs the tests on PowerShell 7 and on Windows PowerShell 5.1 (GitHub Actions,
[ci.yml](../.github/workflows/ci.yml)) and checks the documentation links (`tools/Test-DocLinks.ps1`: relative links and
the German/English twin of every document). All test scripts are in the [Tests](../Tests) folder.

- `Tests/GPODocumentation.Tests.ps1`: unit tests of the logic (parsing, comparison, rendering, validation).
- `Tests/GPODocumentation.Batch.Tests.ps1`: batch operation (JSON configuration, secret references, targets, notifications).
- `Tests/GPODocumentation.EffectivePolicy.Tests.ps1`: effective policy (security filtering, WMI filters, token groups).
- `Tests/GPODocumentation.Benchmark.Tests.ps1`: security benchmark (catalog, evaluation, score, report, BSI view, recursion).
- `Tests/GPODocumentation.Catalog.Tests.ps1`: `New-GPOBenchmarkCatalog` (baseline and DISA STIG conversion, skipped list, ZIP, overwrite protection, name checks).
- `Tests/GPODocumentation.SystemState.Tests.ps1`: `-ReadSystemState` (parsers for `secedit` and `auditpol` with German and English samples, consistency, score, CSV and report).
- `Tests/GPODocumentation.Language.Tests.ps1`: German and English texts (same keys, every key used), pages in English, comparison of runs independent of the language.
- `Tests/GPODocumentation.ParameterSets.Tests.ps1`: parameter sets of `Invoke-GPOSecurityBenchmark` and `Compare-GPODocumentation`, no prompting commands.
- `Tests/GPODocumentation.Contract.Tests.ps1`: protects against calling `GroupPolicy`/`ActiveDirectory` cmdlets with
  parameters that do not exist. A static check parses the module and verifies every named and splatted parameter
  against the real cmdlet (or the documented parameter list when RSAT is not installed). End-to-end tests run the
  whole documentation, both comparisons and `Get-EmptyGPO` against mocks that keep the real parameter sets and
  fail on any warning. No RSAT and no domain are needed.

## Release workflow (PowerShell Gallery)

`.github/workflows/publish.yml` publishes the module to the PowerShell Gallery from GitHub Actions. It runs when a version
tag (`v1.2.3`) is pushed, repeats the tests on PowerShell 7 and 5.1 plus the documentation check as a gate (it reuses
`ci.yml`), stages the module (`tools/Publish-GPODocumentation.ps1`: only module, manifest, licence, READMEs, changelog,
docs and examples) and publishes it after the approval of the `PSGallery` environment. The tag must equal
`ModuleVersion` in the manifest, and a version that already exists in the gallery is skipped, so a re-run is harmless.
A manual run (Actions > Publish > Run workflow) tests and stages only, it never publishes.

One-time setup in the GitHub repository (Settings > Environments): create the environment `PSGallery`, add yourself
as required reviewer and add the environment secret `PSGALLERY_API_KEY` (PowerShell Gallery API key, scope "push new
packages and new package versions", glob pattern `GPODocumentation`). Release steps: raise `ModuleVersion` and the
changelog, run the tests, commit, push, then tag (`git tag v1.2.3; git push origin v1.2.3`). Local dry run without
upload: `.\tools\Publish-GPODocumentation.ps1 -Tag v1.2.3`.

## See also

- [Documentation index](README.md)
- [Release history](../CHANGELOG.md)
- [License](../LICENSE)
