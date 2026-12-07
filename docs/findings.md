# Security and hygiene checks, setting conflicts

English | [Deutsch](findings.de.md)

[Documentation index](README.md) > Findings

The findings that `New-GPODocumentation` raises (security, hygiene) and the detection of settings that contradict each
other.

## Security and hygiene checks

`New-GPODocumentation` adds these findings (GPO page, **Hinweise** table in `index.html`, `Findings.csv`, console):

| Code | Meaning |
| --- | --- |
| `CpasswordFound` | A GPP file in SYSVOL (Groups.xml, Services.xml, ScheduledTasks.xml, DataSources.xml, Drives.xml, Printers.xml) contains a `cpassword` (MS14-025). The password value is never read out or logged, only the file name. Skip with `-SkipSysvolScan` |
| `NoAuthenticatedUsersRead` | Neither Authenticated Users nor Domain Computers can read the GPO, so user policy is not applied since MS16-072 |
| `NonAdminEdit` | A non-administrative account may edit the GPO (Domain/Enterprise Admins, Group Policy Creator Owners, SYSTEM, Administrators are allowed) |
| `UnknownTrustee` | The ACL contains unresolved SIDs (deleted accounts or groups) |
| `DanglingLink` | A link points to a GPO that no longer exists |
| `Stale` | Not modified for `-StaleAfterDays` days (off by default) |
| `NoComment` | No GPO comment maintained (only with `-RequireComment`) |
| `EmptyLinked`, `Unlinked`, `AllSettingsDisabled`, `ReportFailed`, ... | see above |

Delegation checks use SIDs, so they work on localized systems. A GPO folder in SYSVOL that cannot be read is
reported as a warning and never treated as clean.

The codes `EmptyLinked`, `Empty` and `AllSettingsDisabled` are explained in [Comparing](compare.md) (find GPOs without
settings).

## Setting conflicts

`Conflicts.csv` and the **Einstellungskonflikte** table in `index.html` list settings that are configured with
different values in several GPOs that apply to the same container. The GPO with the lowest precedence number wins;
the others are shown as overridden. Identical conflicts of several OUs are merged. Only categories with a single
value per setting are checked (administrative templates, security settings, Windows settings), list-like
categories (scripts, software installation, preferences) are skipped. Security filtering and WMI filters are not
considered. `Get-GPOSettingConflict` is available as a command as well.

## See also

- [Notifications](notifications.md): which finding codes count as critical
- [Batch operation](batch.md): `failOnFinding` per target
- [Automation, integrity and housekeeping](automation.md): `-FailOnFinding` for scheduled tasks and CI
- [Registry values and comments](settings.md): registry values take part in the conflict detection
