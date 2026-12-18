# Getting started

English | [Deutsch](getting-started.de.md)

[Documentation index](README.md) > Getting started

Requirements, the first commands, and a table that tells you which command and which document fit your task.

## Requirements

- PowerShell 5.1 or 7
- RSAT: Group Policy Management (`GroupPolicy` module) and Active Directory PowerShell (`ActiveDirectory` module)
- Read access to all GPOs (Backup needs read permission on the GPOs as well)
- `Compare-GPODocumentation` works offline on the CSV files of two runs and needs neither RSAT nor AD access

## Quick start

```powershell
# Install from the PowerShell Gallery (update later with Update-Module GPODocumentation)
Install-Module GPODocumentation -Scope CurrentUser
Import-Module GPODocumentation
# From a clone of this repository instead: Import-Module .\GPODocumentation.psd1

# Full documentation (index, one page per GPO, native reports, backup, CSV, change log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# What changed since the previous assessment? (compares the two most recent runs)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Compare two GPOs (HTML + CSV report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Compare the GPO settings that apply to two servers (queried remotely, runs once on this host)
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

What the first command writes is described in [Output](output.md), the comparisons in [Comparing](compare.md).

## The best way to use the tool

1. **Document regularly.** Run `New-GPODocumentation` (or `Invoke-GPODocumentationBatch` for several domains and forests) as a scheduled task, always with the same `-OutputPath`
   and the same `-Language`. Every run is a snapshot of its own; the change log grows with each run. `-KeepRuns` limits the disk space, `-FailOnFinding` fails the task on chosen findings.
2. **See what changed.** After each run `Compare-GPODocumentation` shows what changed between the two newest runs; the batch mode can send changes and new critical findings to Teams or a ticket system
   ([Notifications](notifications.md)). The comparison works offline on the CSV files and needs no domain.
3. **Fill in the manual fields** once (`GPOMetadata.csv`: owner, purpose, test, approval; [Manual fields](metadata.md)).
4. **Rate the hardening.** Add `-Benchmark` to the run (default: the domain controllers; `-BenchmarkTargetOu 'OU=Server,...' -BenchmarkRecurse` for member servers), or rate an existing run
   later with `Invoke-GPOSecurityBenchmark -RunPath`, as often as you like and with other profiles, without touching the domain ([RunPath or live](benchmark.md#-runpath-or-live-which-one)).
5. **Use the baseline of your Windows Server version** and keep it current: download the Microsoft baseline or the DISA STIG of that version, convert it once with `New-GPOBenchmarkCatalog`
   and use the file with `-CatalogPath` ([Keeping the benchmarks current](benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs)).
6. **Document exceptions and prove the state.** Justified deviations go into the deviation register (`-DeviationFile`), the SHA-256 manifest of a run proves that it was not changed
   (`Test-GPODocumentationIntegrity`, [Automation](automation.md)).

### Options of `New-GPODocumentation` at a glance

| You want | Options | Document |
| --- | --- | --- |
| Another domain, or the whole forest | `-Domain`, `-Server`, `-Credential`; `-Forest`, `-ExcludeDomain` | [Cross-forest](cross-forest.md) |
| A faster run in a big forest | `-SkipBackup`, `-SkipSysvolScan`, `-SkipHtmlReports`, `-SkipRegistryPol`, `-SkipChangeOrigin`, `-SkipSites`, `-ThrottleLimit` | [Performance](performance.md) |
| More detail about changes and hygiene | `-ResolveChangedBy`, `-RequireComment`, `-StaleAfterDays` | [Change origin](change-origin.md), [Findings](findings.md) |
| English pages and texts | `-Language en` (default `de`; keep it the same between runs) | [Output](output.md#language-of-the-generated-pages) |
| Customer name in the reports | `-CustomerName` | [Output](output.md) |
| Unattended runs | `-Quiet`, `-KeepRuns`, `-FailOnFinding` | [Automation](automation.md), [Console and validation](console-and-validation.md) |
| Hardening score | `-Benchmark` with `-BenchmarkProfile`, `-BenchmarkComputer` / `-BenchmarkTargetOu` / `-BenchmarkRecurse`, `-BaselinePath` / `-BaselineName` or `-CatalogPath`, `-DeviationFile`, `-EvaluateWmiFilter` | [Security benchmark](benchmark.md) |

The same options exist as keys of the batch configuration ([Batch operation](batch.md)).

## What do I want to do?

```mermaid
flowchart TD
    START["What do I want to do?"]
    START --> DOC["Document Group Policy"]
    START --> CMP["Compare"]
    START --> OPS["Run it regularly and report"]
    START --> CHK["Check and clean up"]
    START --> SEC["Rate the hardening and see what applies"]

    DOC --> DOC1["One domain or the member server I am on"]
    DOC --> DOC2["Another forest from my admin forest account"]
    DOC --> DOC3["Several domains and forests from one admin host"]
    DOC1 --> CMD1["New-GPODocumentation<br/>see output.md"]
    DOC2 --> CMD2["New-GPODocumentation -Domain -Credential<br/>see cross-forest.md"]
    DOC3 --> CMD3["Invoke-GPODocumentationBatch<br/>see batch.md"]

    CMP --> CMP1["What changed since the last run"]
    CMP --> CMP2["Two GPOs of a domain"]
    CMP --> CMP3["A GPO against a baseline or backup, offline"]
    CMP --> CMP4["GPOs that apply to two servers<br/>queried remotely"]
    CMP1 --> CMD4["Compare-GPODocumentation<br/>see compare.md"]
    CMP2 --> CMD5["Compare-GPO<br/>see compare.md"]
    CMP3 --> CMD6["Compare-GPOReportFile<br/>see compare.md"]
    CMP4 --> CMD7["Compare-GroupPolicySettings<br/>see compare.md"]

    OPS --> OPS1["Send changes to Teams or a ticket system"]
    OPS --> OPS2["Find out who changed a GPO"]
    OPS --> OPS3["Make big forests faster"]
    OPS1 --> CMD8["Send-GPODocumentationNotification<br/>see notifications.md"]
    OPS2 --> CMD9["New-GPODocumentation -ResolveChangedBy<br/>see change-origin.md"]
    OPS3 --> CMD10["Skip switches<br/>see performance.md"]

    CHK --> CHK1["GPOs without settings"]
    CHK --> CHK2["Verify or clean up old runs"]
    CHK1 --> CMD11["Get-EmptyGPO<br/>see compare.md"]
    CHK2 --> CMD12["Test-GPODocumentationIntegrity, Remove-GPOOldRun<br/>see automation.md"]

    SEC --> SEC1["Score the hardening of DCs and member servers"]
    SEC --> SEC2["Keep the Microsoft baseline or STIG of my Windows version current"]
    SEC --> SEC3["Which GPOs apply to a computer or user"]
    SEC1 --> CMD13["Invoke-GPOSecurityBenchmark<br/>see benchmark.md"]
    SEC2 --> CMD14["New-GPOBenchmarkCatalog<br/>see benchmark.md"]
    SEC3 --> CMD15["Get-GPOEffectivePolicy<br/>see effective-policy.md"]
```

| I want to ... | Command | Document |
| --- | --- | --- |
| document one domain, or the domain of the member server I am logged on to | `New-GPODocumentation` | [Output](output.md) |
| document another domain or forest from an admin forest account | `New-GPODocumentation -Domain ... -Credential ...` | [Cross-forest](cross-forest.md) |
| document several domains and forests from one central admin host | `Invoke-GPODocumentationBatch` | [Batch operation](batch.md) |
| see what changed since the previous assessment | `Compare-GPODocumentation` | [Comparing](compare.md) |
| compare two GPOs of a domain | `Compare-GPO` | [Comparing](compare.md) |
| compare a GPO with a baseline or a backup without a domain | `Compare-GPOReportFile` | [Comparing](compare.md) |
| compare the GPOs that apply to two servers (remote query, same domain) | `Compare-GroupPolicySettings` | [Comparing](compare.md) |
| find GPOs that contain no setting | `Get-EmptyGPO` | [Comparing](compare.md) |
| rate the hardening of domain controllers and member servers (score, report, CSV) | `Invoke-GPOSecurityBenchmark`, `New-GPODocumentation -Benchmark` | [Security benchmark](benchmark.md) |
| rate an existing run again, offline, with another profile or baseline | `Invoke-GPOSecurityBenchmark -RunPath ...` | [RunPath or live](benchmark.md#-runpath-or-live-which-one) |
| use the baseline of my Windows Server version, or a DISA STIG, and update it | `New-GPOBenchmarkCatalog`, `-CatalogPath` | [Keeping the benchmarks current](benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs) |
| turn what the customer's GPOs really apply (Microsoft baseline plus own overrides) into the customer's own baseline and test systems live against it | `New-GPOBenchmarkCatalog -RunPath`, `Invoke-GPOSecurityBenchmark -Computer ... -CatalogPath` | [Customer baseline](benchmark.md#customer-baseline-from-the-effective-policy-of-your-gpos) |
| see which GPOs apply to a computer or user | `Get-GPOEffectivePolicy` | [Effective policy](effective-policy.md) |
| send changes and new critical findings to Teams, Slack or a ticket system | `Send-GPODocumentationNotification` | [Notifications](notifications.md) |
| know who changed a GPO, when and on which DC | `New-GPODocumentation -ResolveChangedBy` | [Change origin](change-origin.md) |
| make a run in a big forest faster | `New-GPODocumentation -SkipBackup -SkipSysvolScan -SkipHtmlReports` | [Performance](performance.md) |
| record owner, purpose, test and approval of a GPO | `GPOMetadata.csv` | [Manual fields](metadata.md) |
| understand the security and hygiene findings and setting conflicts | `Findings.csv`, `Conflicts.csv` | [Findings](findings.md) |
| look up registry key and value name of a setting | `RegistryValues.csv` | [Settings](settings.md) |
| verify a run, clean up old runs, fail a scheduled task on findings | `Test-GPODocumentationIntegrity`, `-KeepRuns`, `-FailOnFinding` | [Automation](automation.md) |
| understand console output and input checks | `-Quiet`, `Show-GPODocumentationSummary` | [Console and validation](console-and-validation.md) |
| look up a command | `Get-Help <command> -Full` | [Reference](reference.md) |

## See also

- [Documentation index](README.md)
- [Release history](../CHANGELOG.md)
