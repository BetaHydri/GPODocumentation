# GPODocumentation

**English** | [Deutsch](README.de.md)

[![CI](https://github.com/BetaHydri/GPODocumentation/actions/workflows/ci.yml/badge.svg)](https://github.com/BetaHydri/GPODocumentation/actions/workflows/ci.yml)

PowerShell module that creates **revision-proof documentation of Active Directory Group Policy** (inventory,
links and Link Order per OU, effective precedence, settings, change log, backup/rollback) and **compares GPOs**,
the GPOs that apply to two servers (queried remotely from the admin host), and **two assessments over time** (what changed since the last documentation).
It can document another forest/domain from an admin forest account.

## Key features

- **Documentation** of a domain: index with search, one page per GPO (with settings search), native reports, backup, CSV files, change log
  ([Output](docs/output.md))
- **Compare** two assessments, two GPOs, GPOs from files and baselines, and the GPOs that apply to two servers (remote query from the admin host);
  what changed between runs is found whatever language each run was written in
  ([Comparing](docs/compare.md))
- **German or English**: `-Language en` writes the HTML pages, the benchmark report and the finding texts in English (default `de`)
  ([Output](docs/output.md#language-of-the-generated-pages))
- **Security and hygiene checks** (`cpassword`, delegation, dangling links) and setting conflicts
  ([Findings](docs/findings.md))
- **Registry values** (key, value name, type, data) of administrative templates ([Settings](docs/settings.md))
- **Effective policy** of a computer or user from AD: security filtering (groups, deny), WMI filters, disabled sections
  ([Effective policy](docs/effective-policy.md))
- **Security benchmark** of domain controllers and member servers (Microsoft baseline, CIS, STIG, BSI IT-Grundschutz with requirement ids
  or your own baseline), scored in an HTML report and CSV files for Excel; optionally with the real state of each system (`-ReadSystemState`);
  baseline and free DISA STIG of your Windows Server version can be converted into a catalog you keep and update (`New-GPOBenchmarkCatalog`) ([Security benchmark](docs/benchmark.md))
- **Another forest or domain** from an admin forest account; with `-Forest` the whole forest with all child domains
  ([Cross-forest](docs/cross-forest.md))
- **Batch operation**: several domains and forests from one admin host with one JSON file
  ([Batch operation](docs/batch.md))
- **Notifications** to Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk or any webhook
  ([Notifications](docs/notifications.md))
- **Who changed a GPO**, when and on which DC ([Change origin](docs/change-origin.md))
- **Integrity and housekeeping**: `Summary.json`, SHA-256 manifest, `-KeepRuns`
  ([Automation](docs/automation.md))
- **Performance switches** for big forests ([Performance](docs/performance.md))

## Screenshots

Reports from a test environment (German, the default; `-Language en` writes them in English):

| Documentation index (`index.html`) | Security benchmark (`SecurityBenchmark.html`) |
| --- | --- |
| [![Documentation index with scope, inventory, notes and links per domain, OU and site](docs/images/documentation-index.png)](docs/output.md) | [![Security benchmark with pinned filter bar, overview matrix, scorecards and details](docs/images/benchmark-report.png)](docs/benchmark.md#output) |

More: [one page per GPO](docs/output.md#output-of-new-gpodocumentation).

## What's new

Changes since the last release (details in the [Changelog](CHANGELOG.md)):

| New | Example | Documentation |
| --- | --- | --- |
| **Customer baseline from the effective policy**: the GPOs of an OU are resolved in precedence order (for example a Microsoft baseline first, then the customer's own GPOs that override it); the winning values become a catalog against which servers are tested live, also with their real state | `New-GPOBenchmarkCatalog -RunPath D:\Docs\corp.local\20261209-080000 -Name CUST-DC -OutputPath D:\Catalogs` | [Customer baseline](docs/benchmark.md#customer-baseline-from-the-effective-policy-of-your-gpos) |
| **Customer baseline over time and between domains**: rate a later run against the catalog to find every changed setting, or rate another domain against the catalog of one domain (built-in groups such as Domain Admins match in every domain); step-by-step walkthrough for a test forest | `Invoke-GPOSecurityBenchmark -RunPath $laterRun -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC` | [Walkthrough and use cases](docs/benchmark.md#walkthrough-in-a-test-environment-export-the-gpos-of-the-domain-controllers-then-test-the-real-state-against-them) |
| **`New-GPOBenchmarkCatalog`**: converts the Microsoft baseline (GPO backups) or a free **DISA STIG** (XCCDF or the ZIP from public.cyber.mil) of your Windows Server version into a catalog file that you keep, version and update; the STIG rules that Group Policy cannot test are listed in a CSV | `New-GPOBenchmarkCatalog -StigPath .\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs` | [Keeping the benchmarks current](docs/benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs) |
| **`-CatalogPath`** also in `New-GPODocumentation -Benchmark` and in the batch file (`catalogPath`), not only in `Invoke-GPOSecurityBenchmark` | `New-GPODocumentation -Benchmark -CatalogPath D:\Catalogs\MS-WS2025.catalog.json -BenchmarkProfile MS-WS2025` | [Batch operation](docs/batch.md) |
| Worked example and sample script: convert a DISA STIG and a Microsoft baseline of Windows Server 2025 and rate a run against both | `.\Examples\New-BenchmarkCatalogs.sample.ps1 -StigZip .\stig.zip -BaselineFolder D:\Baselines\WS2025 -RunPath D:\Docs\corp.local\20261209-080000` | [Worked example](docs/benchmark.md#worked-example-windows-server-2025-stig-and-microsoft-baseline) |
| Guidance: which baseline for which Windows Server version, `-BaselinePath` or a catalog, `-RunPath` or live, how to load a new baseline version | Read the sections | [Keeping the benchmarks current](docs/benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs), [RunPath or live](docs/benchmark.md#-runpath-or-live-which-one) |
| **Whole documentation in English**: index, GPO pages, benchmark report and finding texts; the comparison of runs is not affected by the language | `New-GPODocumentation -Language en` (batch: `"language": "en"`) | [Output](docs/output.md#language-of-the-generated-pages) |
| English reports for the comparison commands | `Compare-GPODocumentation -DomainPath D:\Docs\customer.local -Language en` | [Comparing](docs/compare.md#changes-between-runs-and-the-language) |
| Benchmark report: filter buttons **Profile** and **System**; the status counts follow the selection instead of adding up all profiles | Open `SecurityBenchmark.html` | [Output](docs/benchmark.md#output) |
| `Invoke-GPOSecurityBenchmark` has the parameter sets `Run` (offline, `-RunPath`) and `Live` | `Get-Help Invoke-GPOSecurityBenchmark` | [Offline run or live query](docs/benchmark.md#offline-run-or-live-query) |
| Benchmark reads the **real state of each system** (`secedit`, `auditpol`, registry, services) and compares it with the GPO result (`Confirmed`, `Drift`, `SystemBetter`, `Gap`); needs local admin and WinRM per system | `Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -ReadSystemState` | [Reading the system state](docs/benchmark.md#reading-the-system-state) |
| The same for a server of another domain with an admin account | `Invoke-GPOSecurityBenchmark -Domain child.corp.local -Server dc1.child.corp.local -Computer SRV07 -ReadSystemState -Credential (Get-Credential)` | [Security benchmark](docs/benchmark.md) |
| Benchmark report: **filter bar pinned** at the top while scrolling, table headers below it, score colors stay on hover, legend collapsed | Open `SecurityBenchmark.html` | [Output](docs/benchmark.md#output) |
| More **well-known SIDs by name** in user rights (for example `S-1-5-32-554` = Pre-Windows 2000 Compatible Access) | Column "Actual" of the right checks | [Security benchmark](docs/benchmark.md) |

## Benchmark profiles at a glance

The security benchmark rates against these profiles (`-Profile MS-Baseline, CIS-L1, STIG`; details in [Security benchmark](docs/benchmark.md#profiles-and-sources)):

| Profile | Origin | Character |
| --- | --- | --- |
| `MS-Baseline` (default) | Microsoft security baselines | Microsoft's own recommendation per Windows Server version |
| `CIS-L1` | CIS Benchmarks, Level 1 | Basic hardening, low risk for operations |
| `CIS-L2` | CIS Benchmarks, Level 2 | High protection needs, stricter (contains Level 1) |
| `STIG` | DISA STIG (US Department of Defense) | Strict, mandatory for US agencies |
| `BSI` | BSI IT-Grundschutz (SYS.1.2.3, APP.2.2) | Mostly process requirements; GPO checks plus requirement view |
| imported baseline | `-BaselinePath` (GPO backups) | Expects exactly the baseline values |
| your own catalog | `-CatalogPath`, for example made by `New-GPOBenchmarkCatalog` from the baseline or DISA STIG of your Windows Server version | What the file contains; the profile name is the `-Name` you gave |

The built-in catalog is a curated starter set and a technical pre-check, not a certified CIS or STIG audit. It is not tied to one Windows Server version: for 2025 (or any other version) use the baseline or STIG of that version, see [Keeping the benchmarks current](docs/benchmark.md#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs).

The module ships no original CIS, DISA or Microsoft data (they change quarterly or may not be redistributed); which data each profile rests on, and how to test against the original instead, is in
[Which data the benchmark tests against](docs/benchmark.md#which-data-the-benchmark-tests-against).

## Requirements

- PowerShell 5.1 or 7
- RSAT: `GroupPolicy` and `ActiveDirectory` modules
- Read access to all GPOs; `Compare-GPODocumentation` works offline on the CSV files of two runs

Details: [Getting started](docs/getting-started.md).

The best way to work with the tool (schedule the documentation, compare after every run, rate the hardening, keep the baseline of your Windows version current) and an overview of the options are in
[Getting started](docs/getting-started.md#the-best-way-to-use-the-tool).

## Quick start

```powershell
# Install from the PowerShell Gallery (update later with Update-Module GPODocumentation)
Install-Module GPODocumentation -Scope CurrentUser
Import-Module GPODocumentation
# From a clone of this repository instead: Import-Module .\GPODocumentation.psd1

# Full documentation (index, one page per GPO, native reports, backup, CSV, change log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# Add the security benchmark (Microsoft baseline and BSI) as its own HTML report with a score
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Benchmark -BenchmarkProfile MS-Baseline, BSI

# Rate an existing run later and offline (no domain access), for example with another profile
Invoke-GPOSecurityBenchmark -RunPath D:\GPO-Dokumentation\corp.local\20261209-080000 -Profile MS-Baseline, CIS-L1

# Use the baseline or DISA STIG of your Windows Server version: convert once, reuse the file
New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs
Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath D:\Catalogs\MS-WS2025.catalog.json -Profile MS-WS2025

# Whole forest with all child domains (without -Forest only the domain of the server)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Forest
# What changed since the previous assessment? (compares the two most recent runs)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Several domains and forests from one admin host
Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError
```

## Documentation

The documentation has one document per topic in [docs/](docs/README.md), each in English and German
(German files end in `.de.md`).

| Topic | Document |
| --- | --- |
| Overview and flow diagram | [docs/README.md](docs/README.md) |
| Requirements, quick start, which command for which task | [Getting started](docs/getting-started.md) |
| Files and folders of a run | [Output](docs/output.md) |
| Comparing assessments, GPOs, files, servers | [Comparing](docs/compare.md) |
| Another domain or forest | [Cross-forest](docs/cross-forest.md) |
| Many domains from one host | [Batch operation](docs/batch.md) |
| Webhooks and ticket systems | [Notifications](docs/notifications.md) |
| Who changed a GPO | [Change origin](docs/change-origin.md) |
| What costs time | [Performance](docs/performance.md) |
| `GPOMetadata.csv` | [Manual fields](docs/metadata.md) |
| Security checks and conflicts | [Findings](docs/findings.md) |
| Registry values and comments | [Settings](docs/settings.md) |
| Which GPOs apply to a computer or user (security filtering, WMI filters) | [Effective policy](docs/effective-policy.md) |
| Security benchmark: score and report for hardening | [Security benchmark](docs/benchmark.md) |
| `Summary.json`, manifest, clean-up | [Automation](docs/automation.md) |
| Console output and input checks | [Console and validation](docs/console-and-validation.md) |
| Commands, notes, tests | [Reference](docs/reference.md) |

## Changelog

The release history is in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE). Provided as is, without warranty. Test in a lab first; the module only reads from AD and
GPOs (`Backup-GPO` writes to the output folder), but it runs with the privileges of the account you give it.
