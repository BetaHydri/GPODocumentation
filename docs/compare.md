# Comparing

English | [Deutsch](compare.de.md)

[Documentation index](README.md) > Comparing

Everything that compares: two assessments over time, two GPOs, GPOs from files, the GPOs that apply to two servers,
and the search for GPOs without settings.

| Command | Reads from | Runs where | Needs |
| --- | --- | --- | --- |
| `Compare-GPO` | two GPOs in one domain (domain controller) | on your admin host, queries the domain | read access to the GPOs |
| `Compare-GroupPolicySettings` | the GPOs that apply to two servers (remote RSoP), their settings from the domain controller | on your admin host, queries both servers remotely | local admin on both servers, read access to the GPOs, both servers in the same domain |
| `Compare-GPOReportFile` | report XML files or backup folders | on your admin host, offline | file access only |
| `Compare-GPODocumentation` | two run folders of `New-GPODocumentation` (CSV files) | on your admin host, offline | file access only |
| `Get-EmptyGPO` | all GPOs of a domain (domain controller) | on your admin host, queries the domain | read access to the GPOs |

## Compare two GPOs and two servers

```powershell
# Compare two GPOs (HTML + CSV report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Compare the GPO settings that apply to two servers
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

Both commands accept `-Credential` for another domain, see [Cross-forest](cross-forest.md). Without a domain
controller, use `Compare-GPOReportFile` (below).

### How `Compare-GroupPolicySettings` works

The command is run **once, on your admin host**. It does not run anything on SRV01 or SRV02 and does not look at
files on the servers.

1. For each server it asks which GPOs apply to the **computer configuration**: a remote Resultant Set of Policy
   (`Get-GPResultantSetOfPolicy -Computer`, WMI/DCOM). GPOs that are filtered out or denied are left out.
2. It then reads the **settings of those GPOs from the domain controller** (Active Directory and SYSVOL, including
   `registry.pol`) and compares the two sets.

Consequences:

- The result shows what the applied GPOs **currently define**, not what the server last processed. If a server has
  not refreshed its policy yet, or a GPO was edited after the last refresh, the server may still run the older state.
- The **user configuration** and **local policies** are not part of the comparison.
- Both servers must be in the **same domain**. `-DomainName`, `-Server` and `-Credential` apply to both servers. For
  two domains or forests, document each side and use `Compare-GPOReportFile` on the exported reports or backups.
- The account (`-Credential`, otherwise the current one) needs **local administrator rights on both servers**
  (remote RSoP) and read access to the GPOs. One credential is used for both servers.

## Compare two assessments (what changed?)

`Compare-GPODocumentation` compares two run folders of `New-GPODocumentation` and answers: *what changed from the
old assessment to the new one?* It reads only the CSV files of the runs, so it works offline, for example on
documentation archived from a customer.

```powershell
# The two most recent runs of a domain
Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Docs\customer.local\Comparisons

# Two specific runs
Compare-GPODocumentation -ReferencePath D:\Docs\customer.local\20261001-090000 `
    -DifferencePath D:\Docs\customer.local\20261207-153000 -OutputPath D:\Reports
```

The result (objects, plus `GPORunCompare_<old>_vs_<new>.html` and `.csv` with `-OutputPath`) contains:

| Area | Reported changes |
| --- | --- |
| `GPO` | added, removed, renamed (matched by GPO id), status, WMI filter, security filtering, owner, description |
| `Link` | added, removed, Link Order, enforced, enabled |
| `LinkTarget` | new or removed OUs or sites (GPOs can only be linked to the domain, OUs and sites) |
| `Inheritance` | Block Inheritance switched on or off |
| `Setting` | added, removed and changed settings (old and new value) of GPOs present in both runs |

Runs created by version 1.0.0 (without `GpoId` in `Settings.csv` and without `LinkTargets.csv`; before 1.12.0 this file
was called `Containers.csv` and is still read) can be compared as
well. In that case settings are matched via the GPO name, and changes of link targets are limited to Block Inheritance
of OUs that have links.

### Changes between runs and the language

The comparison reads data that does not depend on the language: `Inventory.csv`, `Links.csv`, `LinkTargets.csv`, `Settings.csv` (setting
names, values and the stored category names), the snapshots in `State\` and the type codes of `ChangeLog.csv`. A run written with `-Language en`
therefore compares cleanly with an earlier run in German: nothing is reported as changed just because the language differs (tests check this).

Only display texts follow the language: the labels of the result (`Link order` / `Link-Order`, the summary "n settings" / "n Einstellungen" of an added
or removed GPO) and the HTML report. All four comparison commands accept `-Language de|en` for their report; the default is `de`:

```powershell
Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Reports -Language en
Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -OutputPath D:\Reports -Language en
```

## Compare GPOs from files (offline, baselines)

`Compare-GPOReportFile` compares two GPOs without a domain, a domain controller or the GroupPolicy module. Each path is
a GPO report XML file (`Get-GPOReport -ReportType Xml`, or `<run>\Reports\*.xml`) or a GPO backup folder (`{GUID}` with
`gpreport.xml`, as written by `Backup-GPO`, by this tool in `<run>\Backup\` and in Microsoft security baselines).
Typical uses: GPO versus a Microsoft baseline, GPO versus an old backup, GPO of customer A versus customer B.

```powershell
Compare-GPOReportFile -ReferencePath '.\Baseline\GPOs\{GUID}' -DifferencePath '.\Backup\{GUID}' -OutputPath C:\Reports
```

Registry values (`registry.pol`) are included for backup folders, a bare XML file does not contain them
(`-SkipRegistryPol` leaves them out). The result, the console summary and the HTML/CSV report are the same as for
`Compare-GPO`.

## Find GPOs without settings

`Get-EmptyGPO` finds GPOs that do not contain a single configured setting. A **linked** empty GPO has no effect,
but still clutters the link order and is processed by every client, so it is a clean-up candidate.

```powershell
Get-EmptyGPO -LinkedOnly | Format-Table GpoName, LinkedTo
Get-EmptyGPO -Domain customer.local -Credential $cred | Export-Csv EmptyGpos.csv -NoTypeInformation
```

- A GPO is empty when neither the computer nor the user configuration holds a configured setting. A GPO whose
  sections are only *disabled* but still hold settings is not empty (it is reported as `AllSettingsDisabled`).
- Links on the domain, OUs and sites are considered; disabled links are marked `(disabled)` and do not count as
  active (`-LinkedOnly` needs at least one enabled link).
- A GPO whose report cannot be read is returned with `IsEmpty = $null` and `ReadError`, never as empty or fine.
- A GPO that shows no setting but has client-side extensions of a third party (for example Citrix) is skipped: its
  content is not visible in the report, so it is not called empty (finding `SettingsNotShown` in the documentation).
- `New-GPODocumentation` reports the same: finding `EmptyLinked` (linked and empty) or `Empty` (not actively
  linked) on the GPO page, in the new **Hinweise** table of `index.html` and in `Findings.csv`.

## See also

- [Registry values and comments](settings.md): what takes part in the comparisons
- [Security and hygiene checks](findings.md): the findings `EmptyLinked`, `Empty` and the others
- [Cross-forest](cross-forest.md): `-Credential` for the comparison commands
- [Notifications](notifications.md): send the result of a run to a ticket system
