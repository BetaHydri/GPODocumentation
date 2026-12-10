# Performance: what costs time, and what to run first

English | [Deutsch](performance.de.md)

[Documentation index](README.md) > Performance

Where a run spends its time and which switches skip the expensive steps. Related topics:
[Batch operation](batch.md) (the same switches per target), [Who changed a GPO?](change-origin.md).

## Performance: what costs time, and what to run first

Every run prints the duration of each step on the console (`[3/7] ... (12.4 s)`), and `Summary.json` contains
`Timings` (seconds per step) and `DurationSeconds`, so you can see where time goes in *your* forest. The ranking below
is derived from the number of remote calls and the amount of data per step, it is not a benchmark; typical for large
forests is that the reports and the backup dominate.

```mermaid
flowchart TD
    C1["1 Native reports, step 3<br/>usually the most expensive step<br/>skip with -SkipHtmlReports"]
    C2["2 Backup, step 4<br/>skip with -SkipBackup"]
    C3["3 SYSVOL scan, step 6<br/>skip with -SkipSysvolScan"]
    C4["4 Registry values, step 6<br/>skip with -SkipRegistryPol"]
    C5["5 Inventory, step 1<br/>no switch"]
    C6["6 Links, step 2<br/>-SkipSites skips the sites only"]
    C7["7 Change detection, pages, CSV, steps 5 and 7<br/>no switch"]
    C1 -->|"less costly"| C2
    C2 -->|"less costly"| C3
    C3 -->|"less costly"| C4
    C4 -->|"less costly"| C5
    C5 -->|"less costly"| C6
    C6 -->|"least costly"| C7
```

| Step | What happens | Cost driver | Switch |
| --- | --- | --- | --- |
| 3 Native reports | `Get-GPOReport -All` as HTML plus XML and HTML per GPO | (2 x GPOs) + 1 server-side report runs, usually the **most expensive** step | `-SkipHtmlReports` (keeps the XML, which is the basis of all settings) |
| 4 Backup | `Backup-GPO -All` copies every GPO incl. SYSVOL content | GPO size and number, disk and SMB I/O | `-SkipBackup` |
| 6 SYSVOL scan | recursive search for `cpassword` in the SYSVOL folder of every GPO | many small files over SMB, slow over WAN/VPN | `-SkipSysvolScan` |
| 6 Registry values | reads `registry.pol` of every GPO | 1-2 files per GPO, parallel on PowerShell 7 (`-ThrottleLimit`) | `-SkipRegistryPol` |
| 1 Inventory | `Get-GPO -All` and `Get-GPPermission` per GPO | 1 call per GPO | none |
| 2 Links | `Get-GPInheritance` per OU, plus the site links | 1 call per OU/site | `-SkipSites` (sites only) |
| 5, 7 Change detection, pages, CSV | local processing and file writes | number of settings, CPU and disk only | none |

With `-SkipHtmlReports` step 3 still runs, but only the XML export per GPO (one `Get-GPOReport` call each): the settings of every GPO are read from the XML, so it cannot be skipped. The console says "Exporting GPO report XML (HTML skipped ...)" and the step line ends with "XML reports, HTML skipped". What is saved are `AllGPOs.html` and one HTML report per GPO (half of the report calls). With `-Forest` the switch applies to every domain.

**Recommended order**

```mermaid
flowchart LR
    FAST["1 First run, documentation only<br/>-SkipBackup -SkipSysvolScan -SkipHtmlReports"]
    FULL["2 Complete run without skip switches<br/>at night or weekly"]
    TUNE["3 Run close to the DC<br/>PowerShell 7, no VPN, -Server for a near DC"]
    KEEP["4 -KeepRuns<br/>old runs with backup do not fill the disk"]
    FAST --> FULL
    FULL --> TUNE
    TUNE --> KEEP
```

1. **First run, documentation only:** `New-GPODocumentation -OutputPath D:\GPO-Dokumentation -SkipBackup -SkipSysvolScan -SkipHtmlReports`.
   This gives index, GPO pages, links, link order, settings, registry values, findings, conflicts and the change
   baseline without the slowest optional steps (backup, SYSVOL scan, native HTML reports; in a lab run the native
   reports took about 87 % of the time). The GPO pages then show "Backup vorhanden: Nein" and have no link to the
   native report.
2. **Then the complete run** (without the skip switches) when time is not an issue, for example at night or weekly:
   it adds the backup (needed for revision-proof rollback) and the `cpassword` security check.
3. Run the tool on a domain controller or a server in the same site as the DC (or pass a close DC with `-Server`) and
   use PowerShell 7 for the parallel reading of the registry values. Avoid running over a VPN.
4. Use `-KeepRuns` so old runs, which contain the backup, do not fill the disk.

The change log and the snapshots do not depend on the backup, so a mix of fast and complete runs works.

## See also

- [Automation, integrity and housekeeping](automation.md): `-KeepRuns` and `Summary.json` with `Timings`
- [Registry values and comments](settings.md): `-SkipRegistryPol` and `-ThrottleLimit`
- [Security and hygiene checks](findings.md): `-SkipSysvolScan` and the `cpassword` check
- [Batch operation](batch.md): `skipBackup`, `skipHtmlReports`, `skipSysvolScan` in the JSON file
