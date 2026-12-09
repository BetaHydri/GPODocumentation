# Security benchmark: rate the hardening of domain controllers and member servers

English | [Deutsch](benchmark.de.md)

[Documentation index](README.md) > Security benchmark

`Invoke-GPOSecurityBenchmark` (and `New-GPODocumentation -Benchmark`) rates what the Group Policies **that really apply**
to domain controllers and member servers configure, against benchmark profiles. The result is a score and a grade per
system and profile, a report of its own (`SecurityBenchmark.html`) and flat CSV files for Excel and pivot tables.

> The built-in catalog is a **curated starter set** with the module's own wording. It is a technical pre-check, not a
> certified CIS, DISA STIG or BSI assessment. "Not configured" only means that no GPO sets the value; the operating system
> default or a local setting can still be secure. The real state of a system (registry, `secedit`, `auditpol`) is not read.

## Quick start

```powershell
# Offline: rate the Domain Controllers OU of an existing documentation run
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -Profile MS-Baseline, CIS-L1

# Live: rate computers one by one (security filtering of each computer is taken into account)
Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, CIS-L1, STIG

# Test against the official Microsoft baseline (GPO backups of the Security Compliance Toolkit)
Invoke-GPOSecurityBenchmark -Computer DC01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022

# As part of every documentation run
New-GPODocumentation -OutputPath D:\Docs -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1 `
    -BenchmarkTargetOu 'OU=Domain Controllers,DC=corp,DC=local', 'OU=Server,DC=corp,DC=local'
```

Without `-Computer` and `-TargetOu` the Domain Controllers OU is evaluated. A failing benchmark in `New-GPODocumentation`
only writes a warning; the documentation is never stopped.

## Profiles and sources

| Profile | Meaning |
| --- | --- |
| `MS-Baseline` (default) | Settings that the Microsoft security baseline for Windows Server recommends (curated catalog) |
| `CIS-L1`, `CIS-L2` | CIS Benchmark levels; Level 2 contains Level 1 |
| `STIG` | DISA STIG values (stricter than CIS in some places, for example lockout after at most 3 attempts) |
| name of an imported baseline | `-BaselinePath`: **every** computer setting of the baseline GPO backups becomes a check that expects exactly the baseline value |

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
| `Accepted` | `Fail` or `NotConfigured`, but a documented, justified deviation exists (counts as met) |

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

| File | Content |
| --- | --- |
| `SecurityBenchmark.html` | Own layout with search field and status/severity filters: overview matrix, scorecards, categories, deviations with desired and actual value, effective GPO and recommendation, methodology |
| `BenchmarkResults.csv` | One row per system, profile and check |
| `BenchmarkScores.csv` | One row per system, profile and category (and `(All)`) |
| `BenchmarkRules.csv` | The checks that were evaluated (id, profile, operator, desired value, setting) |

The CSV files use a semicolon and UTF-8 with BOM, so Excel opens them directly. `BenchmarkResults.csv` is built for pivot tables:
`Domain`, `Generated`, `Target`, `TargetType`, `Role`, `Profile`, `RuleId`, `Category`, `Title`, `Severity`, `Weight` (number),
`Status`, `Compliant` (1 = `Pass` or `Accepted`, otherwise 0), `Expected`, `Actual`, `SourceGpo`, `OverriddenGpo`, `Conditional`,
`Reference`, `DeviationReason`, `Note`, `Setting`, `Remediation`, `Origin`. Examples: rows = `Category`, columns = `Status`, values =
count of `RuleId`; or rows = `Target`, columns = `Profile`, values = average of `Compliant`. Score columns in `BenchmarkScores.csv`
use the decimal separator of the machine that wrote the file.

In a documentation run the files are written into the run folder, `index.html` links the report and `Summary.json` has a `Benchmark` section.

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
`Empty`, `Contains` (`Values`), `MembersEmpty`, `MembersOnly` (`Allowed`), `MembersInclude` (`Required`), `MembersExact` (`Allowed`) and
`AuditFlags` (`Success`, `Failure` or `SuccessAndFailure`). SID entries may start with `*` (`*-512` = Domain Admins of any domain).
An error in a catalog names the rule.

## Limits

- The curated catalog is a starter set; values follow the public recommendations but are not a copy of any benchmark. The `CIS-L1` and `STIG`
  tags were cross-checked against the public CIS Windows Server 2022 v5.1.1 L1 DC audit list and the DISA Windows Server 2022 STIG V2R11;
  the `MS-Baseline` tags could not be verified from a public source, so use `-BaselinePath` for an authoritative Microsoft comparison. Check the
  catalog against the benchmark version you need to answer to. IDs of CIS or STIG rules are deliberately not included.
- BSI IT-Grundschutz (SYS.1.2.3, APP.2.2) is requirement based and has no setting values; a mapping view is planned, not part of this release.
- Site links are not modeled. The result is a model from Active Directory, not a measurement of the client (see [Effective policy](effective-policy.md)).
- Batch mode (`Invoke-GPODocumentationBatch`) does not pass the benchmark parameters yet.
