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
| `NonAdminEdit` | Ein nicht-administratives Konto **der eigenen Domäne** darf die GPO bearbeiten (erlaubt: Domain-/Enterprise-Admins, Group Policy Creator Owners, SYSTEM, Administratoren). Gilt für Benachrichtigungen als kritisch |
| `ForeignDomainEdit` | Konten oder Gruppen **einer anderen Domäne** dürfen die GPO bearbeiten, angezeigt als `DOMÄNE\Name`. Oft eine gewollte Delegierung aus einer Admin-Domäne, daher **Information und keine Warnung** (nicht kritisch, keine Benachrichtigung). Bitte prüfen, ob sie beabsichtigt ist, siehe [Delegierungen](#delegierte-bearbeiten-rechte) |
| `SettingsNotShown` | Der Report zeigt keine Einstellung, die GPO hat aber clientseitige Erweiterungen eines Drittanbieters (zum Beispiel **Citrix**). Der Inhalt ist aus dem GPO-Report nicht lesbar, daher wird sie **erwähnt, nicht dokumentiert oder verglichen und nicht als leer gewertet** (kein `Empty`/`EmptyLinked`). Nur Information, nicht kritisch. Diese GPOs mit dem Herstellerwerkzeug prüfen (Citrix-Richtlinien aus Citrix Studio liegen in der Citrix-Site-Datenbank und sind gar keine GPOs) |
| `UnknownTrustee` | Die ACL enthält nicht auflösbare SIDs (gelöschte Konten oder Gruppen, oder eine nicht erreichbare Vertrauensstellung). Die SIDs stehen als SID-Zeichenfolge im Hinweis, und ein nicht auflösbarer Editor erscheint mit seiner SID in `NonAdminEdit` und `Delegations.csv` |
| `DanglingLink` | Eine Verknüpfung zeigt auf eine GPO, die es nicht mehr gibt |
| `Stale` | Seit `-StaleAfterDays` Tagen nicht geändert (standardmäßig aus) |
| `NoComment` | Kein GPO-Kommentar gepflegt (nur mit `-RequireComment`) |
| `EmptyLinked`, `Unlinked`, `AllSettingsDisabled`, `ReportFailed`, ... | siehe oben |

Die Delegationsprüfungen arbeiten mit SIDs und funktionieren daher auch auf lokalisierten Systemen. Ein
SYSVOL-Ordner, der nicht gelesen werden kann, wird als Warnung gemeldet und nie als unauffällig gewertet.

Die Codes `EmptyLinked`, `Empty` und `AllSettingsDisabled` werden unter [Vergleichen](compare.de.md) erklärt (GPOs ohne
Einstellungen finden).

## Delegierte Bearbeiten-Rechte

`Delegations.csv` und die Tabelle **Delegierte Bearbeiten-Rechte** in `index.html` listen jede Identität (außer den
Standard-Administratoren), die GPOs bearbeiten darf: Identität als `DOMÄNE\Name`, Herkunft (`OwnDomain` oder
`OtherDomain`), Anzahl der GPOs und deren Namen. Eine Identität aus einer anderen Domäne, zum Beispiel einer
Admin-Domäne, ist oft absichtlich delegiert. **Auffällig** (`Widespread`, hervorgehoben) wird es, wenn dieselbe
Identität mindestens 3 GPOs und mindestens die Hälfte aller GPOs bearbeiten darf: das lohnt eine Prüfung, auch wenn es
gewollt ist. Domain Admins einer *anderen* Domäne zählen als fremde Editoren; Enterprise Admins gelten immer als
Standard.

## Einstellungskonflikte

`Conflicts.csv` und die Tabelle **Einstellungskonflikte** in `index.html` listen Einstellungen, die in mehreren GPOs
desselben Verknüpfungsziels (Domäne, OU oder Site) mit unterschiedlichen Werten konfiguriert sind. Es gewinnt die GPO mit der niedrigsten
Prioritätsnummer, die anderen werden als überschrieben angezeigt. Gleiche Konflikte mehrerer OUs werden
zusammengefasst. Die Konflikte sind **nach GPO-Paar gruppiert** (`GpoPair`, `PairConflictCount`), das Paar mit den
meisten Konflikten zuerst, und `index.html` beginnt mit der Tabelle „Welche GPOs stehen im Konflikt?“ vor den
Details. Jedes Paar ist ein eingeklappter Block mit schmaler Tabelle. Geprüft werden nur Kategorien mit genau einem Wert je Einstellung (Administrative Vorlagen,
Sicherheitseinstellungen, Windows-Einstellungen); listenartige Kategorien (Skripts, Softwareinstallation,
Preferences) werden übersprungen. Sicherheitsfilterung und WMI-Filter fließen nicht ein.

Eine Einstellung auf **„Nicht konfiguriert“** (`State=NotConfigured`) ist nie ein Konflikt: sie hat keine Wirkung und
überschreibt keinen Wert einer anderen GPO. Elemente ohne eigenen Namen heißen nach dem Feld, das sie identifiziert (zum
Beispiel `SecurityOptions: LSAAnonymousNameLookup`, `AuditSetting: System/Logon`), sodass nur dieselben Einstellungen
zweier GPOs verglichen werden. Ein Element ohne ein solches Feld behält eine laufende Nummer (`Name #2`); es wird nicht
geprüft, weil Eintrag 2 einer GPO nicht Eintrag 2 einer anderen ist. Group-Policy-Preferences-Sammlungen erkennt das Tool
an ihrem `clsid` und behandelt sie als Preferences, egal wie die Erweiterung im Report heißt.

## Siehe auch

- [Benachrichtigungen](notifications.de.md): welche Finding-Codes als kritisch gelten
- [Batch-Betrieb](batch.de.md): `failOnFinding` je Ziel
- [Automatisierung, Integrität und Aufräumen](automation.de.md): `-FailOnFinding` für geplante Aufgaben und CI
- [Registry-Werte und Kommentare](settings.de.md): Registry-Werte fließen in die Konflikterkennung ein
