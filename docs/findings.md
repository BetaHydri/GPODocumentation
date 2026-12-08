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
| `NonAdminEdit` | A non-administrative account **of the own domain** may edit the GPO (Domain/Enterprise Admins, Group Policy Creator Owners, SYSTEM, Administrators are allowed). Critical for notifications |
| `ForeignDomainEdit` | Accounts or groups **of another domain** may edit the GPO, shown as `DOMAIN\name`. Often an intended delegation from an admin domain, so this is **information, not a warning** (not critical, no notification). Please check that it is intended, see [Delegations](#delegated-edit-rights) |
| `SettingsNotShown` | The report shows no setting, but the GPO has client-side extensions of a third party (for example **Citrix**). Its content cannot be read from the GPO report, so it is **mentioned, not documented or compared, and not treated as empty** (no `Empty`/`EmptyLinked`). Information only, not critical. Check these GPOs with the vendor tool (Citrix policies created in Citrix Studio are stored in the Citrix site database and are not GPOs at all) |
| `UnknownTrustee` | The ACL contains unresolved SIDs (deleted accounts or groups, or a trust that is not reachable). The SIDs are listed as SID strings, and an unresolved editor is shown with its SID in `NonAdminEdit` and `Delegations.csv` |
| `DanglingLink` | A link points to a GPO that no longer exists |
| `Stale` | Not modified for `-StaleAfterDays` days (off by default) |
| `NoComment` | No GPO comment maintained (only with `-RequireComment`) |
| `EmptyLinked`, `Unlinked`, `AllSettingsDisabled`, `ReportFailed`, ... | see above |

Delegation checks use SIDs, so they work on localized systems. A GPO folder in SYSVOL that cannot be read is
reported as a warning and never treated as clean.

The codes `EmptyLinked`, `Empty` and `AllSettingsDisabled` are explained in [Comparing](compare.md) (find GPOs without
settings).

## Delegated edit rights

`Delegations.csv` and the table **Delegierte Bearbeiten-Rechte** in `index.html` list every identity (apart from the
standard administrators) that may edit GPOs: identity as `DOMAIN\name`, origin (`OwnDomain` or `OtherDomain`), the number
of GPOs and their names. An identity from another domain, for example an admin domain, is often delegated on purpose.
It becomes **conspicuous** (`Widespread`, highlighted) when the same identity may edit at least 3 GPOs and at least
half of all GPOs: that is worth a review even if it is intended. Domain Admins of *another* domain count as foreign
editors; Enterprise Admins are always treated as standard.

## Setting conflicts

`Conflicts.csv` and the **Einstellungskonflikte** table in `index.html` list settings that are configured with
different values in several GPOs that apply to the same link target (domain, OU or site). The GPO with the lowest precedence number wins;
the others are shown as overridden. Identical conflicts of several OUs are merged. The conflicts are **grouped by
GPO pair** (`GpoPair`, `PairConflictCount`), the pair with the most conflicts first, and `index.html` starts with a
table "Which GPOs are in conflict?" before the details. Each pair is a collapsed block with a narrow table. Only categories with a single
value per setting are checked (administrative templates, security settings, Windows settings), list-like
categories (scripts, software installation, preferences) are skipped. Security filtering and WMI filters are not
considered.

A setting that is **"Not configured"** (`State=NotConfigured`) is never a conflict: it has no effect and does not
override a value of another GPO. Items without a name of their own are named after the leaf that identifies them
(for example `SecurityOptions: LSAAnonymousNameLookup`, `AuditSetting: System/Logon`), so entries of two GPOs are only
compared when they are the same setting. An item that has no such leaf keeps a running number (`Name #2`); it is not
checked, because entry 2 of one GPO is not entry 2 of another. Group Policy Preferences collections are recognised by
their `clsid` and treated as preferences, whatever the extension is called in the report.

## See also

- [Notifications](notifications.md): which finding codes count as critical
- [Batch operation](batch.md): `failOnFinding` per target
- [Automation, integrity and housekeeping](automation.md): `-FailOnFinding` for scheduled tasks and CI
- [Registry values and comments](settings.md): registry values take part in the conflict detection
