# Output of `New-GPODocumentation`

English | [Deutsch](output.de.md)

[Documentation index](README.md) > Output

What `New-GPODocumentation` writes and where. Follow-up topics: [Comparing](compare.md), [Manual fields](metadata.md),
[Automation and integrity](automation.md).

## Folder layout

```text
<OutputPath>\
`-- <domain>\
    |-- GPOMetadata.csv        manually maintained fields
    |-- ChangeLog.csv          changes detected between runs
    |-- State\                 snapshots for change detection
    `-- <run>\                 for example 20261207-153000
        |-- index.html
        |-- AllGPOs.html
        |-- GPOs\<name>.html   one page per GPO
        |-- Reports\           native Get-GPOReport HTML and XML per GPO
        |-- Backup\            Backup-GPO -All
        |-- Inventory.csv, Links.csv, LinkTargets.csv, EffectivePolicy.csv
        |-- Settings.csv, RegistryValues.csv, Findings.csv, Conflicts.csv, Delegations.csv, Permissions.csv, WmiFilters.csv
        |-- SecurityBenchmark.html, BenchmarkResults.csv, BenchmarkScores.csv, BenchmarkRules.csv   only with -Benchmark
        |-- BenchmarkBsi.csv       only with -Benchmark and profile BSI
        |-- Summary.json
        `-- Manifest.sha256
```

## Output of `New-GPODocumentation`

The index page of a run (scope, inventory, notes, links per domain, OU and site, change log):

![Documentation index of a run](images/documentation-index.png)

| Path | Content |
| --- | --- |
| `<OutputPath>\<domain>\<run>\index.html` | Scope of the run (forest, domain, DC, account), inventory, links and Link Order per domain/OU/site, effective precedence, change log |
| `<run>\GPOs\<name>.html` | One page per GPO following the documentation template |
| `<run>\Reports\` | Native `Get-GPOReport` HTML and XML per GPO |
| `<run>\AllGPOs.html` | Native report of all GPOs |
| `<run>\Backup\` | `Backup-GPO -All` (restore commands are printed on each GPO page) |
| `<run>\*.csv` | `Inventory`, `Links`, `LinkTargets`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<run>\SecurityBenchmark.html`, `<run>\Benchmark*.csv` | Only with `-Benchmark`: score and report of the hardening and the flat CSV files (see [Security benchmark](benchmark.md)) |
| `<OutputPath>\<domain>\GPOMetadata.csv` | Manually maintained: owner, purpose, affected users/computers, side effects, test, approval |
| `<OutputPath>\<domain>\ChangeLog.csv` | Changes detected between runs (settings, links, status, WMI filter, inheritance) |
| `<OutputPath>\<domain>\State\` | Snapshots used for change detection |

A GPO page contains: general information, scope (OUs, domain, security filtering, WMI filter, enforced,
block inheritance), configuration by category (Windows settings, security settings, administrative
templates, software installation, scripts, folder redirection), purpose, impact, test and approval, change
log, and rollback.

![GPO page of the Default Domain Controllers Policy](images/gpo-page.png)

## Language of the generated pages

`New-GPODocumentation -Language en` writes everything in English, the default is `de` (German). `-Language` covers:

- the HTML pages: `index.html`, one page per GPO and the benchmark report `SecurityBenchmark.html`,
- the texts of the findings (`Findings.csv`, the **Findings** table of the index, notifications),
- the labels of the change log and the display names of the setting categories ("Security settings" instead of "Sicherheitseinstellungen").

In batch mode set `"language": "en"` ([Batch operation](batch.md)). `-BenchmarkLanguage` changes only the language of the benchmark report, for
example to keep the report German in an English documentation.

Not translated, so that the data stays comparable between runs: the column names and codes in the CSV files and `Summary.json`, the category names
stored in `Settings.csv`, the column names of `GPOMetadata.csv` (the file you maintain) and the console texts (always English).
What changed between two runs is found whatever the language of each run, see [Comparing](compare.md#changes-between-runs-and-the-language).
Keep one language per domain anyway, because the findings texts are stored in the language of the run.

## Input file of the benchmark: the deviation register

The module writes the benchmark files above, but it also reads one file that you maintain yourself: the **deviation register**, a CSV
with deliberate deviations from the benchmark. A check listed there counts as met and appears in the report as "justified deviation"
(German: "Begründete Abweichung") with the reason and the approver. The module never creates or overwrites this file; start from
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv).

```text
RuleId;Reason;Target;Profile;ApprovedBy;ExpiresOn
UR-014;Print operators need debug rights for the vendor tool;SRV01;*;J. Smith;2027-06-30
```

```powershell
# Documentation run with benchmark and deviation register
New-GPODocumentation -OutputPath D:\Docs -Benchmark -DeviationFile D:\Docs\deviations.csv

# Rate an existing run again with the register
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -DeviationFile D:\Docs\deviations.csv
```

In batch mode the key is `deviationFile` ([Batch operation](batch.md)). Columns and rules: [Deviation register](benchmark.md#deviation-register).

## See also

- [Manually maintained fields](metadata.md) (`GPOMetadata.csv`)
- [Security and hygiene checks](findings.md) (`Findings.csv`, `Conflicts.csv`)
- [Registry values and comments](settings.md) (`RegistryValues.csv`)
- [Automation, integrity and housekeeping](automation.md) (`Summary.json`, `Manifest.sha256`, `-KeepRuns`)
- [Who changed a GPO?](change-origin.md) (`ChangeLog.csv`)
- [Security benchmark](benchmark.md) (`SecurityBenchmark.html`, `Benchmark*.csv`, deviation register)
