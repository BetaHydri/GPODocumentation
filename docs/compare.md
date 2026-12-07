# Comparing

English | [Deutsch](compare.de.md)

[Documentation index](README.md) > Comparing

Everything that compares: two assessments over time, two GPOs, GPOs from files, the applied GPOs of two servers,
and the search for GPOs without settings.

## Compare two GPOs and two servers

```powershell
# Compare two GPOs (HTML + CSV report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Compare the applied GPO settings of two servers
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

Both commands accept `-Credential` for another domain, see [Cross-forest](cross-forest.md). Without a domain
controller, use `Compare-GPOReportFile` (below).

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
| `Container` | new or removed OUs |
| `Inheritance` | Block Inheritance switched on or off |
| `Setting` | added, removed and changed settings (old and new value) of GPOs present in both runs |

Runs created by version 1.0.0 (without `GpoId` in `Settings.csv` and without `Containers.csv`) can be compared as
well. In that case settings are matched via the GPO name, and container changes are limited to Block Inheritance
of OUs that have links.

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
- `New-GPODocumentation` reports the same: finding `EmptyLinked` (linked and empty) or `Empty` (not actively
  linked) on the GPO page, in the new **Hinweise** table of `index.html` and in `Findings.csv`.

## See also

- [Registry values and comments](settings.md): what takes part in the comparisons
- [Security and hygiene checks](findings.md): the findings `EmptyLinked`, `Empty` and the others
- [Cross-forest](cross-forest.md): `-Credential` for the comparison commands
- [Notifications](notifications.md): send the result of a run to a ticket system
