# Security benchmark: rate the hardening of domain controllers and member servers

English | [Deutsch](benchmark.de.md)

[Documentation index](README.md) > Security benchmark

`Invoke-GPOSecurityBenchmark` (and `New-GPODocumentation -Benchmark`) rates what the Group Policies **that really apply**
to domain controllers and member servers configure, against benchmark profiles. The result is a score and a grade per
system and profile, a report of its own (`SecurityBenchmark.html`) and flat CSV files for Excel and pivot tables.

> The built-in catalog is a **curated starter set** with the module's own wording. It is a technical pre-check, not a
> certified CIS, DISA STIG or BSI assessment. "Not configured" only means that no GPO sets the value; the operating system
> default or a local setting can still be secure. The real state of a system (registry, `secedit`, `auditpol`) is only read with
> `-ReadSystemState` (see [Reading the system state](#reading-the-system-state)); without it the result is a model from Active Directory.

## Quick start

```powershell
# Offline: rate the Domain Controllers OU of an existing documentation run
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -Profile MS-Baseline, CIS-L1

# Live: rate computers one by one (security filtering of each computer is taken into account)
Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, CIS-L1, STIG

# Test against the official Microsoft baseline of the operating system version (Security Compliance Toolkit), here Windows Server 2025
Invoke-GPOSecurityBenchmark -Computer DC01 -BaselinePath D:\Baselines\WS2025 -BaselineName MS-WS2025

# Convert baseline or DISA STIG once into a catalog file that you keep and reuse (see "Keeping the benchmarks current")
New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs
Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath D:\Catalogs\STIG-WS2025.catalog.json -Profile STIG-WS2025

# Additionally read what the systems really have (secedit, auditpol, registry, services); elevated session, local admin and WinRM on each system
Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, STIG -ReadSystemState

# The same for a server of another domain, with an admin account
Invoke-GPOSecurityBenchmark -Domain child.corp.local -Server dc1.child.corp.local -Computer SRV07 -ReadSystemState -Credential (Get-Credential)

# As part of every documentation run
New-GPODocumentation -OutputPath D:\Docs -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1 `
    -BenchmarkTargetOu 'OU=Domain Controllers,DC=corp,DC=local', 'OU=Server,DC=corp,DC=local'
```

Without `-Computer` and `-TargetOu` the Domain Controllers OU is evaluated. A failing benchmark in `New-GPODocumentation`
only writes a warning; the documentation is never stopped.

## `-RunPath` or live: which one?

`-RunPath` rates a documentation run that already exists (its CSV files), so it needs no domain access. Without it the domain is queried live.

| | `-RunPath` (offline) | Live (default) |
| --- | --- | --- |
| Needs | The run folder only. No RSAT, no AD access, no rights on the servers | Read access to AD and the GPOs (RSAT); for `-ReadSystemState` also local admin and WinRM |
| Data | The state of the run, a fixed point in time | The state right now |
| Granularity | OUs only: a run does not list computers, so a GPO filtered to groups or with a WMI filter counts as *conditional* | Each computer on its own, with its security filtering (`-Computer`, `-Recurse`); WMI filters with `-EvaluateWmiFilter` |
| Real state of the system | No | With `-ReadSystemState` |
| Other domain | The run of that domain | `-Domain`, `-Server`, `-Credential` |

Use `-RunPath` when:

- you have no access to the customer's domain, only the delivered documentation (archived runs work as well),
- you want to rate the **same state again** with another profile, an imported baseline or a changed deviation register, without reading the domain again,
- you need a reproducible result for a given date (the run is the evidence; the manifest proves it was not changed, see [Automation](automation.md)),
- an OU as a whole is what you want to rate, for example every OU below `OU=Server`.

Use the live query when you need the result for one **specific server** (security filtering counts), WMI filters evaluated on the computer, or the real
state of the system. `New-GPODocumentation -Benchmark` rates while it documents and uses the data it has just read, so it needs no second pass.

```powershell
# Document without the benchmark (scheduled, for example monthly) ...
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso'

# ... and rate the newest run later, as often as you like, with other profiles or a deviation register (offline, domain not touched)
$run = Get-ChildItem D:\Docs\corp.local -Directory | Where-Object Name -match '^\d{8}-\d{6}$' | Sort-Object Name | Select-Object -Last 1
Invoke-GPOSecurityBenchmark -RunPath $run.FullName -Profile MS-Baseline, CIS-L1 -DeviationFile D:\Docs\deviations.csv
Invoke-GPOSecurityBenchmark -RunPath $run.FullName -Profile BSI -Language en -OutputPath D:\Reports\Contoso-BSI

# Customer delivered documentation only: the OU of the member servers and every OU below it
Invoke-GPOSecurityBenchmark -RunPath D:\Customers\Contoso\corp.local\20261209-080000 -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Profile CIS-L1

# One server exactly (live): its security filtering and the real state
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline -ReadSystemState
```

A run needs `EffectivePolicy.csv` and `LinkTargets.csv`; runs of old module versions without them are rejected with a message, create a new run then.

## Member servers: examples

There are three ways to say which servers are rated. You do not need an OU for the first one.

| You give | What is rated |
| --- | --- |
| `-Computer SRV01, SRV02` | The named servers. They are searched in the **whole domain** (all OUs) by name or DNS name. Security filtering of each server counts. |
| `-TargetOu 'OU=Server,...' -Recurse` | **All Windows servers** in the OU **and in all OUs below it**, each server on its own (found in AD, security filtering of each server counts). |
| `-TargetOu 'OU=Server,...'` | The OU **as a whole** (the GPOs that apply to the OU, one score for the OU). No servers are read; GPOs with a group or WMI filter count as conditional. |

The role is found automatically: a computer with the primary group of a domain controller is rated as `DomainController`, every
other computer and every OU except "Domain Controllers" as `MemberServer`. `-Role MemberServer` forces it; together with `-Recurse` it keeps only the
member servers (domain controllers below the OU are skipped). Client computers are not rated by `-Recurse`: only computers whose operating system starts with
"Windows Server". Checks that only make sense on a domain controller (for example the Kerberos policy or LDAP server signing) are not evaluated for member servers.

```powershell
# One member server against all profiles at once (one score per profile, one report)
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline, CIS-L1, CIS-L2, STIG, BSI

# Several named member servers, wherever they are in the domain
Invoke-GPOSecurityBenchmark -Computer SRV01, SRV02, SQL01 -Profile MS-Baseline, CIS-L1 -OutputPath D:\Reports\Server

# Every Windows server in the Server OU and in all OUs below it, each one rated on its own
Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Role MemberServer -Profile MS-Baseline, CIS-L1 -CustomerName 'Contoso'

# Several OUs at once, and named servers in addition
Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local', 'OU=Datacenter,DC=corp,DC=local' -Recurse -Computer SRV-EXTRA01 -Profile MS-Baseline

# Without touching the servers: rate the Server OU and every OU below it from an existing documentation run (offline).
# A run does not list computers, so each OU is a target of its own.
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Profile MS-Baseline, CIS-L1, STIG

# Against the official Microsoft baseline for member servers; the GPO name "Member Server" of the backups decides the role
Invoke-GPOSecurityBenchmark -Computer SRV01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022

# With the documented deviations of the customer (they count as met and are listed with the reason)
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile CIS-L1, CIS-L2 -DeviationFile .\Deviations.csv

# A server in another domain or forest, with an admin account
Invoke-GPOSecurityBenchmark -Domain child.corp.local -Credential (Get-Credential) -Computer SRV10 -Profile MS-Baseline

# Read the result in PowerShell: score and grade per profile
$result = Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline, CIS-L1, CIS-L2, STIG -Quiet
$result.Score | Format-Table Target, Role, Profile, Score, ScoreConfigured, Grade, Pass, Fail, NotConfigured
$result.Result | Where-Object Status -eq 'Fail' | Format-Table Profile, RuleId, Title, Severity
```

Which profile for which question:

| Question | Profile |
| --- | --- |
| What does the vendor recommend? Starting point for your own hardening | `MS-Baseline` |
| Practical additional hardening that rarely breaks anything | `CIS-L1` |
| Higher security requirements; test first, it can affect compatibility | `CIS-L2` (includes `CIS-L1`) |
| Comparison with very strict requirements | `STIG` |
| German requirements (SYS.1.2.3, APP.2.2) with a requirement view | `BSI` |

Without `-Profile` only `MS-Baseline` is rated. A score per profile is not comparable with another profile: each profile has its own
checks. Compare the profiles of one system with each other, or the same profile of several systems (`BenchmarkScores.csv` is made for
a pivot table in Excel: rows = `Target`, columns = `Profile`, values = `Score`).

`-Recurse` reads every server of the OUs and resolves its GPOs, so it takes longer in big OUs; the GPO settings themselves are read only once per GPO.
In a documentation run the same works with `-BenchmarkRecurse`, and in batch mode with the keys `benchmark`, `benchmarkProfile`, `benchmarkTargetOu` and
`benchmarkRecurse` (see [Batch operation](batch.md)):

```powershell
New-GPODocumentation -OutputPath D:\Docs -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1, BSI `
    -BenchmarkTargetOu 'OU=Server,DC=corp,DC=local' -BenchmarkRecurse
```

## Which data the benchmark tests against

The module ships **no original data** of Microsoft, DISA or CIS. Baselines and STIGs change several times a year (the DISA STIGs every quarter), so a copy in the module would be out of date soon, and the terms of use of some sources do not allow redistribution. What is built in is the module's own, small catalog; for results that stay close to the original you bring the current version and the module converts it.

| Profile | Data in the module | How exact | To test against the original instead |
| --- | --- | --- | --- |
| `MS-Baseline` | Own checks that follow Microsoft's public recommendations (starter set) | Approximation; the tags could not be verified from a public source | Download the baseline of your Windows Server version, then `-BaselinePath` or `New-GPOBenchmarkCatalog -BaselinePath` |
| `CIS-L1`, `CIS-L2` | Own wording of the public CIS recommendations, no CIS ids; cross-checked against the public CIS Windows Server 2022 v5.1.1 L1 DC list | Approximation | CIS Build Kit (SecureSuite members) as a baseline, or an own catalog; CIS-CAT for binding evidence |
| `STIG` | Own wording; values cross-checked against the DISA Windows Server 2022 STIG V2R11 | Approximation | `New-GPOBenchmarkCatalog -StigPath` with the current, free STIG ZIP of your version. About 60 to 65 percent of the rules of the Windows Server 2016, 2019, 2022 and 2025 STIGs are converted; the rest are manual checks (listed in the `*.catalog.skipped.csv`, semicolon separated like the other CSV files) |
| `BSI` | Own reading of what a requirement means as a Group Policy setting | Own reading | An own catalog |
| Name of an imported baseline or of an own catalog | Exactly the files you point to | Exact for everything that can be tested with Group Policy | |

So you choose per run: the built-in profiles for a quick technical pre-check, or a catalog that you made from the current baseline or STIG of the Windows Server version in use (`-CatalogPath`, or `-BaselinePath`). Both can be rated in one run and side by side. Details and the workflow to renew a catalog: [Keeping the benchmarks current](#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs).

## Profiles and sources

| Profile | Origin | Character |
| --- | --- | --- |
| `MS-Baseline` (default) | Microsoft security baselines (Security Compliance Toolkit); the built-in catalog is a curated starter set, the authoritative values come with `-BaselinePath` | Microsoft's own recommendation per Windows Server version |
| `CIS-L1` | CIS Benchmarks (Center for Internet Security), Level 1 | Basic hardening with low risk for operations, suitable for almost every system |
| `CIS-L2` | CIS Benchmarks, Level 2 (contains Level 1) | For high protection needs; stricter, can restrict functions or compatibility |
| `STIG` | DISA STIG (US Department of Defense), free and public, rules with severity CAT I to III | Mandatory for US agencies; stricter than CIS in some places, for example lockout after at most 3 attempts |
| `BSI` | BSI IT-Grundschutz Compendium: building blocks SYS.1.2.3 Windows Server and APP.2.2 Active Directory Domain Services | Mostly process and concept requirements; GPO checks plus a requirement view (see below) |
| name of an imported baseline | `-BaselinePath`: GPO backups of a baseline | **Every** computer setting of the backups becomes a check that expects exactly the baseline value |

The built-in catalog is the module's own wording, not a copy of CIS or STIG (no rule ids). For binding evidence use CIS-CAT or the DISA tools.

`-Profile` (and `-BenchmarkProfile`) take several profiles separated by commas, for example `-Profile MS-Baseline, CIS-L1, BSI`; each profile gets its own score. The shell
completes the names with the Tab key (also after a comma). Profiles of your own catalogs (`-CatalogPath`) and the name of an imported baseline can be typed as well.

The Microsoft baseline is the recommended reference because it is authoritative and per operating system: download the
baseline of your Windows Server version from the Microsoft Security Compliance Toolkit, extract it and point `-BaselinePath` to the
folder with the GPO backups. The GPO name decides the role: "Domain Controller" applies to domain controllers, "Member Server"
to member servers, "Domain Security" (account policies) and all other baseline GPOs to both. An imported baseline expects the exact
value, so it is stricter than a CIS rule such as "at least 14". The baselines are not shipped with the module.

## Keeping the benchmarks current: baselines, STIGs and own catalogs

The evaluation itself is the same for every Windows Server version, but **what a benchmark demands is not**: a Windows Server 2022 baseline does not know settings
that are new in 2025 and expects settings that 2025 changed or removed. Rated against 2025 servers it produces wrong `Fail` and `NotConfigured` results. Rate each
server generation with the baseline of its own version, and update when the vendor publishes a new one. The built-in catalog is a version independent starter
set (cross-checked against the Windows Server 2022 lists); it does not replace the baseline of your version.

### What to download

| Source | What you need | Where | Use it with |
| --- | --- | --- | --- |
| Microsoft security baseline | The ZIP "Windows Server *version* Security Baseline", extracted. It contains the GPO backups (the module finds them by their `gpreport.xml`, normally in a `GPOs` folder) | Microsoft Security Compliance Toolkit (Microsoft Download Center, free). Check the page for the baseline of your Windows Server version | `-BaselinePath`, or `New-GPOBenchmarkCatalog -BaselinePath` |
| DISA STIG | The ZIP "Microsoft Windows Server *version* STIG". It contains the XCCDF file (`*_Manual-xccdf.xml`); the ZIP can be used as it is | public.cyber.mil/stigs/downloads (free, public). A new Windows version often gets its STIG only some time after the release | `New-GPOBenchmarkCatalog -StigPath` |
| CIS Benchmark | The benchmark document of your version (PDF), free after registration for non-commercial use; the CIS terms of use apply. Members of CIS SecureSuite also get the **Build Kits** with GPO backups | cisecurity.org | The built-in `CIS-L1` / `CIS-L2` are the module's own wording of the public recommendations, not the CIS data. A Build Kit (GPO backups) can be used like a Microsoft baseline (`-BaselinePath`, `New-GPOBenchmarkCatalog -BaselinePath`, one folder per level); this was not tested with a real Build Kit. The PDF cannot be converted: add values to an [own catalog](#own-catalogs); use CIS-CAT for binding evidence |
| BSI IT-Grundschutz | The Kompendium | bsi.bund.de | The `BSI` profile is the module's own reading; change it in an own catalog |

### `-BaselinePath` directly, or a catalog?

| | `-BaselinePath` with `-BaselineName` | `-CatalogPath` with a file from `New-GPOBenchmarkCatalog` |
| --- | --- | --- |
| Best for | A quick look, a one-off rating, the extracted baseline is at hand | Routine and scheduled runs, teams, customers, anything that must be reproducible |
| What you keep | The downloaded folder (the baseline is converted again in every run) | One small JSON file that you can review, put under version control and hand over without the ZIP |
| Sources | Microsoft baseline GPO backups only | Microsoft baseline **and DISA STIG** (an XCCDF file is not a GPO backup, so it always needs the conversion) |
| Adjust | No | Yes: change severity, remove settings that do not apply, add own checks, combine several files |
| Maintenance | None; the profile is exactly the folder you point to | You decide when to convert a new version (see below) |
| Where it works | `Invoke-GPOSecurityBenchmark`, `New-GPODocumentation -Benchmark`, batch (`baselinePath`) | The same: `-CatalogPath` / batch `catalogPath` |

`-BaselineName` only names the profile of a `-BaselinePath` baseline (default: the folder name). A catalog has its profile name from `-Name` of `New-GPOBenchmarkCatalog`; use that name with `-Profile`.

### Create a catalog

```powershell
# Microsoft baseline of Windows Server 2025 -> D:\Catalogs\MS-WS2025.catalog.json
New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs

# DISA STIG of Windows Server 2025 (the downloaded ZIP as it is) -> STIG-WS2025.catalog.json plus STIG-WS2025.catalog.skipped.csv
New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs

# Use them: offline against a documentation run, or live
$run = 'D:\Docs\corp.local\20261209-080000'
Invoke-GPOSecurityBenchmark -RunPath $run -CatalogPath D:\Catalogs\MS-WS2025.catalog.json, D:\Catalogs\STIG-WS2025.catalog.json -Profile MS-WS2025, STIG-WS2025

# Keep the built-in profiles (CIS-L1, BSI, ...) next to your own: the built-in catalogs are the Benchmarks folder of the module
$builtIn = Join-Path (Get-Module GPODocumentation).ModuleBase 'Benchmarks'
Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath $builtIn, D:\Catalogs\MS-WS2025.catalog.json -Profile CIS-L1, MS-WS2025
```

#### Worked example: Windows Server 2025, STIG and Microsoft baseline

1. **Download the STIG.** From the DISA STIG library (cyber.mil/stigs/downloads) the ZIP "Microsoft Windows Server 2025 STIG", for example `U_MS_Windows_Server_2025_V1R4_STIG.zip`. Leave it as it is.
2. **Download the Microsoft baseline.** From the Microsoft Security Compliance Toolkit the baseline of your Windows Server version, and extract the ZIP, for example to `D:\Baselines\WS2025`. The GPO backups (folders with a `gpreport.xml`) are below it, normally in `GPOs`.
3. **Convert both** (once, and again after each new release):

   ```powershell
   New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_V1R4_STIG.zip -Name STIG-WS2025-V1R4 -OutputPath D:\Catalogs
   New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs
   ```

   ```text
   Name        : STIG-WS2025-V1R4
   Path        : D:\Catalogs\STIG-WS2025-V1R4.catalog.json
   Source      : Stig
   Rules       : 174
   Skipped     : 117
   SkippedPath : D:\Catalogs\STIG-WS2025-V1R4.catalog.skipped.csv
   ```

   The numbers are those of the STIG V1R4 at the time of writing; they change with every release. The rules that are not converted are manual checks. See what they are:

   ```powershell
   Import-Csv D:\Catalogs\STIG-WS2025-V1R4.catalog.skipped.csv -Delimiter ';' | Group-Object Reason | Sort-Object Count -Descending | Format-Table Count, Name -AutoSize
   ```

4. **Use them.** Rate a documentation run offline against both and look at the scores and the failed checks:

   ```powershell
   $run = 'D:\Docs\corp.local\20261209-080000'
   $result = Invoke-GPOSecurityBenchmark -RunPath $run -CatalogPath D:\Catalogs\STIG-WS2025-V1R4.catalog.json, D:\Catalogs\MS-WS2025.catalog.json -Profile STIG-WS2025-V1R4, MS-WS2025 -OutputPath D:\Reports\WS2025
   $result.Score | Format-Table Target, Role, Profile, Score, Grade, Pass, Fail, NotConfigured
   $result.Result | Where-Object { $_.Status -eq 'Fail' -and $_.Severity -eq 'High' } | Format-Table Profile, RuleId, Title
   ```

   The report `D:\Reports\WS2025\SecurityBenchmark.html` shows one score per system and profile, with the STIG ID (`WN25-...`) as the id of each check.
5. **Make it routine.** Put the catalog paths and profile names into the batch file (`catalogPath`, `benchmarkProfile`) or into `New-GPODocumentation -Benchmark -CatalogPath ... -BenchmarkProfile ...`.

The same steps as a script with parameters, including the offline rating of a run: [Examples/New-BenchmarkCatalogs.sample.ps1](../Examples/New-BenchmarkCatalogs.sample.ps1).

```powershell
.\Examples\New-BenchmarkCatalogs.sample.ps1 -StigZip D:\Downloads\U_MS_Windows_Server_2025_V1R4_STIG.zip -StigName STIG-WS2025-V1R4 `
    -BaselineFolder D:\Baselines\WS2025 -CatalogFolder D:\Catalogs -RunPath D:\Docs\corp.local\20261209-080000
```

`-CatalogPath` **replaces** the built-in catalog, so name the profile of your catalog with `-Profile` (the default `MS-Baseline` only exists in the built-in one) and add the `Benchmarks`
folder as above when you also want CIS-L1, CIS-L2, STIG or BSI. In a documentation run use `New-GPODocumentation -Benchmark -CatalogPath ... -BenchmarkProfile MS-WS2025`;
in a batch file `"catalogPath": [ "D:\\Catalogs\\MS-WS2025.catalog.json" ]` together with `"benchmarkProfile": [ "MS-WS2025" ]` (see [Batch operation](batch.md)).

What the conversion does:

- **Baseline:** every computer setting that can be tested (registry values, account policy, user rights, audit policy, services) becomes a check that expects exactly the value of the baseline. The GPO name decides the role ("Domain Controller", "Member Server", "Domain Security"; all others apply to both). The result is the same as `-BaselinePath`, just saved.
- **STIG:** registry values (`HKLM`), advanced audit policy (subcategory and Success/Failure), user rights ("only the following groups" and "no one") and account policy limits (password length, history, age, lockout) become checks. CAT I, II and III become High, Medium and Low. The role follows the rule title (domain controllers / member servers; a rule without one applies to both). The Id is the STIG ID (for example `WN25-SO-000010`), the Reference holds the V- and SV- numbers, the Remediation the first part of DISA's fix text.
- **Not converted:** everything Group Policy cannot test (file permissions, installed features, local accounts, manual checks, user settings). `*.catalog.skipped.csv` lists each of them with the STIG ID, severity, title and the reason, so you know what stays a manual check. A STIG covers more than Group Policy: expect a part of the rules in that list.
- The conversion never replaces a file without `-Force`, writes nothing when no check could be created, and supports `-WhatIf`. The STIG is read without resolving external entities; a ZIP is unpacked to a temporary folder that is removed again.

The catalogs are plain JSON; the format is described under [Own catalogs](#own-catalogs). A STIG or baseline check is a technical pre-check derived from the published text. For binding evidence use the tools of the publisher (SCAP, `Evaluate-STIG`, CIS-CAT).

### Load a new baseline or STIG version

1. Download the new release (Security Compliance Toolkit or public.cyber.mil) and extract the baseline.
2. Convert it to a catalog with a name that carries the version, for example `-Name MS-WS2025-v2`. Keep the old file.
3. Rate the **same** documentation run against old and new, to see what the new version changes before you switch (offline, the domain is not touched):

   ```powershell
   Invoke-GPOSecurityBenchmark -RunPath $run -Profile MS-WS2025-v1, MS-WS2025-v2 `
       -CatalogPath D:\Catalogs\MS-WS2025-v1.catalog.json, D:\Catalogs\MS-WS2025-v2.catalog.json
   ```

4. Switch your scheduled runs or batch file to the new catalog and profile, and keep both files in version control.
5. Deviation register: entries refer to the check Id. Ids of a baseline catalog contain the profile name (`MS-WS2025-v2:...`), so an entry written for `MS-WS2025-v1` does not match the new profile. If your deviations must carry over without editing, convert the new version with the **same** `-Name` and `-Force` (you lose the side by side comparison); STIG Ids (`WN25-...`) usually stay the same between releases for rules that stay.

Do not edit a generated file: the next conversion with `-Force` replaces it. Put exceptions into the [deviation register](#deviation-register) and own additions into a separate catalog file that you pass together with the generated one.

### Customer baseline from the effective policy of your GPOs

A customer usually applies several GPOs to its servers: first a Microsoft baseline, then its own GPOs that improve or override single settings. What counts is the result **after precedence**.
`New-GPOBenchmarkCatalog -RunPath` makes exactly that result a catalog, the customer's own baseline, against which the systems can be tested live.

**What you need:** a documentation run of the domain (`New-GPODocumentation`, `-SkipBackup` is fine). It holds the GPOs, their links and their settings; nothing else is downloaded.

```powershell
# 1. Document the domain (once; again after the customer changed GPOs)
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso' -SkipBackup
$run = 'D:\Docs\corp.local\20261209-080000'

# 2. Effective policy of the Domain Controllers OU -> customer baseline (member servers: -TargetOu 'OU=Server,DC=corp,DC=local')
New-GPOBenchmarkCatalog -RunPath $run -Name CUST-DC -OutputPath D:\Catalogs
```

```text
Name        : CUST-DC
Path        : D:\Catalogs\CUST-DC.catalog.json
Source      : Effective
Rules       : 312
Skipped     : 0
SkippedPath :
Conditional : 4
```

*(Example values.)* `Rules` is the number of checks, `Conditional` how many of them come from a GPO with security filtering or a WMI filter (see below).

```powershell
# 3. Test the domain controllers live against the customer baseline, including the real state of each system
Invoke-GPOSecurityBenchmark -Computer DC01, DC02 -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC -ReadSystemState

# 4. Later: rate a newer run offline against the same baseline; every changed setting is a deviation (policy drift)
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20270105-080000 -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC
```

How the conversion works:

- The GPOs of the OU are resolved in **precedence order** like in the benchmark itself (links, Enforced, Block Inheritance, a disabled computer configuration). For every testable computer setting (registry values, account policy, security options, user rights, audit policy, services) the winning value becomes a check that expects exactly that value; for user rights exactly those members.
- The **reference** of a check names the winning GPO and the GPOs it overrides, for example `GPO "Customer Hardening"; overrides: MS Baseline DC`. So you see what the customer changed on purpose compared with the baseline below it. The example script lists these overrides.
- A setting that only comes from a GPO with security filtering or a WMI filter is **conditional**: the OU model cannot know which computers get it. It stays in the catalog and is marked in the reference. With `-ExcludeConditional` such settings are left out.
- For a **domain controller** the account policy (password, lockout, Kerberos) only counts from GPOs linked at the domain, as in the rest of the benchmark. The role comes from the OU (Domain Controllers OU: domain controller, otherwise member server) or from `-Role`.
- Only the **computer configuration** is used. The result is a model from the links of the OU, not the RSoP of one computer: local policies and settings that Group Policy sets without a testable value are not part of it. For one specific computer, convert an OU that contains only comparable computers, or test live with `-ReadSystemState`: it reads what the system really has.
- The catalog is not edited by hand: when the customer changes GPOs, document again and convert again with a new name (for example `CUST-DC-2027Q1`). Rating a newer run against the older baseline shows what changed.

A run rated against its own customer baseline passes every check (tested on real runs). Deviations only appear when systems or a later policy differ. The same steps as a script, including the list of overrides and the live test: [Examples/New-CustomerBaselineCatalog.sample.ps1](../Examples/New-CustomerBaselineCatalog.sample.ps1).

```powershell
.\Examples\New-CustomerBaselineCatalog.sample.ps1 -RunPath $run -Name CUST-DC -CatalogFolder D:\Catalogs -Computer DC01, DC02 -ReadSystemState
```

#### Walkthrough in a test environment: export the GPOs of the domain controllers, then test the real state against them

Run this in an elevated PowerShell session on a domain controller or a management server with RSAT, as a Domain Admin (the account must be local administrator on the systems that are read, and WinRM must be reachable).

```powershell
Import-Module GPODocumentation

# 1. Export: document the GPOs (settings, links, precedence). Nothing is changed in the domain.
New-GPODocumentation -OutputPath C:\GPODoc -CustomerName 'Lab' -SkipBackup
$run = (Get-ChildItem C:\GPODoc\*\* -Directory | Sort-Object Name | Select-Object -Last 1).FullName

# 2. Catalog: the result of all GPOs of the Domain Controllers OU after precedence becomes the lab baseline
$catalog = New-GPOBenchmarkCatalog -RunPath $run -Name LAB-DC -OutputPath C:\Catalogs
$catalog | Format-List Name, Rules, Conditional, Path

# 3. Test the real state: both views of every domain controller are compared with the catalog
$result = Invoke-GPOSecurityBenchmark -Computer DC01, DC02 -CatalogPath $catalog.Path -Profile LAB-DC -ReadSystemState -OutputPath C:\Benchmark\before
```

Read the result in `C:\Benchmark\before\SecurityBenchmark.html` or in `BenchmarkResults.csv` (columns `Status`, `SystemStatus`, `Consistency`). In a healthy lab nearly everything is `Confirmed`: the GPOs set the value and the system has it. Because the catalog is made from the same GPOs, the GPO side is met by construction; what is tested here is the **real state**.

To see the test work, change a setting on one domain controller on purpose and run step 3 again into another folder:

```powershell
# Example: make the system differ from the GPO (undo it afterwards, or let gpupdate /force restore it)
Invoke-Command -ComputerName DC01 -ScriptBlock {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name LmCompatibilityLevel -Value 1
}
Invoke-GPOSecurityBenchmark -Computer DC01 -CatalogPath $catalog.Path -Profile LAB-DC -ReadSystemState -OutputPath C:\Benchmark\after
```

The check for that value now shows `Consistency` = `Drift` (GPO met, system not), and the `Drift` count and the system score change in the console summary. The `Drift` rows are the findings: GPO not applied yet, overridden locally or not replicated.

After the customer or you changed GPOs, run steps 1 and 2 again with a new name (`LAB-DC-2`) and rate the new run offline against the old catalog to see which settings of the policy changed (see step 4 above).

#### Use cases: changes over time and one domain against another

**Changes over time.** Keep the catalog of the agreed state (for example `CUST-DC-2026Q4`) in version control. Every quarter, or after a change of the customer, document the domain again and rate the new run against it:

```powershell
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20270105-080000 -CatalogPath D:\Catalogs\CUST-DC-2026Q4.catalog.json -Profile CUST-DC-2026Q4
```

Every `Fail` is a setting whose effective value changed since the baseline, `NotConfigured` a setting that is no longer set by any GPO. The check shows the expected and the current value and names the GPO that set the expected one. If the change was wanted, make a new catalog with a new name; the old one stays as the record.

**One domain against another** (for example production against test, or two sites of a customer that should be hardened the same way). Make the catalog from domain A and rate domain B against it; both work offline from a run and live:

```powershell
New-GPOBenchmarkCatalog -RunPath $runA -Name CORP-A -OutputPath D:\Catalogs

# Offline, from a documentation run of domain B
Invoke-GPOSecurityBenchmark -RunPath $runB -CatalogPath D:\Catalogs\CORP-A.catalog.json -Profile CORP-A

# Live, optionally with the real state of the domain controllers of domain B
Invoke-GPOSecurityBenchmark -Domain b.corp.local -Server dc1.b.corp.local -Credential (Get-Credential) -CatalogPath D:\Catalogs\CORP-A.catalog.json -Profile CORP-A
```

The result lists every setting of A that B sets differently (`Fail`) or not at all (`NotConfigured`). The comparison is one-way: settings that only B has are not listed; for those, make a catalog from B and rate A against it. Built-in domain groups in user rights (Domain Admins, Enterprise Admins and so on) are matched by their RID, so they count as equal in both domains. A group of the customer, such as `Tier0-Admins`, has a domain-specific SID and therefore appears as a difference.

## How a system is evaluated

1. **Effective policy:** the GPOs that apply to the system are resolved like in [Effective policy](effective-policy.md): links,
   Enforced, Block Inheritance, **security filtering of the computer** (with nested groups), a disabled computer configuration and,
   with `-EvaluateWmiFilter`, WMI filters. For an OU target (`-TargetOu`, or `-RunPath`) the computers are not known, so a GPO filtered to
   groups or with a WMI filter counts as *conditional* and is marked in the report.
2. **Precedence:** the first GPO in precedence order that sets a setting wins; the overridden GPOs are listed in the report.
3. **Domain controllers:** account policies (password and lockout policy, Kerberos) count only when set in a GPO linked at the
   **domain**. If the value is only set in a GPO of the Domain Controllers OU, the check is "not configured" and says why.
4. **Role:** each check applies to domain controllers, member servers or both. A check of the other role is not evaluated.

What is tested: registry values (registry.pol and security options), account and Kerberos policy, user rights (with the member SIDs),
advanced audit policy (by subcategory GUID, independent of the GPMC language) and the start mode of system services. Administrative
template settings are matched by their registry value, so the display language does not matter either.

## Status and score

| Status | Meaning |
| --- | --- |
| `Pass` | A GPO sets the value as expected |
| `Fail` | A GPO sets the value, but not as expected |
| `NotConfigured` | No applying GPO sets the value |
| `Accepted` | "Justified deviation" (shown in German as "Begründete Abweichung"): the check would be `Fail` or `NotConfigured`, but the customer decided so on purpose and documented it in the deviation register (`-DeviationFile`, see below), for example because an application does not tolerate the desired value. Counts as met; the justification and approver appear in the report. An expired entry no longer counts |

The report explains every status in the section "So lesen Sie diesen Bericht" and in tooltips on the status badges and filter buttons.

Each check has a severity (High 3, Medium 2, Low 1). **Score** is the weighted share of `Pass` and `Accepted` of all checks
(`NotConfigured` counts against it). **ScoreConfigured** leaves the `NotConfigured` checks out and measures only what the GPOs configure.
Grade: A from 90, B from 75, C from 60, D from 40, otherwise E.

## Deviation register

Customers build their own hardening on a baseline and deviate on purpose. Document it in a CSV (see
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv)) and pass it with `-DeviationFile`:

| Column | Meaning |
| --- | --- |
| `RuleId` | Id of the check (column `RuleId` of `BenchmarkResults.csv`) |
| `Reason` | Justification (required) |
| `Target` | Computer or OU name; `*` or empty = all |
| `Profile` | Profile; `*` or empty = all |
| `ApprovedBy` | Optional approver |
| `ExpiresOn` | Optional date; an expired deviation no longer counts and the report says so |

## Output

![Security benchmark report with pinned filter bar, overview matrix, scorecards and details](images/benchmark-report.png)

| File | Content |
| --- | --- |
| `SecurityBenchmark.html` | Own layout with search field and status/severity filters: overview matrix, scorecards, categories, deviations with desired and actual value, effective GPO and recommendation, methodology |
| `BenchmarkResults.csv` | One row per system, profile and check |
| `BenchmarkScores.csv` | One row per system, profile and category (and `(All)`) |
| `BenchmarkRules.csv` | The checks that were evaluated (id, profile, operator, desired value, setting) |
| `BenchmarkBsi.csv` | Only with profile `BSI`: one row per system and BSI requirement with status (see below) |

The CSV files use a semicolon and UTF-8 with BOM, so Excel opens them directly. `BenchmarkResults.csv` is built for pivot tables:
`Domain`, `Generated`, `Target`, `TargetType`, `Role`, `Profile`, `RuleId`, `Category`, `Title`, `Severity`, `Weight` (number),
`Status`, `Compliant` (1 = `Pass` or `Accepted`, otherwise 0), `Expected`, `Actual`, `SourceGpo`, `OverriddenGpo`, `Conditional`,
`Reference`, `DeviationReason`, `Note`, `Setting`, `Remediation`, `Origin`. Examples: rows = `Category`, columns = `Status`, values =
count of `RuleId`; or rows = `Target`, columns = `Profile`, values = average of `Compliant`. Score columns in `BenchmarkScores.csv`
use the decimal separator of the machine that wrote the file.

In a documentation run the files are written into the run folder, `index.html` links the report and `Summary.json` has a `Benchmark` section. At the end of the run (without `-Quiet`) the console shows the table "Security benchmark" with the score and grade per system and profile. A failing benchmark never stops the documentation: the console then shows `[WARN] The benchmark was requested but not produced` with the reason, `Summary.json` has `BenchmarkError` instead of `Benchmark`, and the result object has `BenchmarkError` (it is empty when the benchmark ran).

The search field and the status and severity buttons of the report sit in a bar at the top of the page that stays pinned while you scroll; the table headers stick directly below it. With several profiles or systems the bar also has "Profil" and "System" buttons; the status numbers then count only the selected profile or system (without a selection they add up all profiles and systems, so the same check is counted once per profile). Example: click `Deviation` and type `smb` to see only the failed SMB checks; the bars of the categories follow the filter.

## BSI IT-Grundschutz view

`-Profile BSI` (alone or together with other profiles) adds a requirement view. The building blocks **SYS.1.2.3 Windows Server** and
**APP.2.2 Active Directory Domain Services** consist mostly of process and concept requirements (MUSS, SOLLTE) without setting values.
The module therefore does not "check IT-Grundschutz": it lists every requirement of the two building blocks (id and level B basis, S standard, H increased
protection, taken from the IT-Grundschutz-Kompendium) and rates the part that a Group Policy can show. The report explains the ids: **SYS** and **APP** are the layers
(IT systems, applications), the numbers name the building block, **A3** is requirement 3 of it (SYS.1.2.3.A3). A legend lists both building blocks with layer and subject,
and the requirements are grouped per building block.

| Status | Meaning |
| --- | --- |
| `Met` | Requirement with fully checkable content (for example telemetry level 0): all checks met |
| `TechnicallyMet` | All GPO checks of the requirement are met, the rest (concept, process, AD data) has to be shown otherwise |
| `Deviation` | A check failed (justified deviations count as met) |
| `NotConfigured` | A checked setting is not configured by a GPO |
| `Manual` | Cannot be rated from GPOs (for example Server Core installation, trusts, Protected Users, backup, tier model); this is **not** a deviation |

Examples of what is checked: telemetry level 0 and blocking of Microsoft accounts (SYS.1.2.3.A3, A1), Remote Desktop with NLA, encryption, credential
protection, authorized groups and redirections (A6), PowerShell logging and execution policy (A7), the secure channel (APP.2.2.A8), LM/NTLMv1, SMB signing,
SMBv1, anonymous access, LDAP signing and channel binding and Kerberos AES (A9), Guest account (A16), logon restrictions of Domain/Enterprise/Schema Admins on member
servers (A17) and the right to add computers (A18). The report shows the table per system; `BenchmarkBsi.csv` has one row per system and requirement
(`Requirement`, `Block`, `Level`, `Mode`, `Status`, `Checks`, `Pass`, `Fail`, `NotConfigured`, `Hint`). The requirement list is `Benchmarks\BSI.requirements.json`, the
checks are `Benchmarks\BSI.catalog.json` (the `Reference` of a check is its requirement id).

## Reading the system state

The GPO view is a model. `-ReadSystemState` additionally asks each computer what it really has, from the view of the system itself:

```powershell
# Run in an elevated session; the computer must be reachable by PowerShell remoting
Invoke-GPOSecurityBenchmark -Computer SRV01, DC01 -ReadSystemState

# With an admin account for the remote systems
Invoke-GPOSecurityBenchmark -Computer SRV01 -ReadSystemState -Credential (Get-Credential)
```

Per computer the module runs a read-only script (`Invoke-Command`; on the local computer directly) that reads:

- `secedit /export` (areas `SECURITYPOLICY` and `USER_RIGHTS`): password and lockout policy, security options, user rights assignment and, on domain controllers, the Kerberos policy;
- `auditpol /backup`: the advanced audit policy. The module uses the GUID of the subcategory and the numeric value, so it works the same on English, German and every other language of Windows;
- the registry values and services that the evaluated checks need.

The files are written to a temporary folder of the system and deleted afterwards. Nothing is changed on the system.

**Rights.** Both `secedit` and `auditpol` need **local administrator rights on every system that is read** (not elevated: `secedit` ends with 740, `auditpol` with 1314).
The account therefore has to be a local administrator there (on domain controllers: a Domain Admin or a delegated account with that right), and WinRM (TCP 5985/5986) must be reachable.
A system that cannot be read gets `SystemStatus` = `NotRead` with the reason in `SystemActual`; the other systems are still evaluated and a warning names the failed one.

Every check is evaluated a second time against the value of the system. The column `Consistency` compares both views:

| `Consistency` | GPO view | System view | Meaning |
| --- | --- | --- | --- |
| `Confirmed` | met | met | The GPO takes effect |
| `Drift` | met | not met | The GPO says yes, the system does not: the GPO does not take effect (not applied yet, overridden locally, replication, wrong scope) |
| `SystemBetter` | not met | met | No GPO sets it, but the default or a local setting is fine |
| `Gap` | not met | not met | Real gap |

New columns: `BenchmarkResults.csv` gets `SystemStatus`, `SystemActual` and `Consistency`; `BenchmarkScores.csv` gets `SystemScore`, `SystemGrade` and `Drift` (number of `Drift` checks).
The report adds the column "On the system", a legend row and a second score line; the console summary shows `System-Ist` (system score) and `Drift`.
Documented deviations also turn a failed system check into `Accepted`.

Limits: the value is a snapshot of the system at the time of the run. A member server only has its local account policy in `secedit`; domain account policy comes from the domain controller.
`-ReadSystemState` works only with computers (`-Computer` or `-Recurse`), not with `-RunPath` (an existing run has no system data), and is not yet part of `New-GPODocumentation -Benchmark` or batch mode.
It is a technical pre-check and not a certified audit.

## Several domains and batch mode

`New-GPODocumentation -Forest -Benchmark` rates every domain of the forest (the Domain Controllers OU of each domain unless you name targets).
`Invoke-GPODocumentationBatch` passes the benchmark settings from the JSON file (`benchmark`, `benchmarkProfile`, `benchmarkComputer`, `benchmarkTargetOu`, `baselinePath`,
`baselineName`, `deviationFile`, `evaluateWmiFilter`, `language`), see [Batch operation](batch.md).

## Report language

The benchmark report `SecurityBenchmark.html` is German by default. `-Language en` writes it completely in English: interface, legend, status names, method section and the BSI requirements (titles, hints, building blocks). The check titles of the catalogs are English anyway. The CSV files keep their column names and values; only the `Title` and `Hint` of `BenchmarkBsi.csv` follow the language.

- `Invoke-GPOSecurityBenchmark -Language en`
- `New-GPODocumentation -Benchmark -Language en`: one parameter for everything, the benchmark report follows it
- batch mode: `"language": "en"`

```powershell
Invoke-GPOSecurityBenchmark -RunPath .\GPODocumentation\corp.local\20261209-080000 -Profile MS-Baseline, BSI -Language en
```

## Offline run or live query

`Invoke-GPOSecurityBenchmark` has two parameter sets, so `Get-Help Invoke-GPOSecurityBenchmark` shows both syntaxes:

| Set | Parameters only in this set | Use |
| --- | --- | --- |
| `Run` | `-RunPath` | Rate an existing documentation run offline (OUs only) |
| `Live` (default) | `-Computer`, `-Domain`, `-Server`, `-Credential`, `-EvaluateWmiFilter`, `-ReadSystemState` | Query the domain and rate computers one by one |

The rest (`-TargetOu`, `-Recurse`, `-Role`, `-Profile`, `-BaselinePath`, `-BaselineName`, `-CatalogPath`, `-DeviationFile`, `-OutputPath`, `-CustomerName`, `-Language`,
`-Quiet`) works in both. Mixing the sets, for example `-RunPath` with `-Computer`, fails with "Parameter set cannot be resolved".

## Own catalogs

`-CatalogPath` loads your own JSON files instead of the built-in catalog. `New-GPOBenchmarkCatalog` writes this format from a baseline or a DISA STIG
(see [Keeping the benchmarks current](#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs)); you can also write a file by hand. The format is the one of
[Benchmarks/WindowsServer.catalog.json](../Benchmarks/WindowsServer.catalog.json):

```json
{
    "Name": "My hardening",
    "Rules": [
        {
            "Id": "MY-001", "Title": "SMB signing required", "Category": "SMB", "Severity": "High",
            "Roles": ["DomainController", "MemberServer"],
            "Match": { "Type": "Registry", "Key": "System\\CurrentControlSet\\Services\\LanmanServer\\Parameters", "ValueName": "RequireSecuritySignature" },
            "Expect": [ { "Profiles": ["Corp"], "Operator": "Equals", "Value": 1 } ]
        }
    ]
}
```

`Match.Type`: `Registry` (`Key`, `ValueName`, optional `Hive`), `Account` (`Name`, for example `MinimumPasswordLength`), `SysAccess`
(`Name`), `Right` (`Name`, for example `SeDebugPrivilege`), `Audit` (`Guid` of the subcategory) or `Service` (`Name`).
`Operator`: `Equals`, `NotEquals`, `AtLeast` (`AllowZero`), `AtMost` (`NotZero`), `Between` (`Min`, `Max`), `OneOf` (`Values`), `NotEmpty`,
`Empty`, `Contains` (`Values`), `MembersEmpty`, `MembersOnly` (`Allowed`), `MembersInclude` (`Required`), `MembersExclude` (`Forbidden`), `MembersExact` (`Allowed`) and
`AuditFlags` (`Success`, `Failure` or `SuccessAndFailure`). SID entries may start with `*` (`*-512` = Domain Admins of any domain).
An error in a catalog names the rule.

## Limits

- The curated catalog is a starter set; values follow the public recommendations but are not a copy of any benchmark. The `CIS-L1` and `STIG`
  tags were cross-checked against the public CIS Windows Server 2022 v5.1.1 L1 DC audit list and the DISA Windows Server 2022 STIG V2R11;
  the `MS-Baseline` tags could not be verified from a public source, so use `-BaselinePath` for an authoritative Microsoft comparison. Check the
  catalog against the benchmark version you need to answer to. IDs of CIS or STIG rules are deliberately not included.
- The built-in catalog is not tied to one Windows Server version and was cross-checked against the 2022 lists only. For a newer (or older) version use the baseline or
  STIG of that version, see [Keeping the benchmarks current](#keeping-the-benchmarks-current-baselines-stigs-and-own-catalogs).
- A catalog made from a STIG contains only what Group Policy can test (registry values, audit policy, user rights, account policy); the rest is in the `*.catalog.skipped.csv` and stays a manual check.
  CIS Benchmarks cannot be imported.
- The BSI checks are the module's own reading of what a requirement means as a Group Policy setting (the requirement ids and levels were checked against the
  IT-Grundschutz-Kompendium). Most BSI requirements are process and concept requirements and stay manual (see below); the BSI view is an evidence list, not
  an IT-Grundschutz check or certification.
- Site links are not modeled. Without `-ReadSystemState` the result is a model from Active Directory, not a measurement of the client (see [Effective policy](effective-policy.md)).
