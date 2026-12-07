# Sicherheits- und Hygiene-Prüfungen, Einstellungskonflikte

[English](findings.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Prüfungen

Die Hinweise, die `New-GPODocumentation` erzeugt (Sicherheit, Hygiene), und die Erkennung von Einstellungen, die sich
widersprechen.

## Sicherheits- und Hygiene-Prüfungen

`New-GPODocumentation` ergänzt diese Hinweise (GPO-Seite, Tabelle **Hinweise** in `index.html`, `Findings.csv`, Konsole):

| Code | Bedeutung |
| --- | --- |
| `CpasswordFound` | Eine GPP-Datei in SYSVOL (Groups.xml, Services.xml, ScheduledTasks.xml, DataSources.xml, Drives.xml, Printers.xml) enthält ein `cpassword` (MS14-025). Der Kennwortwert wird nie ausgelesen oder protokolliert, nur der Dateiname. Abschaltbar mit `-SkipSysvolScan` |
| `NoAuthenticatedUsersRead` | Weder Authenticated Users noch Domain Computers können die GPO lesen, Benutzerrichtlinien werden seit MS16-072 dann nicht angewendet |
| `NonAdminEdit` | Ein nicht-administratives Konto darf die GPO bearbeiten (erlaubt: Domain-/Enterprise-Admins, Group Policy Creator Owners, SYSTEM, Administratoren) |
| `UnknownTrustee` | Die ACL enthält nicht auflösbare SIDs (gelöschte Konten oder Gruppen) |
| `DanglingLink` | Eine Verknüpfung zeigt auf eine GPO, die es nicht mehr gibt |
| `Stale` | Seit `-StaleAfterDays` Tagen nicht geändert (standardmäßig aus) |
| `NoComment` | Kein GPO-Kommentar gepflegt (nur mit `-RequireComment`) |
| `EmptyLinked`, `Unlinked`, `AllSettingsDisabled`, `ReportFailed`, ... | siehe oben |

Die Delegationsprüfungen arbeiten mit SIDs und funktionieren daher auch auf lokalisierten Systemen. Ein
SYSVOL-Ordner, der nicht gelesen werden kann, wird als Warnung gemeldet und nie als unauffällig gewertet.

Die Codes `EmptyLinked`, `Empty` und `AllSettingsDisabled` werden unter [Vergleichen](compare.de.md) erklärt (GPOs ohne
Einstellungen finden).

## Einstellungskonflikte

`Conflicts.csv` und die Tabelle **Einstellungskonflikte** in `index.html` listen Einstellungen, die in mehreren GPOs
desselben Containers mit unterschiedlichen Werten konfiguriert sind. Es gewinnt die GPO mit der niedrigsten
Prioritätsnummer, die anderen werden als überschrieben angezeigt. Gleiche Konflikte mehrerer OUs werden
zusammengefasst. Geprüft werden nur Kategorien mit genau einem Wert je Einstellung (Administrative Vorlagen,
Sicherheitseinstellungen, Windows-Einstellungen); listenartige Kategorien (Skripts, Softwareinstallation,
Preferences) werden übersprungen. Sicherheitsfilterung und WMI-Filter fließen nicht ein. `Get-GPOSettingConflict`
ist auch als eigener Befehl verfügbar.

## Siehe auch

- [Benachrichtigungen](notifications.de.md): welche Finding-Codes als kritisch gelten
- [Batch-Betrieb](batch.de.md): `failOnFinding` je Ziel
- [Automatisierung, Integrität und Aufräumen](automation.de.md): `-FailOnFinding` für geplante Aufgaben und CI
- [Registry-Werte und Kommentare](settings.de.md): Registry-Werte fließen in die Konflikterkennung ein
