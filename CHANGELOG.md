# Changelog

All notable changes to GPODocumentation are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.19.2] - 2026-12-18

### Fixed

- `New-GPOBenchmarkCatalog -RunPath`: a registry entry of the type `REG_NONE` (an empty policy key such as `SystemCertificates\EFS\CRLs` and `\CTLs` in the Default Domain Policy) no longer becomes a check. There is no value to test, so a live test with `-ReadSystemState` reported it as `Drift` although nothing was wrong.

## [1.19.1] - 2026-12-18

### Changed

- `New-GPOBenchmarkCatalog -RunPath`: user rights that name built-in domain groups (Domain Admins, Enterprise Admins and every other domain SID with a RID below 1000) are written as `*-RID` instead of the full domain SID, so a customer baseline also fits another domain. Groups of the customer (RID 1000 and up) keep their exact SID.

### Documentation

- [docs/benchmark.md](docs/benchmark.md): walkthrough in a test environment (export, catalog, live test of the real state, drift experiment) and the use cases "changes over time" and "compare one domain with another".

## [1.19.0] - 2026-12-18

### Added

- `New-GPOBenchmarkCatalog -RunPath` (with `-TargetOu`, `-Role`, `-ExcludeConditional`): creates a **customer baseline** from the effective policy of an OU in a documentation run. The GPOs of the OU are resolved in precedence order (links, Enforced, Block Inheritance, disabled computer configuration, filtered GPOs as conditional); the winning value of every testable computer setting becomes a check that expects exactly that value. The reference of a check names the winning GPO and the GPOs it overrides, so an override of a Microsoft baseline by the customer's own GPOs is visible. For a domain controller the account policy only counts from GPOs linked at the domain. The catalog is used like any other: `Invoke-GPOSecurityBenchmark -Computer DC01 -CatalogPath <file> -Profile <Name> -ReadSystemState` tests systems live (with their real state), a newer run rated offline against it shows drift of the policy. The result object has the new property `Conditional`.
- `Examples/New-CustomerBaselineCatalog.sample.ps1`: creates the customer baseline, lists what the customer overrides and optionally tests computers live.

### Changed

- The offline benchmark and the new conversion share one reader of a run folder (`Get-GPOBenchmarkRunInput`); the results of `Invoke-GPOSecurityBenchmark -RunPath` are unchanged.

### Documentation

- [docs/benchmark.md](docs/benchmark.md): "Customer baseline from the effective policy of your GPOs" (scenario, steps, what the conversion does and its limits), the task table of Getting started, the reference, both READMEs and the German twins.

## [1.18.1] - 2026-12-18

### Changed

- `New-GPODocumentation -Benchmark` now shows the result in the console: a table "Security benchmark" with score and grade per system and profile at the end of the run (not with `-Quiet`). Before, the benchmark was only visible in the files, so a run with and without a working benchmark looked the same.
- A benchmark that could not be produced is no longer only a warning that scrolls by: the console ends with `[WARN] The benchmark was requested but not produced` and the reason, `Summary.json` has `BenchmarkError` (instead of `Benchmark`) and the result object has the property `BenchmarkError`. The documentation is still written.
- The release workflow creates the GitHub release of a version tag (with the CHANGELOG section as its notes) after the module was published to the PowerShell Gallery (`tools/Get-ChangelogSection.ps1`). The missing releases v1.15.1 to v1.18.0 were created from the CHANGELOG.

### Fixed

- Title of the built-in check AUD-014: "Audit Policy Change (audit subcategory)" instead of "Audit Audit Policy Change".

### Tests

- Console output and `BenchmarkError` of a documentation run with a working and a failing benchmark, the release notes script, and parameter-set tests that no longer depend on the UI language of the system.

## [1.18.0] - 2026-12-18

### Added

- `New-GPOBenchmarkCatalog`: converts the GPO backups of a Microsoft security baseline (`-BaselinePath`) or a DISA STIG (`-StigPath`: the XCCDF file, a folder or the ZIP from public.cyber.mil) into a catalog file for `-CatalogPath`, so baselines and STIGs of the Windows Server version in use can be kept, versioned, shared and updated. From a STIG it converts registry values (`HKLM`), advanced audit policy, user rights and account policy limits (CAT I, II, III become High, Medium, Low; the role follows the rule title); the rules that Group Policy cannot test are written with the reason to `<Name>.catalog.skipped.csv`. Supports `-WhatIf`, never replaces a file without `-Force`, reads the XML without entity resolution and unpacks a ZIP safely into a temporary folder.
- `-CatalogPath` for `New-GPODocumentation -Benchmark` and the batch key `catalogPath` (it existed for `Invoke-GPOSecurityBenchmark` only).
- `Examples/New-BenchmarkCatalogs.sample.ps1`: sample script that converts a DISA STIG and a Microsoft baseline into catalogs and rates a documentation run against them (tested end to end).
- `Tests/GPODocumentation.Catalog.Tests.ps1` (conversion, ZIP, skipped list, overwrite protection, audit GUID table checked against the shipped catalog) and batch tests for `catalogPath`.

### Fixed

- Benchmark: a text value that a security option stores in quotes (`SettingString="1"`) is now compared with the plain expected value; before, such a check (for example the smart card removal behavior) failed although the value was right.
- Tested against the four current DISA Windows Server STIGs (2016 V2R10, 2019 V3R9, 2022 V2R11, 2025 V1R4) and two sample runs; this led to the converter handling missing colons, text options, Kerberos policy, constants as user right names, the doubled "Audit" of the audit policy change rule and free-text registry values (skipped).

### Documentation

- [docs/benchmark.md](docs/benchmark.md): a worked example for Windows Server 2025 (download the STIG and the Microsoft baseline, convert both, look at the manual rules, rate a run, make it routine) next to the sample script `Examples/New-BenchmarkCatalogs.sample.ps1`.
- [docs/benchmark.md](docs/benchmark.md): "Which data the benchmark tests against": the module ships no original data of Microsoft, DISA or CIS (they change quarterly or may not be redistributed); the built-in profiles are the module's own approximation, and every profile has a way to test against the original instead (baseline, STIG ZIP, CIS Build Kit, own catalog).
- [docs/benchmark.md](docs/benchmark.md): "Keeping the benchmarks current" (the baseline content is per Windows Server version; what to download from the Security Compliance Toolkit, public.cyber.mil and where CIS/BSI stand; `-BaselinePath` or catalog; creating catalogs; loading a new baseline or STIG version and what happens to the deviation register), "`-RunPath` or live: which one?" with examples, a Windows Server 2025 quick start and the limits of the built-in catalog.
- [docs/getting-started.md](docs/getting-started.md): "The best way to use the tool" (recommended routine) and an overview of the options of `New-GPODocumentation`; the task table, the flow chart, the README and the docs index now cover the benchmark, the catalog conversion and the effective policy. Each with its German twin.

## [1.17.1] - 2026-12-18

### Removed

- `New-GPODocumentation -BenchmarkLanguage` and the batch key `benchmarkLanguage` (both only existed since 1.16.0): `-Language` / `"language"` is passed on to the benchmark report, so there is one language setting for everything.

## [1.17.0] - 2026-12-18

### Added

- `-Language de|en` (default `de`) for the whole documentation: `New-GPODocumentation` writes the HTML pages (index, GPO pages, benchmark report), the finding texts, the change log labels and the display names of the setting categories in English. The same parameter exists on `Compare-GPODocumentation`, `Compare-GPO`, `Compare-GPOReportFile` and `Compare-GroupPolicySettings` (HTML report and result labels). Batch configuration: `"language": "en"`. `-BenchmarkLanguage` stays and only overrides the language of the benchmark report. See [docs/output.md](docs/output.md#language-of-the-generated-pages).
- Tests that the comparison of two runs finds the same changes whichever language each run was written in (`Tests/GPODocumentation.Language.Tests.ps1`), and that German and English texts have the same keys.

### Changed

- `Invoke-GPOSecurityBenchmark` has the parameter sets `Run` (`-RunPath`, offline) and `Live` (default; `-Computer`, `-Domain`, `-Server`, `-Credential`, `-EvaluateWmiFilter`, `-ReadSystemState`). Mixing them now fails with PowerShell's "Parameter set cannot be resolved" instead of the former custom message. `New-GPODocumentation` keeps its run-time checks on purpose: a mandatory switch in a parameter set would make PowerShell prompt in unattended runs.

### Fixed

- Benchmark report in English: the note "the actual state could not be read from the system" was still German.

### Documentation

- Language, comparison across languages, parameter sets and the new tests are described in [docs/output.md](docs/output.md), [docs/compare.md](docs/compare.md), [docs/benchmark.md](docs/benchmark.md), [docs/batch.md](docs/batch.md), [docs/reference.md](docs/reference.md), [docs/console-and-validation.md](docs/console-and-validation.md) and the README, each with its German twin.
## [1.16.0] - 2026-12-17

### Added

- The benchmark report can be written completely in English: `Invoke-GPOSecurityBenchmark -Language en`, `New-GPODocumentation -BenchmarkLanguage en` and `"benchmarkLanguage": "en"` in the batch config (default `de`, so existing runs are unchanged). Interface, legend, status names, method section and the BSI requirements (new `TitleEn`, `HintEn`, `LayerEn`, `DescriptionEn` in `Benchmarks/BSI.requirements.json`) follow the language; `Title` and `Hint` in `BenchmarkBsi.csv` too. See [docs/benchmark.md](docs/benchmark.md#report-language).

## [1.15.1] - 2026-12-17

### Fixed

- Benchmark report: with several profiles or systems the status buttons (Alle, Abweichung, Nicht konfiguriert, Begründete Abweichung, Erfüllt) summed all profiles and systems, so the same check was counted once per profile and system. New filter buttons "Profil" and "System" (shown when there is more than one) restrict the tables, and the status counts are recalculated for the selection. The scorecards already counted per profile.

### Documentation

- Screenshots of real reports (documentation index, GPO page, security benchmark) in [README.md](README.md), [docs/output.md](docs/output.md) and [docs/benchmark.md](docs/benchmark.md) and their German counterparts (`docs/images/`).
- [docs/output.md](docs/output.md) lists the benchmark files (`SecurityBenchmark.html`, `Benchmark*.csv`) and explains the deviation register (`-DeviationFile`) as the input file of the benchmark, with examples.

## [1.15.0] - 2026-12-11

### Added

- `Invoke-GPOSecurityBenchmark -ReadSystemState` (with `-Credential`): additionally reads the real security settings of each computer from the system itself (`secedit` for account policy, security options, user rights and Kerberos; `auditpol /backup` by subcategory GUID, so it is independent of the Windows language; the registry values and services of the checks) and evaluates every check a second time. New columns `SystemStatus`, `SystemActual` and `Consistency` (`Confirmed`, `Drift`, `SystemBetter`, `Gap`) in `BenchmarkResults.csv`, `SystemScore`, `SystemGrade` and `Drift` in `BenchmarkScores.csv`, a column "Am System" and a second score line in the report, and `System-Ist` and `Drift` in the console summary. Needs local administrator rights and PowerShell remoting on each system; a system that cannot be read is marked `NotRead`. Not available with `-RunPath`. See [docs/benchmark.md](docs/benchmark.md).

### Fixed

- Live benchmark (`-Computer`, `-Recurse`): the lookup of GPO names by id was not initialized, which failed under strict mode in some paths.
- Benchmark report: the search field and the status/severity filter buttons sat below the scorecards and only stuck to the top of the window after scrolling past them. The filter bar now sits at the top of the page and stays pinned while you scroll (more compact, with a shadow); the table headers stick directly below it. On windows lower than 520 px the bar is not pinned.
- Benchmark report: the colored score cells of the overview no longer lose their color when the mouse is over the row.
- Benchmark report: the legend "So lesen Sie diesen Bericht" is collapsed by default.
- More well-known SIDs are shown by name in user rights (for example `S-1-5-32-554` as "Pre-Windows 2000 Compatible Access", Remote Desktop Users, Event Log Readers, Anonymous Logon, All Services) and more domain groups by their RID (Protected Users, Cert Publishers, Key Admins and others).

## [1.14.9] - 2026-12-10

### Changed

- Benchmark report: the status "Begründet" was unclear. It is now called "Begründete Abweichung" everywhere (chip, status, legend). A new legend "So lesen Sie diesen Bericht" explains every status and bar color and says where the justification is stored (deviation register CSV, `-DeviationFile`, columns, template). The status chips show their counts and have tooltips; when no deviation register is given the legend says why the status is empty.

## [1.14.8] - 2026-12-10

### Changed

- Benchmark report: the colored bars of the categories (green met, blue justified, grey not configured, red deviation) now follow the search and the status/severity filters. With an active filter each bar shows the statuses of the visible checks of its category and the number reads "x von y angezeigt"; without a filter the bars show the score as before.

### Fixed

- A missing or incomplete Group Policy Management feature (GPMC) on a domain controller or server ended with "Module 'GroupPolicy' not found" in PowerShell 7 or with the raw error "Could not load file or assembly 'Microsoft.GroupPolicy.Management.Interop'". Every command now imports the modules in one place and names what to install (`Install-WindowsFeature GPMC`, on Windows 10/11 the RSAT capability). PowerShell 7 no longer reports the Windows PowerShell only module `GroupPolicy` as missing when it is installed.

### Documentation

- The quick start of the READMEs and of [docs/getting-started.md](docs/getting-started.md) now shows `Install-Module GPODocumentation` (the module is on the PowerShell Gallery) and `Update-Module`; the import from a clone stays as the alternative.

## [1.14.7] - 2026-12-10

### Changed

- The error at the end of a `-Forest` run with failed domains now says that all other domains were documented and names the `-ExcludeDomain` parameter with the failed domains.

## [1.14.6] - 2026-12-10

### Fixed

- `-SkipHtmlReports` looked as if it was ignored: step 3 still showed the progress "Exporting GPO reports". It did skip `AllGPOs.html` and the HTML report per GPO, but the XML report per GPO is still exported because all settings are read from it. The progress now says "Exporting GPO report XML (HTML skipped, the settings are read from the XML)" and the step line ends with "XML reports, HTML skipped". [docs/performance.md](docs/performance.md) explains what is saved. A test checks that `-Forest` passes the switch (and `-SkipBackup`) on to every domain.
- The progress bar of the report export stayed on the screen after an error or Ctrl+C; it is now always closed.
- Tests prove that `-Forest` passes every skip switch (`-SkipBackup`, `-SkipSites`, `-SkipSysvolScan`, `-SkipRegistryPol`, `-SkipHtmlReports`, `-SkipChangeOrigin`), the other settings (`-RequireComment`, `-StaleAfterDays`, `-KeepRuns`, `-ThrottleLimit`, `-CustomerName`, `-OutputPath`) and the benchmark settings on to every domain of the forest. Only `-Server` applies to the start domain alone.

## [1.14.5] - 2026-12-10

Version 1.14.4 was never published to the PowerShell Gallery (its CI run failed on a test stub for machines without RSAT) and its GitHub tag cannot be reused; its changes ship with 1.14.5.

### Added

- Unreachable domain controllers are handled better. When the located domain controller of a domain does not answer, `Resolve-GPOTarget` (used by every command) asks the DC locator again and reads the DNS SRV records, skips hosts without an answer on TCP 9389 (ADWS) and uses the first working domain controller (a warning names it). If none works, the error lists every tried host with its reason and the usual causes instead of one cryptic message. Wrong credentials are reported as such, and with `-Server` no other domain controller is tried.
- `New-GPODocumentation -ExcludeDomain` skips domains in a `-Forest` run, for example a domain that is known to be unreachable.

## [1.14.3] - 2026-12-10

### Changed

- The description and tags of the module manifest (PowerShell Gallery) now mention the security filtering, WMI filters, whole-forest support and the security benchmark (Microsoft baseline, CIS, DISA STIG, BSI IT-Grundschutz).

### Fixed

- Benchmark report: the numbers in the headings ("Abweichungen und nicht konfigurierte Einstellungen (28)", "Erfüllte ... (3)") now follow the search and the status/severity filters ("2 von 28") and the counter next to the filters shows "2 von 31 Prüfungen angezeigt". Before they always showed the totals.
- A failing documentation run (for example when `ChangeLog.csv` cannot be written) no longer ends with three follow-up errors ("The variable '$result' cannot be retrieved because it has not been set") that hid the real cause; the original error now stops the command.
- The error for an unwritable `ChangeLog.csv` names the file, the account that ran the command and the usual causes (file owned by another account, read-only, open in another program, virus scanner) and what to do about it.

## [1.14.2] - 2026-12-10

Version 1.14.1 was tagged on GitHub but never published to the PowerShell Gallery (its CI run failed on Windows PowerShell 5.1); its changes ship with 1.14.2.

### Added

- The test scripts moved into the `Tests` folder (`Tests/GPODocumentation*.Tests.ps1` and `Tests/GPODocumentation.TestHelper.ps1`); `tools/Invoke-Tests.ps1` and the CI workflow run them from there. The module package is unchanged.
- The BSI section of the benchmark report explains the ids: a legend of the building blocks (SYS.1.2.3 Windows Server, APP.2.2 Active Directory Domain Services
  with layer and subject), a note on how to read ids such as SYS.1.2.3.A3, and the requirements grouped per building block. The texts come from `Benchmarks\BSI.requirements.json` (`Blocks`).
- A `-Benchmark` run documents hardening of member servers: `-Recurse` (`-BenchmarkRecurse` in `New-GPODocumentation`, `benchmarkRecurse` in the batch file) rates **all Windows servers** in a `-TargetOu` and in all OUs below it, each server on its own with its security filtering. Offline (`-RunPath`) the OUs below the given OUs are rated as targets of their own. Named servers (`-Computer`) are searched in the whole domain, no OU is needed. With `-Role MemberServer` domain controllers below the OU are skipped. See "Member servers: examples" in [docs/benchmark.md](docs/benchmark.md).
- Tab completion for `-Profile` of `Invoke-GPOSecurityBenchmark` and `-BenchmarkProfile` of `New-GPODocumentation` (`MS-Baseline`, `CIS-L1`, `CIS-L2`, `STIG`, `BSI`; the profiles of
  `-CatalogPath` are offered too). Several profiles are comma separated, for example `-Profile MS-Baseline, CIS-L1, BSI`; completion works after each comma. Other profile names stay allowed.

### Fixed

- `Get-GPOComputerContext` and `Get-GPOUserContext` failed against a real domain with "The requested search operation is only supported for base searches", so `Invoke-GPOSecurityBenchmark -Computer` and `Get-GPOEffectivePolicy` did not work. `tokenGroups` is a constructed attribute that AD only returns for a base search; the object is now found first and `tokenGroups` is read by identity.
- `-Profile CIS-L2` was rejected as unknown although it is documented (Level 2 includes Level 1 and has no tags of its own). It is accepted now.
- A run from an older module version (no `LinkTargets.csv` or without the `Scope` column) now gives a clear message instead of a property error when it is evaluated offline.
- The offline benchmark failed on Windows PowerShell 5.1 ("The attribute cannot be added because variable Computer ...", `GetNewClosure`). The settings reader is now built in its own scope.
- Security filtering: a trustee whose permission level `Get-GPPermission` reports as `GpoCustom` (for example Edit plus Apply) is no longer treated as "not in the filtering".
  The GPO is rated `Conditional` with the reason "Custom permissions ...", because the Apply right cannot be read from that level.

## [1.14.0] - 2026-12-10

Version 1.14.0 was never tagged or published; its changes ship with 1.14.2.

### Added

- **`New-GPODocumentation -Forest`** documents every domain of the forest of the target domain (root, child and tree domains), one after the other,
  with the same parameters, one folder per domain. Without `-Forest` nothing changes: only the domain of the local computer (or `-Domain`) is
  documented. A domain that fails does not stop the others; at the end the command throws and names the failed domains. The result objects of
  all successful domains are emitted. See [docs/cross-forest.md](docs/cross-forest.md).
- **BSI IT-Grundschutz view** for the security benchmark: the profile `BSI` (`Benchmarks\BSI.catalog.json`, 33 checks) maps GPO settings to
  requirements of the building blocks SYS.1.2.3 Windows Server and APP.2.2 Active Directory Domain Services (requirement ids and levels checked
  against the IT-Grundschutz-Kompendium). The report has a section "BSI IT-Grundschutz: Anforderungen" per system (status `Erfüllt`, `Technisch erfüllt`,
  `Abweichung`, `Nicht konfiguriert`, `Manuell nachzuweisen`, level Basis/Standard/Erhöht) and the run writes `BenchmarkBsi.csv`. Requirements that a
  GPO cannot show (process, concept, AD data) are listed as manual, never as failed. The new operator `MembersExclude` (`Forbidden`) is available in catalogs.
- **Benchmark settings in the batch configuration**: `benchmark`, `evaluateWmiFilter`, `benchmarkProfile`, `benchmarkComputer`, `benchmarkTargetOu`,
  `baselinePath`, `baselineName` and `deviationFile` in `defaults` or per target (`"benchmark": false` switches it off for a target; the paths are checked,
  also by `-ValidateOnly`). The batch result has `BenchmarkPath`; `New-GPODocumentation` returns `BenchmarkPath` and `Benchmark` (scores).
  See [docs/batch.md](docs/batch.md) and [docs/benchmark.md](docs/benchmark.md).

## [1.13.1] - 2026-12-09

### Changed

- **New look of all HTML pages** (index, GPO pages, run and GPO comparisons): shared stylesheet with a header, card style tables with rounded
  corners and hover rows, a blue accent on section headings, key figure cards (with a red accent when findings exist), the file links of the run
  as chips, a pill shaped filter field and softer badges and finding boxes. The pages are wrapped in a `<main>` container and have a
  viewport meta tag; a print style hides the filter and the file links. No JavaScript was added, content, file names and CSV files are
  unchanged.
- **Search and filter where the customer needs it.** The GPO pages have a search field over the settings (it opens the matching categories and
  hides the rest), the security benchmark report has a sticky search field with status chips (deviation, not configured, justified, met)
  and severity chips. The filter of `index.html` is unchanged. Plain inline JavaScript, works offline.

## [1.13.0] - 2026-12-09

### Added

- **Security benchmark.** `Invoke-GPOSecurityBenchmark` and `New-GPODocumentation -Benchmark` rate the hardening of domain controllers
  and member servers against the profiles `MS-Baseline`, `CIS-L1`, `CIS-L2` and `STIG` of a curated starter catalog
  (`Benchmarks\WindowsServer.catalog.json`, about 130 checks; the `CIS-L1` and `STIG` tags were cross-checked against the public CIS
  Windows Server 2022 v5.1.1 L1 DC list and the DISA STIG V2R11, the `MS-Baseline` tags could not be verified publicly: use `-BaselinePath`
  for an authoritative comparison) and/or a Microsoft security baseline imported from its GPO backups
  (`-BaselinePath`, expects exactly the baseline values). The effective policy decides: precedence, security filtering of the computer,
  disabled sections, optional WMI filters; account policies of a domain controller count only from the domain GPO. Statuses `Pass`, `Fail`,
  `NotConfigured`, `Accepted`; severity weighted score with grade, plus a score of only the configured checks. Documented, justified
  deviations (`-DeviationFile`, with approver and expiry) count as met. Output: `SecurityBenchmark.html` (own layout), `BenchmarkResults.csv`,
  `BenchmarkScores.csv` and `BenchmarkRules.csv` (flat, with numeric `Weight` and `Compliant` for Excel pivot tables); the run index links
  the report and `Summary.json` has a `Benchmark` section. Own catalogs with `-CatalogPath`.
  See [docs/benchmark.md](docs/benchmark.md). Not yet passed through by `Invoke-GPODocumentationBatch`.
- **`Get-GPOEffectivePolicy`**: shows which GPOs apply to computers or users and why a linked GPO does not apply, from
  Active Directory alone. It evaluates **security filtering** (apply and read permission against the token groups of
  the computer or user, nested groups and deny entries included; edit rights alone do not apply a GPO), a disabled
  computer or user configuration and **WMI filters** (WQL rules read from AD, evaluated on the computer with
  `-EvaluateWmiFilter`; a filter that is not or cannot be evaluated makes the GPO `Conditional`, never silently "not
  applied"). See [docs/effective-policy.md](docs/effective-policy.md).
- `Permissions.csv` and `WmiFilters.csv` in every run, and a `WmiFilterId` column in `Inventory.csv`, so the filters can
  be evaluated offline later.
- The effective order per OU in `index.html` has a **Filter** column: GPOs filtered to groups are marked with the groups,
  WMI filters are shown by name.

## [1.12.4] - 2026-12-08

### Fixed

Found with a real customer report (621 reported conflicts, about half of them false):

- **"Not configured" is no conflict.** ADMX policies with `State=NotConfigured` are listed in the report; they were
  reported as conflict against an enabled or disabled value of another GPO. They are now ignored by the conflict check
  and by `Compare-GPO` / `Compare-GroupPolicySettings` (treated like a setting that is not there).
- **Entries were paired by position.** Items without a name of their own (`SecurityOptions`, advanced `AuditSetting`)
  were named `SecurityOptions #2`, `AuditSetting #3`, so entry 2 of one GPO was compared with a different entry 2 of
  another one. They are now named after the leaf that identifies them (`SecurityOptions: LSAAnonymousNameLookup`,
  `AuditSetting: System/Logon`). An item without such a leaf keeps a running number and is left out of the conflict
  check. Setting names of these items change, so the first run comparison after the update lists them as removed and
  added.
- **Group Policy Preferences collections** (for example Registry) were read as one `Windows-Einstellungen` row when the
  extension had an unexpected name and then reported as conflict (255 of 621 rows). Items with a `clsid` attribute are
  now preferences: one row per item and not part of the conflict check.
- **The conflict table in `index.html` was far too wide** (eight columns, long values and target lists). Each GPO pair is
  now a collapsed block with a narrow four-column table (setting, winner, overridden, link targets); long values are
  shortened (full text in the tooltip and in `Conflicts.csv`) and long words wrap.

## [1.12.3] - 2026-12-08

### Fixed

- `NonAdminEdit` could end with an empty list ("...dürfen die GPO bearbeiten: ") when an editor's name could not be
  resolved (deleted account, trust not reachable). Unresolved trustees now appear with their SID string
  ("S-1-5-21-... (nicht auflösbar)") in `NonAdminEdit`, `ForeignDomainEdit`, `Delegations.csv` and the security
  filtering; the `UnknownTrustee` finding lists the SIDs.

## [1.12.2] - 2026-12-08

### Fixed

- The publish script `tools/Publish-GPODocumentation.ps1` overwrote its own `-Repository` parameter with a local
  variable of the same name (PowerShell variable names are case-insensitive), so the upload to the PowerShell Gallery
  failed in the first release run. Nothing had been published; version 1.12.1 was never released and its tag was removed.
  New tests run the script against mocked gallery commands and fail when a script assigns a variable named like one of
  its parameters.

## [1.12.1] - 2026-12-08

### Added

- Release workflow for the PowerShell Gallery (`.github/workflows/publish.yml`, GitHub Actions): triggered by version
  tags, reuses the CI tests as a gate, stages the module and publishes it after an approval of the `PSGallery`
  environment. The staging and upload logic is in `tools/Publish-GPODocumentation.ps1` (checks that the tag equals
  the manifest version, skips a version that already exists, dry run without `-Publish`). `ci.yml` can be called by
  other workflows.
- Manifest: `ReleaseNotes` link and the tags `PSEdition_Desktop` and `PSEdition_Core` for the gallery page.

## [1.12.0] - 2026-12-08

### Changed

- GPOs can only be linked to the domain, OUs and sites, not to other AD containers such as `CN=Users`. The tool now
  calls these **link targets** (German: Verknüpfungsziele) everywhere instead of "containers": index page, GPO page,
  console, documentation and help. The file `Containers.csv` is now `LinkTargets.csv` (older runs with
  `Containers.csv` are still read), the run comparison area `Container` is now `LinkTarget`, and `Summary.json`
  has `Counts.LinkTargets` instead of `Counts.Containers`.

### Added

- Finding `SettingsNotShown`: a GPO whose report shows no setting but that has client-side extensions of a third
  party (for example Citrix) is mentioned, not documented or compared, and no longer reported as `Empty` or
  `EmptyLinked`. `Get-EmptyGPO` skips such GPOs. It is information only (not critical, no notification). The
  extensions are read with one query for all GPOs (`gPCMachineExtensionNames`, `gPCUserExtensionNames`).

## [1.11.1] - 2026-12-08

### Changed

- Editors from **other domains** (for example an admin domain with delegated edit rights) are no longer reported as
  `NonAdminEdit`. They get the new finding `ForeignDomainEdit`, shown with the domain (`DOMAIN\name`) and worded as
  information that may well be intended; it is not critical and sends no notification. `NonAdminEdit` now means
  non-administrative accounts of the own domain and also shows the domain.
- Setting conflicts are grouped by GPO pair (`GpoPair`, `PairConflictCount` in `Conflicts.csv`), the pair with the
  most conflicts first; `index.html` starts with a table "Which GPOs are in conflict?" and shows each pair once.

### Added

- `Delegations.csv` and the index table "Delegierte Bearbeiten-Rechte": which identity may edit how many GPOs, with
  origin (own or other domain). An identity on many GPOs (at least 3 and at least half) is highlighted.
- `ForeignDomainEdit` for `-FailOnFinding`; `Counts.DelegatedIdentities` in `Summary.json`.

## [1.11.0] - 2026-12-07

### Changed

- **Breaking for scripts that called internal helpers directly:** the module now exports only the 18 commands an
  administrator uses on their own (60 before). Helpers such as `Get-GPOInventory`, `Read-GPOBatchConfig`,
  `Import-GPORun`, `New-GPONotice`, `Get-GPORegistrySettingRow`, `Get-AppliedGroupPolicies` and `Get-GPOSettingConflict`
  are no longer exported. The setting conflicts remain part of every run (`Conflicts.csv`).
- A contract test now requires a synopsis, description, example and parameter descriptions for every exported
  command.

### Documentation

- docs/reference lists the 18 public commands and, separately, all internal functions with their purpose.
- Completed the help of `Invoke-AsCredential`, `Show-GPORunComparison` and `Show-GPOSettingComparison`.
- Made clear how `Compare-GroupPolicySettings` works: it runs once on the admin host, asks which GPOs apply to each
  server by remote RSoP, reads their settings from the domain controller (current definition, not the last processed
  state), covers the computer configuration only, needs both servers in one domain and local administrator rights on
  both. A table in docs/compare shows where each comparison command runs and what it reads; the wording "applied GPOs"
  was replaced throughout.

## [1.10.2] - 2026-12-07

### Added

- Continuous integration (GitHub Actions, `.github/workflows/ci.yml`): every push and pull request runs all Pester
  tests and PSScriptAnalyzer on PowerShell 7 and on Windows PowerShell 5.1, and checks the documentation links and the
  German/English twins. `tools/Invoke-Tests.ps1` runs the same locally (installs missing modules, exit code 1 on failure).

### Fixed

- A test assumed that `.Count` exists on a single object; it failed on Windows PowerShell 5.1 (found when the test suite
  was run on 5.1 for the first time; the module itself was not affected).

### Documentation

- The documentation is split into one bilingual document per topic in docs/ (index with flow diagrams in docs/README.md); the READMEs are landing pages.

## [1.10.1] - 2026-12-07

### Fixed

- A GPO that a read-only account cannot read (no read permission on the GPO) no longer produces a false `GpoRemoved`
  change: when the GPO is missing from the inventory but a link to it still exists, the change log says `GpoNotVisible`
  ("deleted, or no read permission"). The `DanglingLink` finding now names the GPO id and says that the GPO may only be
  unreadable for the account of the run (lab test with a Domain Users account: documentation, backup, SYSVOL and
  registry values work; one GPO without read permission for it was reported as dangling link).

## [1.10.0] - 2026-12-07

### Added

- `Invoke-GPODocumentationBatch`: documents several domains and forests from one admin host (or locally per domain)
  from a JSON configuration, with a credential per target domain, run settings in `defaults` and per target, and a
  notification per target or for all (`Send-GPODocumentationNotification`). A failing target never stops the others and
  creates one `DocumentationFailed` notification until it works again; `-FailOnError` makes a scheduled task fail,
  `-ValidateOnly` checks the file and the secrets without contacting a domain, `-Target` selects targets.
- Secrets are references (SecretManagement `secret`, DPAPI `clixml`, `env`), never part of the file; unknown settings
  are rejected. Summary objects and `<outputPath>\Batch\batch-<time>.json` (without secrets).
- `Send-GPODocumentationNotification -StatePath` (folder of the memory of reported findings).
- Example configuration `Examples\batch-config.sample.json`; README (EN/DE): section "Batch operation".
- New commands `Read-GPOBatchConfig` and `Resolve-GPOBatchReference`.

## [1.9.0] - 2026-12-07

### Added

- `Send-GPODocumentationNotification` sends changes and new critical findings of a run to a webhook or ticket system:
  Microsoft Teams (Adaptive Card for a Workflows webhook), Slack, ServiceNow (Table API), Jira (REST API v2),
  PagerDuty (Events API v2), Opsgenie, Splunk (HEC) and a generic JSON format for everything else (Power Automate,
  Logic Apps, n8n, Zapier, SIEM). Basic authentication (`-Credential`), custom headers (`-Header`), format specific
  `-Option`, `-NotifyOn`, retries on network errors/HTTP 429/5xx, `-WhatIf` preview of the payload.
- Findings that were already reported to the same destination are not reported again (state per destination without the
  URL), so scheduled runs do not create duplicate tickets; `-Repeat` disables this.
- The URL is treated as a secret: https is required (`-AllowHttp` for tests), messages show only the host name, the
  PagerDuty routing key is masked in the returned payload, the raw error is removed from `$Error`.
- The result object of `New-GPODocumentation` now contains `Changes`, `Forest` and `DomainController`.
- New helper commands `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState`.
- README (EN/DE): section "Notifications and ticket systems" with examples for each system and a scheduled task.

## [1.8.1] - 2026-12-07

### Changed

- When the account of a change cannot be determined, `ChangedBy` now contains the reason, for example
  `nicht ermittelbar (no event 5136 in the time window (auditing of directory service changes off, or log rotated))`,
  instead of only `nicht ermittelbar`.

## [1.8.0] - 2026-12-07

### Added

- Change origin: every change in the change log now gets `ChangedAt` and `ChangedOnDc` (time and originating domain
  controller of the last change of the GPO or container) from the replication metadata
  (`Get-ADReplicationAttributeMetadata`). One query per changed object against the DC in use, never a query of all DCs;
  `-SkipChangeOrigin` turns it off.
- `New-GPODocumentation -ResolveChangedBy` also finds the ACCOUNT: the Security log of the originating DC is searched for
  event 5136 in a window of two minutes around the change (needs "Audit Directory Service Changes" and read access to the
  Security log; otherwise the entry says "nicht ermittelbar"). Stored in `ChangedBy`.
- The change log tables show the new column "Geändert (laut AD)"; old `ChangeLog.csv` files without the new columns
  keep working.
- New commands `Get-GPOChangeOrigin`, `Get-GPOChangeActor`, `Add-GPOChangeOrigin`.

## [1.7.0] - 2026-12-07

### Added

- `New-GPODocumentation -SkipHtmlReports` skips the native HTML reports (`AllGPOs.html`, `Reports\*.html`), the most
  expensive step in large forests. The XML report per GPO is still exported, all settings are read from it.

### Changed

- A `SettingsChanged` entry in the change log whose GPO version did not change now says so
  ("Report content changed, GPO version unchanged") instead of showing identical version numbers.

## [1.6.0] - 2026-12-07

### Added

- `Compare-GPOReportFile` compares two GPOs offline from report XML files or GPO backup folders (Microsoft baselines,
  old backups); registry values of backup folders are included.
- Per-step timings: the console shows the seconds of every step, `Summary.json` contains `Timings` and
  `DurationSeconds`, the result object has `DurationSeconds`.
- Performance section in the README: which steps cost the most time and the recommended order of runs.
- README section for the manually maintained fields in `GPOMetadata.csv`.
- Registry values are read in parallel on PowerShell 7 (`-ThrottleLimit`, from 20 GPOs on, also with `-Credential`).

### Changed

- The change log column "Erfasst von" is now "Erstellt von".
- The result object of `New-GPODocumentation` has plain-text findings (`GpoName`, `Code`, `Finding`) and a compact
  default display; `Format-List *` shows all properties.
- Long `REG_BINARY` values show the first 32 bytes and the size.

## [1.5.0] - 2026-12-07

### Added

- Registry values (key, value name, type, data) from `registry.pol` in SYSVOL: category "Registry-Werte" on the GPO
  page, `RegistryValues.csv`, part of comparisons and conflict detection, `-SkipRegistryPol`, `Get-GPORegistryPolicy`.
  The result can be looked up in tools such as <https://gpsearch.azurewebsites.net/>.

### Changed

- Group Policy Preferences items get one named row each with readable key/value lines (for example "Folder: Install")
  instead of one flat string; technical noise is dropped and actions and flags are translated.

## [1.4.0] - 2026-12-07

### Added

- Security findings: `NoAuthenticatedUsersRead` (MS16-072), `NonAdminEdit`, `UnknownTrustee`, `CpasswordFound`
  (SYSVOL scan for GPP `cpassword`, MS14-025), `DanglingLink`, `Stale` (`-StaleAfterDays`), `NoComment`
  (`-RequireComment`).
- Setting conflicts between effective GPOs (`Conflicts.csv`, `Get-GPOSettingConflict`).
- GPMC comment and the comment of individual settings are read and shown.
- `Summary.json`, `Manifest.sha256` and `Test-GPODocumentationIntegrity`, `Remove-GPOOldRun` / `-KeepRuns`,
  `-FailOnFinding`, `-CustomerName`, a filter box in the index.

## [1.3.0] - 2026-12-07

### Added

- Plain ASCII console output with colors for Windows PowerShell 5.1 and PowerShell 7, `Show-*` commands, `-Quiet`,
  `NO_COLOR` support.

## [1.2.2] - 2026-12-07

### Fixed

- `Get-GPPermission` needs `-DomainName` instead of `-Domain`.

### Added

- Input validation for names, paths and credentials; contract and end-to-end tests with signature-enforcing mocks.

## [1.2.1] - 2026-12-07

### Fixed

- `Get-AppliedGroupPolicies` used the non-existent `-Domain` parameter of `Get-GPResultantSetOfPolicy`.

## [1.2.0] - 2026-12-07

### Added

- `Get-EmptyGPO` and the `EmptyLinked` finding for linked GPOs without any setting; `Findings.csv`.

## [1.1.0] - 2026-12-07

### Added

- `Compare-GPODocumentation` compares two documentation runs; German README.

## [1.0.0] - 2026-12-07

### Added

- Initial release: GPO documentation following the documentation template (inventory, links, link order, effective
  precedence, settings per category, change log between runs, backup), GPO comparison and server comparison,
  documentation of other forests with a dedicated credential.
