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

# Test against the official Microsoft baseline (GPO backups of the Security Compliance Toolkit)
Invoke-GPOSecurityBenchmark -Computer DC01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022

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

In a documentation run the files are written into the run folder, `index.html` links the report and `Summary.json` has a `Benchmark` section.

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
`baselineName`, `deviationFile`, `evaluateWmiFilter`, `benchmarkLanguage`), see [Batch operation](batch.md).

## Report language

The benchmark report `SecurityBenchmark.html` is German by default. `-Language en` writes it completely in English: interface, legend, status names, method section and the BSI requirements (titles, hints, building blocks). The check titles of the catalogs are English anyway. The CSV files keep their column names and values; only the `Title` and `Hint` of `BenchmarkBsi.csv` follow the language.

- `Invoke-GPOSecurityBenchmark -Language en`
- `New-GPODocumentation -Benchmark -Language en`: one parameter for everything, the benchmark report follows it. `-BenchmarkLanguage` changes only the report if it should differ.
- batch mode: `"language": "en"` (and optionally `"benchmarkLanguage"`)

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

`-CatalogPath` loads your own JSON files instead of the built-in catalog. The format is the one of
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
- The BSI checks are the module's own reading of what a requirement means as a Group Policy setting (the requirement ids and levels were checked against the
  IT-Grundschutz-Kompendium). Most BSI requirements are process and concept requirements and stay manual (see below); the BSI view is an evidence list, not
  an IT-Grundschutz check or certification.
- Site links are not modeled. Without `-ReadSystemState` the result is a model from Active Directory, not a measurement of the client (see [Effective policy](effective-policy.md)).
