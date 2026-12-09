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
        |-- Summary.json
        `-- Manifest.sha256
```

## Output of `New-GPODocumentation`

| Path | Content |
| --- | --- |
| `<OutputPath>\<domain>\<run>\index.html` | Scope of the run (forest, domain, DC, account), inventory, links and Link Order per domain/OU/site, effective precedence, change log |
| `<run>\GPOs\<name>.html` | One page per GPO following the documentation template |
| `<run>\Reports\` | Native `Get-GPOReport` HTML and XML per GPO |
| `<run>\AllGPOs.html` | Native report of all GPOs |
| `<run>\Backup\` | `Backup-GPO -All` (restore commands are printed on each GPO page) |
| `<run>\*.csv` | `Inventory`, `Links`, `LinkTargets`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<OutputPath>\<domain>\GPOMetadata.csv` | Manually maintained: owner, purpose, affected users/computers, side effects, test, approval |
| `<OutputPath>\<domain>\ChangeLog.csv` | Changes detected between runs (settings, links, status, WMI filter, inheritance) |
| `<OutputPath>\<domain>\State\` | Snapshots used for change detection |

A GPO page contains: general information, scope (OUs, domain, security filtering, WMI filter, enforced,
block inheritance), configuration by category (Windows settings, security settings, administrative
templates, software installation, scripts, folder redirection), purpose, impact, test and approval, change
log, and rollback.

## See also

- [Manually maintained fields](metadata.md) (`GPOMetadata.csv`)
- [Security and hygiene checks](findings.md) (`Findings.csv`, `Conflicts.csv`)
- [Registry values and comments](settings.md) (`RegistryValues.csv`)
- [Automation, integrity and housekeeping](automation.md) (`Summary.json`, `Manifest.sha256`, `-KeepRuns`)
- [Who changed a GPO?](change-origin.md) (`ChangeLog.csv`)
