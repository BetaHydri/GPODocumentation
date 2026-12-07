# GPODocumentation

[English](README.md) | **Deutsch**

PowerShell-Modul, das eine **revisionssichere Dokumentation der Active-Directory-Gruppenrichtlinien** erstellt
(Inventar, Verknüpfungen und Link-Order je OU, effektive Reihenfolge, Einstellungen, Change Log,
Backup/Rollback) und **GPOs vergleicht**, die angewendeten GPOs von Servern sowie **zwei Assessments im
Zeitverlauf** (was hat sich seit der letzten Dokumentation geändert). Es kann über ein Konto aus einem
Admin-Forest einen anderen Forest bzw. eine andere Domäne dokumentieren.

## Voraussetzungen

- PowerShell 5.1 oder 7
- RSAT: Gruppenrichtlinienverwaltung (Modul `GroupPolicy`) und Active-Directory-PowerShell (Modul `ActiveDirectory`)
- Leserechte auf alle GPOs (auch das Backup benötigt Leserechte auf die GPOs)
- `Compare-GPODocumentation` arbeitet offline auf den CSV-Dateien zweier Läufe und braucht weder RSAT noch AD-Zugriff

## Schnellstart

```powershell
Import-Module .\GPODocumentation.psd1

# Komplette Dokumentation (Index, eine Seite je GPO, native Reports, Backup, CSV, Change Log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# Was hat sich seit dem letzten Assessment geändert? (vergleicht die beiden neuesten Läufe)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Zwei GPOs vergleichen (HTML- und CSV-Report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Angewendete GPO-Einstellungen zweier Server vergleichen
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

## Ausgabe von `New-GPODocumentation`

| Pfad | Inhalt |
| --- | --- |
| `<OutputPath>\<Domäne>\<Lauf>\index.html` | Scope des Laufs (Forest, Domäne, DC, Konto), Inventar, Verknüpfungen und Link-Order je Domäne/OU/Site, effektive Reihenfolge, Change Log |
| `<Lauf>\GPOs\<Name>.html` | Eine Seite je GPO nach der Dokumentationsvorlage |
| `<Lauf>\Reports\` | Nativer `Get-GPOReport` als HTML und XML je GPO |
| `<Lauf>\AllGPOs.html` | Nativer Report aller GPOs |
| `<Lauf>\Backup\` | `Backup-GPO -All` (Wiederherstellungsbefehle stehen auf jeder GPO-Seite) |
| `<Lauf>\*.csv` | `Inventory`, `Links`, `Containers`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<OutputPath>\<Domäne>\GPOMetadata.csv` | Manuell gepflegt: Verantwortlicher, Zweck, betroffene Benutzer/Computer, Nebenwirkungen, Test, Freigabe |
| `<OutputPath>\<Domäne>\ChangeLog.csv` | Zwischen Läufen erkannte Änderungen (Einstellungen, Links, Status, WMI-Filter, Vererbung) |
| `<OutputPath>\<Domäne>\State\` | Snapshots für die Änderungserkennung |

Eine GPO-Seite enthält: allgemeine Informationen, Verknüpfung (OUs, Domäne, Sicherheitsfilterung, WMI-Filter,
Durchsetzung, Vererbungsblockade), Konfiguration nach Kategorien (Windows-Einstellungen,
Sicherheitseinstellungen, Administrative Vorlagen, Softwareinstallation, Skripts, Ordnerumleitung), Zweck,
Auswirkungen, Test und Freigabe, Change Log sowie Rollback.

## Zwei Assessments vergleichen (was hat sich geändert?)

`Compare-GPODocumentation` vergleicht zwei Lauf-Ordner von `New-GPODocumentation` und beantwortet: *Was hat sich vom
alten zum neuen Assessment geändert?* Es liest nur die CSV-Dateien der Läufe und funktioniert daher offline, zum
Beispiel mit archivierter Kundendokumentation.

```powershell
# Die beiden neuesten Läufe einer Domäne
Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Docs\customer.local\Comparisons

# Zwei bestimmte Läufe
Compare-GPODocumentation -ReferencePath D:\Docs\customer.local\20261001-090000 `
    -DifferencePath D:\Docs\customer.local\20261207-153000 -OutputPath D:\Reports
```

Das Ergebnis (Objekte, mit `-OutputPath` zusätzlich `GPORunCompare_<alt>_vs_<neu>.html` und `.csv`) enthält:

| Bereich | Gemeldete Änderungen |
| --- | --- |
| `GPO` | neu, entfernt, umbenannt (Zuordnung über die GPO-ID), Status, WMI-Filter, Sicherheitsfilterung, Owner, Beschreibung |
| `Link` | neu, entfernt, Link-Order, Durchgesetzt, Aktiv |
| `Container` | neue oder entfernte OUs |
| `Inheritance` | Block Inheritance ein- oder ausgeschaltet |
| `Setting` | neue, entfernte und geänderte Einstellungen (alter und neuer Wert) von GPOs, die in beiden Läufen existieren |

Läufe der Version 1.0.0 (ohne `GpoId` in `Settings.csv` und ohne `Containers.csv`) lassen sich ebenfalls
vergleichen. Dann werden Einstellungen über den GPO-Namen zugeordnet, und Container-Änderungen beschränken sich auf
Block Inheritance von OUs mit Links.

## GPOs aus Dateien vergleichen (offline, Baselines)

`Compare-GPOReportFile` vergleicht zwei GPOs ohne Domäne, Domänencontroller oder GroupPolicy-Modul. Jeder Pfad ist
eine GPO-Report-XML-Datei (`Get-GPOReport -ReportType Xml` oder `<Lauf>\Reports\*.xml`) oder ein GPO-Backup-Ordner
(`{GUID}` mit `gpreport.xml`, wie von `Backup-GPO`, von diesem Tool in `<Lauf>\Backup\` und in den Microsoft Security
Baselines geschrieben). Typische Einsätze: GPO gegen eine Microsoft-Baseline, GPO gegen ein altes Backup, GPO von
Kunde A gegen Kunde B.

```powershell
Compare-GPOReportFile -ReferencePath '.\Baseline\GPOs\{GUID}' -DifferencePath '.\Backup\{GUID}' -OutputPath C:\Reports
```

Registry-Werte (`registry.pol`) werden bei Backup-Ordnern berücksichtigt, eine reine XML-Datei enthält sie nicht
(`-SkipRegistryPol` lässt sie weg). Ergebnis, Konsolenübersicht und HTML/CSV-Report entsprechen `Compare-GPO`.

## GPOs ohne Einstellungen finden

`Get-EmptyGPO` findet GPOs, die keine einzige konfigurierte Einstellung enthalten. Eine **verknüpfte** leere GPO
hat keine Wirkung, belegt aber die Link-Reihenfolge und wird von jedem Client verarbeitet, ist also ein
Aufräumkandidat.

```powershell
Get-EmptyGPO -LinkedOnly | Format-Table GpoName, LinkedTo
Get-EmptyGPO -Domain customer.local -Credential $cred | Export-Csv EmptyGpos.csv -NoTypeInformation
```

- Eine GPO ist leer, wenn weder die Computer- noch die Benutzerkonfiguration eine konfigurierte Einstellung enthält.
  Eine GPO, deren Bereiche nur *deaktiviert* sind, aber noch Einstellungen enthalten, ist nicht leer (sie wird als
  `AllSettingsDisabled` gemeldet).
- Verknüpfungen auf Domäne, OUs und Sites werden berücksichtigt; deaktivierte Links sind mit `(disabled)`
  markiert und zählen nicht als aktiv (`-LinkedOnly` verlangt mindestens einen aktiven Link).
- Eine GPO, deren Report nicht gelesen werden kann, wird mit `IsEmpty = $null` und `ReadError` zurückgegeben, nie
  als leer oder in Ordnung.
- `New-GPODocumentation` meldet dasselbe: Hinweis `EmptyLinked` (verknüpft und leer) oder `Empty` (nicht aktiv
  verknüpft) auf der GPO-Seite, in der neuen Tabelle **Hinweise** der `index.html` und in `Findings.csv`.

## Admin-Forest / andere Domäne (Cross-Forest)

Typisches Szenario: Der Kunde hat einen separaten **Admin-Forest**. Du meldest dich auf einem Member Server der
Kundendomäne mit einem privilegierten Admin-Forest-Konto an, das Rechte im Kunden-Forest hat.

**Welche Domäne wird dokumentiert?**

| Aufruf | Dokumentierte Domäne |
| --- | --- |
| kein `-Domain`, kein `-Server` | die Domäne **dieses Computers** (des Member Servers), nie die Domäne des angemeldeten Kontos |
| `-Domain customer.local` | diese Domäne |
| nur `-Server dc01.customer.local` | die Domäne dieses Domain Controllers |

**Welches Konto wird verwendet?**

| Aufruf | Konto für alle Zugriffe auf die Zieldomäne |
| --- | --- |
| kein `-Credential` | das aktuelle Konto |
| `-Credential (Get-Credential)` | das angegebene Konto (UPN `adm@adminforest.local` oder `ADMINFOREST\adm`) |

```powershell
# Auf einem Member Server von customer.local, angemeldet mit dem Admin-Forest-Konto
Import-Module .\GPODocumentation.psd1
$cred = Get-Credential 'adm-jt@adminforest.local'

# Dokumentiert customer.local (Domäne des Member Servers) mit dem dedizierten Admin-Konto
New-GPODocumentation -OutputPath D:\Docs -Credential $cred -Verbose

# Explizit eine andere Domäne/einen anderen Forest dokumentieren
New-GPODocumentation -Domain other.customer.com -Credential $cred -OutputPath D:\Docs

# Vergleich / Server-Vergleich mit denselben Optionen
Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -Credential $cred
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -Credential $cred
```

So funktioniert es:

- Die `GroupPolicy`-Cmdlets haben kein `-Credential`. Das Modul meldet sich deshalb mit
  `LOGON32_LOGON_NEW_CREDENTIALS` an und impersoniert diese Anmeldung im aktuellen Thread, derselbe Mechanismus wie
  bei `runas /netonly`. Lokale Dateizugriffe (Ausgabeordner) laufen weiter als aktueller Benutzer, jeder
  Netzwerkzugriff auf die Zieldomäne (LDAP, ADWS, RPC, SYSVOL) als das angegebene Konto. `Invoke-AsCredential` ist
  exportiert und kann für eigene GroupPolicy-Aufrufe genutzt werden.
- Bevor etwas gelesen wird, sucht `Resolve-GPOTarget` einen Domain Controller, fragt die Domäne mit dem Credential ab
  und bricht mit klarer Meldung ab, wenn das Konto falsch oder die Domäne nicht erreichbar ist (die netonly-Anmeldung
  selbst prüft das Passwort nie).
- Für den ganzen Lauf wird ein Domain Controller verwendet, damit Inventar, Links und Reports konsistent sind.
- Die Ausgabe landet in `<OutputPath>\<Domäne>\...`. Change Log, Metadaten und Snapshots gibt es je Domäne, mehrere
  Kunden können sich also ein Ausgabeverzeichnis teilen, ohne sich zu vermischen.
- Die Index-Seite nennt Forest, Domäne, Domain Controller, ausführendes Konto und Computer, und der Change Log
  hält das ausführende Konto fest (`RecordedBy`).

Voraussetzungen:

- Namensauflösung (DNS) für die Zieldomäne und Netzwerkzugriff auf einen Domain Controller (ADWS 9389, LDAP, RPC,
  SMB auf SYSVOL).
- Das Konto braucht Leserechte auf GPOs und Container (Domänen-Admin oder delegiertes „GPO lesen“); für
  `Compare-GroupPolicySettings` zusätzlich WMI/RPC-Zugriff auf die Server.
- Bei einer Vertrauensstellung wird Kerberos verwendet, wenn der KDC des Admin-Forests erreichbar ist, sonst NTLM.
- Nur Windows (RSAT). Für einen *lokalen* Dateipfad kann sich das Modul nicht als anderes Konto anmelden; als
  `-OutputPath` eine Freigabe verwenden, auf die der aktuelle Benutzer schreiben darf.

## Wer hat eine GPO geändert? (Änderungsherkunft)

Der Change Log beantwortet, *was* sich seit dem letzten Lauf geändert hat. *Wann*, *wo* und *von wem* kommen aus AD, in
zwei günstigen Stufen (nie eine Abfrage aller Domänencontroller):

| Stufe | Schalter | Ergebnis | Kosten |
| --- | --- | --- | --- |
| 1 Replikationsmetadaten | standardmäßig an, `-SkipChangeOrigin` schaltet ab | `ChangedAt` und `ChangedOnDc`: Zeitpunkt und Domänencontroller der letzten Änderung der GPO (bzw. des Link-/Vererbungsattributs der OU) | eine `Get-ADReplicationAttributeMetadata`-Abfrage je geändertem Objekt gegen den verwendeten DC |
| 2 Konto | `-ResolveChangedBy` | `ChangedBy` (`DOMAIN\user`) aus Ereignis 5136 im Security-Log **genau dieses einen** Ursprungs-DCs, gesucht in einem Zeitfenster von zwei Minuten um die Änderung | eine Ereignisprotokoll-Abfrage je geändertem Objekt auf einem DC |

Hinweise: Nachgeschlagen werden nur Änderungen seit dem letzten Lauf (im ersten Lauf oder ohne Änderungen passiert
nichts). Die Überwachungsrichtlinie muss bereits aktiv sein, wenn die Änderung gemacht wird; Ereignisse entstehen nicht
rückwirkend. Wurde ein Attribut zwischen zwei Läufen mehrfach geändert, ist nur die letzte Änderung sichtbar. Stufe 2
braucht die Überwachungsrichtlinie „Verzeichnisdienständerungen überwachen“ auf den DCs (mit Überwachungseintrag auf den
GPO-Objekten) und Leserechte auf das Security-Log des DCs; wird das Ereignis nicht gefunden, steht `nicht ermittelbar`
im Eintrag und eine Warnung nennt den Grund. Fehler stoppen die Dokumentation nie. `RecordedBy` („Erstellt von“) bleibt
das Konto, das die Dokumentation ausgeführt hat; die AD-Fakten stehen in der Spalte „Geändert (laut AD)“ als
`Zeit / DC / Konto`.

## Performance: Was kostet Zeit, und was zuerst ausführen

Jeder Lauf gibt die Dauer jedes Schritts auf der Konsole aus (`[3/7] ... (12.4 s)`), und `Summary.json` enthält
`Timings` (Sekunden je Schritt) und `DurationSeconds`. So sieht man, wo in *der eigenen* Umgebung die Zeit bleibt. Die
Reihenfolge unten ergibt sich aus der Anzahl der Remote-Aufrufe und der Datenmenge je Schritt, sie ist kein Benchmark;
in großen Forests dominieren typischerweise Reports und Backup.

| Schritt | Was passiert | Kostentreiber | Schalter |
| --- | --- | --- | --- |
| 3 Native Reports | `Get-GPOReport -All` als HTML plus XML und HTML je GPO | (2 x GPOs) + 1 serverseitige Report-Läufe, meist der **teuerste** Schritt | `-SkipHtmlReports` (behält das XML, die Basis aller Einstellungen) |
| 4 Backup | `Backup-GPO -All` kopiert jede GPO inkl. SYSVOL-Inhalt | Größe und Anzahl der GPOs, Platten- und SMB-I/O | `-SkipBackup` |
| 6 SYSVOL-Scan | rekursive Suche nach `cpassword` im SYSVOL-Ordner jeder GPO | viele kleine Dateien über SMB, langsam über WAN/VPN | `-SkipSysvolScan` |
| 6 Registry-Werte | liest `registry.pol` jeder GPO | 1-2 Dateien je GPO, parallel unter PowerShell 7 (`-ThrottleLimit`) | `-SkipRegistryPol` |
| 1 Inventar | `Get-GPO -All` und `Get-GPPermission` je GPO | 1 Aufruf je GPO | keiner |
| 2 Verknüpfungen | `Get-GPInheritance` je OU, dazu die Site-Links | 1 Aufruf je OU/Site | `-SkipSites` (nur Sites) |
| 5, 7 Änderungserkennung, Seiten, CSV | lokale Verarbeitung und Dateien schreiben | Anzahl der Einstellungen, nur CPU und Platte | keiner |

**Empfohlene Reihenfolge**

1. **Erster Lauf, nur dokumentieren:** `New-GPODocumentation -OutputPath D:\GPO-Dokumentation -SkipBackup -SkipSysvolScan -SkipHtmlReports`.
   Das liefert Index, GPO-Seiten, Verknüpfungen, Link-Order, Einstellungen, Registry-Werte, Findings, Konflikte und
   die Basis für den Change Log, ohne die langsamsten optionalen Schritte (Backup, SYSVOL-Scan, native HTML-Reports;
   in einem Lab-Lauf entfielen etwa 87 % der Zeit auf die nativen Reports). Die GPO-Seiten zeigen dann „Backup
   vorhanden: Nein“ und enthalten keinen Link zum nativen Report.
2. **Danach der vollständige Lauf** (ohne Skip-Schalter), wenn Zeit keine Rolle spielt, z. B. nachts oder
   wöchentlich: Er ergänzt das Backup (für revisionssicheres Rollback nötig) und die `cpassword`-Sicherheitsprüfung.
3. Das Tool auf einem Domänencontroller oder einem Server in derselben Site wie der DC ausführen (oder mit `-Server`
   einen nahen DC angeben) und PowerShell 7 für das parallele Lesen der Registry-Werte verwenden. Nicht über VPN laufen
   lassen.
4. Mit `-KeepRuns` verhindern, dass alte Läufe samt Backup die Platte füllen.

Change Log und Snapshots hängen nicht vom Backup ab, ein Wechsel aus schnellen und vollständigen Läufen funktioniert.

## Manuell gepflegte Felder (`GPOMetadata.csv`)

AD weiß nicht, warum eine GPO existiert oder wer sie freigegeben hat. Diese Felder stehen in
`<OutputPath>\<Domäne>\GPOMetadata.csv` (neben den Lauf-Ordnern, daher bleibt die Datei über alle Läufe und
`-KeepRuns` hinweg erhalten):

| Spalte | Angezeigt auf der GPO-Seite unter |
| --- | --- |
| `Verantwortlicher` | Allgemeine Informationen |
| `Zweck`, `BetroffeneSysteme` | Zweck der Richtlinie |
| `BetroffeneBenutzergruppen`, `BetroffeneComputer`, `Nebenwirkungen`, `Abhaengigkeiten` | Auswirkungen |
| `Testumgebung`, `Testdatum`, `Tester`, `FreigabeDurch` | Test und Freigabe |
| `RollbackHinweis` | Wiederherstellung / Rollback |

1. Das Tool einmal ausführen: Es legt für jede neue GPO (Zuordnung über `GpoId`) eine Zeile mit leeren Feldern an.
2. Die Spalten ausfüllen (Excel oder beliebiger Editor, als UTF-8 mit `;` als Trennzeichen speichern) und das Tool
   erneut ausführen.
3. Die Werte erscheinen auf den GPO-Seiten; noch leere Felder zeigen einen orangen Platzhalter mit dem Spaltennamen.

Vorhandene Einträge werden nie überschrieben, nur `GpoName` wird aktualisiert. Ist `Zweck` leer, wird der
GPMC-Kommentar als Zweck angezeigt (Hinweis „aus AD-Beschreibung“). Die betroffenen Container (aktive Links) werden
automatisch eingetragen. Die Felder sind nicht Teil der CSV-Exporte, Findings oder Vergleiche.

## Hinweise
- Felder, die AD nicht kennt (Verantwortlicher, Zweck, Test, Freigabe), stammen aus `GPOMetadata.csv`. Für neue GPOs
  werden automatisch Zeilen angelegt, vorhandene Einträge werden nie überschrieben.
- Der Change Log erfasst, *was* sich seit dem letzten Lauf geändert hat. `RecordedBy` ist das Konto, das die
  Dokumentation erzeugt hat; *wann*, *wo* und (optional) *von wem* eine Änderung gemacht wurde, steht in `ChangedAt`,
  `ChangedOnDc` und `ChangedBy` (siehe „Wer hat eine GPO geändert?“).
- „Erstellt von“ ist der Owner der GPO.
- Die effektive Reihenfolge berücksichtigt Enforced und Block Inheritance. Sicherheitsfilterung, WMI-Filter und
  Site-Links fließen nicht in die Berechnung ein.
- Einstellungswerte werden generisch abgeflacht (`Pfad=Wert`), damit jeder Erweiterungstyp abgedeckt ist. Für die
  formatierte Ansicht den nativen Report verwenden.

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

## Einstellungskonflikte

`Conflicts.csv` und die Tabelle **Einstellungskonflikte** in `index.html` listen Einstellungen, die in mehreren GPOs
desselben Containers mit unterschiedlichen Werten konfiguriert sind. Es gewinnt die GPO mit der niedrigsten
Prioritätsnummer, die anderen werden als überschrieben angezeigt. Gleiche Konflikte mehrerer OUs werden
zusammengefasst. Geprüft werden nur Kategorien mit genau einem Wert je Einstellung (Administrative Vorlagen,
Sicherheitseinstellungen, Windows-Einstellungen); listenartige Kategorien (Skripts, Softwareinstallation,
Preferences) werden übersprungen. Sicherheitsfilterung und WMI-Filter fließen nicht ein. `Get-GPOSettingConflict`
ist auch als eigener Befehl verfügbar.

## Registry-Werte (Schlüssel, Wertname, Typ, Daten)

Der native GPO-Report enthält weder Registry-Schlüssel noch Wertname einer Administrativen Vorlage. Das Tool liest
`registry.pol` (`Machine` und `User`) jeder GPO aus SYSVOL und dokumentiert das Ergebnis in der Kategorie
**Registry-Werte** der GPO-Seite, in `Settings.csv` (`Extension` = `registry.pol`) und in `RegistryValues.csv`
(`Hive`, `Key`, `ValueName`, `Type`, `Data`). Mit diesen Werten lässt sich eine Einstellung in Tools wie
<https://gpsearch.azurewebsites.net/> nachschlagen (Suche nach Registry-Schlüssel oder Wertname). Löschmarker
(`**del.`, `**DeleteValues`, `**DeleteKeys`) werden als solche angezeigt, ein nicht lesbarer GPO-Ordner erzeugt eine
Warnung. Die Werte fließen in `Compare-GPO`, `Compare-GroupPolicySettings`, den Lauf-Vergleich und die
Konflikterkennung ein. Abschaltbar mit `-SkipRegistryPol`; `Get-GPORegistryPolicy -Path <registry.pol>` liest eine
einzelne Datei. Unter PowerShell 7+ werden die Dateien ab 20 GPOs parallel gelesen (`-ThrottleLimit`, Standard 8,
auch mit `-Credential`); Windows PowerShell 5.1 liest sequenziell.

## Kommentare

Der GPO-Kommentar (GPMC: *Eigenschaften > Kommentar*) wird als **Kommentar (GPMC)** auf der GPO-Seite, als Spalte im
Index, in `Inventory.csv` (`Description`) und im Vergleich (`Compare-GPODocumentation`) ausgegeben. Kommentare an
einzelnen Einstellungen der Administrativen Vorlagen werden aus dem GPO-Report in die Spalte `Comment` der
`Settings.csv` gelesen und neben der Einstellung angezeigt; ein geänderter Kommentar zählt in `Compare-GPO` als
Unterschied.

## Automatisierung, Integrität und Aufräumen

| Funktion | Beschreibung |
| --- | --- |
| `Summary.json` | Maschinenlesbares Ergebnis jedes Laufs (Zähler, Hinweise je Code, Hinweise) |
| `Manifest.sha256` | SHA256 jeder Datei des Laufs (kompatibel zu `sha256sum -c`). `Test-GPODocumentationIntegrity -RunPath ...` meldet geänderte, fehlende und hinzugefügte Dateien (revisionssicher) |
| `-KeepRuns <n>` / `Remove-GPOOldRun` | Nur die neuesten n Läufe behalten (mindestens 2); ChangeLog, Metadaten und State werden nie gelöscht; `-WhatIf` wird unterstützt |
| `-FailOnFinding <Codes>` | Die Dokumentation wird zuerst geschrieben, danach gibt es einen Abbruchfehler, wenn einer der Codes auftritt (Exit-Code ungleich 0 für geplante Aufgaben und CI) |
| `-CustomerName` | Wird in den Berichten, im Konsolen-Banner und in `Summary.json` angezeigt |
| Filterfeld | Der Index hat einen Filter für die Tabellen GPO, Hinweise und Konflikte (läuft offline im Browser) |

```powershell
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso' -KeepRuns 12 `
    -StaleAfterDays 730 -FailOnFinding CpasswordFound, NoAuthenticatedUsersRead -Quiet
Test-GPODocumentationIntegrity -RunPath D:\Docs\corp.local\20261207-153000 | Where-Object Status -ne OK
```

## Konsolenausgabe

Jeder Befehl, der ein Ergebnis erzeugt, gibt zusätzlich eine kompakte, farbige Zusammenfassung in der Konsole aus und
liefert weiterhin seine Objekte: `New-GPODocumentation` (Banner mit Forest, Domäne, DC und Konto, sechs
Fortschrittsschritte, Zusammenfassung der Hinweise), `Compare-GPODocumentation` (Änderungen je Bereich mit den
Markern `[ADD ]` / `[DEL ]` / `[CHG ]`), `Compare-GPO` und `Compare-GroupPolicySettings` (Einstellungstabelle). Die
Ausgabe ist reines ASCII (Rahmen, Tabellen und Marker) und sieht daher in Windows PowerShell 5.1 und PowerShell 7 in
jeder Konsolenschrift und Codepage gleich aus. Die Texte der Konsole sind englisch, die HTML-Berichte deutsch.

Das von `New-GPODocumentation` zurückgegebene Objekt zeigt nur die wichtigsten Eigenschaften (Domäne, Pfade, Anzahlen,
Dauer). Die Findings stehen in `$result.Findings` (`GpoName`, `Code`, `Finding` als Klartext), z. B.
`$result.Findings | Format-Table GpoName, Code, Finding -Wrap`; `$result | Format-List *` zeigt alles.

- `-Quiet` unterdrückt die Konsolenausgabe (die Objekte werden trotzdem zurückgegeben), nützlich in Skripten und
  geplanten Aufgaben.
- Die Umgebungsvariable `NO_COLOR` schaltet die Farben ab.
- Die Ausgabe geht nur an den Host und nie in die Objekt-Pipeline; `$r = New-GPODocumentation` oder `| Export-Csv`
  bleiben unberührt.
- `Show-GPODocumentationSummary -RunPath <Lauf-Ordner>` zeigt die Zusammenfassung eines vorhandenen Laufs offline an
  (liest die CSV-Dateien des Laufs); `Show-GPORunComparison` und `Show-GPOSettingComparison` stellen gespeicherte
  Vergleichsergebnisse dar.

## Eingabeprüfung

Parameter werden geprüft, bevor etwas ausgeführt wird, mit klarer Meldung:

- `-Domain`, `-Server`, `-DomainName`: nur DNS- oder NetBIOS-Namen. DN (`DC=corp,DC=local`), URL, `DOMAIN\name`,
  Leerzeichen oder Platzhalter werden abgelehnt. Ist `-Domain` in Wahrheit der Name eines Domain Controllers, weist
  der Fehler auf `-Server` hin.
- `-ServerName`: Hostname, FQDN oder `domain\computer`.
- `-Credential`: braucht `DOMAIN\user` oder `user@domain` (ein einfacher Benutzername wäre ein lokales Konto) und ein
  Kennwort.
- Pfade: `-OutputPath` darf keine vorhandene Datei sein, `-OutputFilePath` kein vorhandener Ordner, Lauf-Ordner
  müssen existieren; relative Pfade werden gegen den aktuellen PowerShell-Pfad aufgelöst.
- Etwas mit sich selbst zu vergleichen (dieselbe GPO, derselbe Server, derselbe Lauf-Ordner) wird abgelehnt.

## Tests

```powershell
Invoke-Pester -Path .\GPODocumentation.Tests.ps1, .\GPODocumentation.Contract.Tests.ps1
```

- `GPODocumentation.Tests.ps1`: Unit-Tests der Logik (Parsing, Vergleich, Rendering, Validierung).
- `GPODocumentation.Contract.Tests.ps1`: schützt davor, `GroupPolicy`-/`ActiveDirectory`-Cmdlets mit nicht
  existierenden Parametern aufzurufen. Eine statische Prüfung parst das Modul und gleicht jeden benannten und
  gesplatteten Parameter mit dem echten Cmdlet ab (oder mit der dokumentierten Parameterliste, wenn RSAT fehlt).
  End-to-End-Tests lassen die komplette Dokumentation, beide Vergleiche und `Get-EmptyGPO` gegen Mocks laufen, die die
  echten Parametersätze behalten und bei jeder Warnung fehlschlagen. Weder RSAT noch eine Domäne sind nötig.

## Befehlsübersicht

Hauptbefehle (alle mit Hilfe im Quelltext: `Get-Help <Befehl> -Full`):

| Befehl | Zweck |
| --- | --- |
| `New-GPODocumentation` | Dokumentiert eine Domäne: Index, GPO-Seiten, CSV-Dateien, Backup, Change Log |
| `Compare-GPODocumentation` | Vergleicht zwei Dokumentationsläufe (was hat sich geändert?) |
| `Compare-GPO` | Vergleicht zwei GPOs einer Domäne |
| `Compare-GPOReportFile` | Vergleicht zwei GPOs offline aus Report-XML-Dateien oder Backup-Ordnern |
| `Compare-GroupPolicySettings` | Vergleicht die angewendeten GPOs zweier Member-Server |
| `Get-EmptyGPO` | Findet GPOs ohne Einstellungen (verknüpfte ohne Wirkung) |
| `Get-GPOSettingConflict` | Einstellungen, die in GPOs desselben Containers unterschiedlich gesetzt sind |
| `Get-GPOCpassword` | SYSVOL-Scan auf GPP-`cpassword` (MS14-025) |
| `Get-GPORegistryPolicy` | Liest eine `registry.pol` (Schlüssel, Wertname, Typ, Daten) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | SHA-256-Manifest eines Laufs prüfen bzw. schreiben |
| `Remove-GPOOldRun` | Löscht alte Läufe, behält die neuesten n |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Konsolenübersichten vorhandener Ergebnisse |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Ermittlung der Zieldomäne und alternative Netzwerk-Anmeldedaten |

Bausteine (zur Wiederverwendung und für die Tests exportiert): `Get-GPOInventory`, `Get-GPOContainerInventory`,
`Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertFrom-GPOReportXml`, `Export-GPOReportSet`, `Backup-GPOSet`,
`ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOFinding`, `Get-GPOSettingRow`, `Compare-GPOSettingRow`,
`Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-AppliedGroupPolicies`,
`Get-GroupPolicySettings`, `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`,
`Import-GPOMetadata`, `Update-GPOMetadataFile`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`,
`Get-GPOChangeActor`, `Add-GPOChangeOrigin`, `Import-GPORun`,
`Compare-GPORunData`, `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `New-GPORunComparePage`,
`ConvertTo-SafeFileName`, `Write-Utf8File`.

Die Versionshistorie steht in [CHANGELOG.md](CHANGELOG.md).

## Lizenz

[MIT](LICENSE). Bereitgestellt ohne Gewährleistung. Zuerst in einer Testumgebung ausprobieren; das Modul liest nur aus
AD und GPOs (`Backup-GPO` schreibt in den Ausgabeordner), läuft aber mit den Rechten des angegebenen Kontos.
