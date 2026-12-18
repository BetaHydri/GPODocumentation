# Vergleichen

[English](compare.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Vergleichen

Alles, was vergleicht: zwei Assessments im Zeitverlauf, zwei GPOs, GPOs aus Dateien, die GPOs, die auf zwei Server
wirken, und die Suche nach GPOs ohne Einstellungen.

| Befehl | Liest aus | Läuft wo | Braucht |
| --- | --- | --- | --- |
| `Compare-GPO` | zwei GPOs einer Domäne (Domänencontroller) | auf deinem Admin-Host, fragt die Domäne ab | Leserecht auf die GPOs |
| `Compare-GroupPolicySettings` | den GPOs, die auf zwei Server wirken (Remote-RSoP), deren Einstellungen vom Domänencontroller | auf deinem Admin-Host, fragt beide Server aus der Ferne ab | lokaler Admin auf beiden Servern, Leserecht auf die GPOs, beide Server in derselben Domäne |
| `Compare-GPOReportFile` | Report-XML-Dateien oder Backup-Ordnern | auf deinem Admin-Host, offline | nur Dateizugriff |
| `Compare-GPODocumentation` | zwei Lauf-Ordnern von `New-GPODocumentation` (CSV-Dateien) | auf deinem Admin-Host, offline | nur Dateizugriff |
| `Get-EmptyGPO` | allen GPOs einer Domäne (Domänencontroller) | auf deinem Admin-Host, fragt die Domäne ab | Leserecht auf die GPOs |

## Zwei GPOs und zwei Server vergleichen

```powershell
# Zwei GPOs vergleichen (HTML- und CSV-Report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# GPO-Einstellungen vergleichen, die auf zwei Server wirken
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

Beide Befehle akzeptieren `-Credential` für eine andere Domäne, siehe [Cross-Forest](cross-forest.de.md). Ohne
Domänencontroller `Compare-GPOReportFile` verwenden (unten).

### So arbeitet `Compare-GroupPolicySettings`

Der Befehl wird **einmal auf deinem Admin-Host** ausgeführt. Er führt nichts auf SRV01 oder SRV02 aus und schaut nicht
in Dateien auf den Servern.

1. Für jeden Server fragt er, welche GPOs auf die **Computerkonfiguration** wirken: ein Remote-Resultant-Set-of-Policy
   (`Get-GPResultantSetOfPolicy -Computer`, WMI/DCOM). Herausgefilterte oder verweigerte GPOs fehlen.
2. Danach liest er die **Einstellungen dieser GPOs vom Domänencontroller** (Active Directory und SYSVOL, einschließlich
   `registry.pol`) und vergleicht die beiden Mengen.

Daraus folgt:

- Das Ergebnis zeigt, was die wirkenden GPOs **aktuell definieren**, nicht was der Server zuletzt verarbeitet hat.
  Hat ein Server die Richtlinie noch nicht aktualisiert oder wurde eine GPO nach der letzten Aktualisierung geändert,
  läuft auf dem Server eventuell noch der ältere Stand.
- Die **Benutzerkonfiguration** und **lokale Richtlinien** sind nicht Teil des Vergleichs.
- Beide Server müssen in **derselben Domäne** liegen. `-DomainName`, `-Server` und `-Credential` gelten für beide
  Server. Bei zwei Domänen oder Forests jede Seite dokumentieren und `Compare-GPOReportFile` auf die exportierten
  Reports oder Backups anwenden.
- Das Konto (`-Credential`, sonst das aktuelle) braucht **lokale Administratorrechte auf beiden Servern** (Remote-RSoP)
  und Leserecht auf die GPOs. Für beide Server wird dasselbe Credential verwendet.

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
| `LinkTarget` | neue oder entfernte OUs oder Sites (GPOs lassen sich nur mit Domäne, OUs und Sites verknüpfen) |
| `Inheritance` | Block Inheritance ein- oder ausgeschaltet |
| `Setting` | neue, entfernte und geänderte Einstellungen (alter und neuer Wert) von GPOs, die in beiden Läufen existieren |

Läufe der Version 1.0.0 (ohne `GpoId` in `Settings.csv` und ohne `LinkTargets.csv`; vor 1.12.0 hieß die Datei
`Containers.csv` und wird weiterhin gelesen) lassen sich ebenfalls
vergleichen. Dann werden Einstellungen über den GPO-Namen zugeordnet, und Änderungen der Verknüpfungsziele beschränken sich auf
Block Inheritance von OUs mit Links.

### Änderungen zwischen Läufen und die Sprache

Der Vergleich liest Daten, die nicht von der Sprache abhängen: `Inventory.csv`, `Links.csv`, `LinkTargets.csv`, `Settings.csv` (Einstellungsnamen, Werte und die
gespeicherten Kategorienamen), die Snapshots in `State\` und die Typ-Codes von `ChangeLog.csv`. Ein mit `-Language en` geschriebener Lauf lässt sich daher sauber
mit einem früheren deutschen Lauf vergleichen: nichts wird nur deshalb als geändert gemeldet, weil die Sprache abweicht (Tests prüfen das).

Nur Anzeigetexte folgen der Sprache: die Bezeichnungen im Ergebnis (`Link order` / `Link-Order`, die Zusammenfassung „n settings“ / „n Einstellungen“ einer neuen
oder entfernten GPO) und der HTML-Bericht. Alle vier Vergleichsbefehle akzeptieren `-Language de|en` für ihren Bericht; Standard ist `de`:

```powershell
Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Reports -Language en
Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -OutputPath D:\Reports -Language en
```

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
- Eine GPO, die keine Einstellung zeigt, aber clientseitige Erweiterungen eines Drittanbieters hat (zum Beispiel
  Citrix), wird übersprungen: ihr Inhalt ist im Report nicht sichtbar, also gilt sie nicht als leer (Hinweis
  `SettingsNotShown` in der Dokumentation).
- `New-GPODocumentation` meldet dasselbe: Hinweis `EmptyLinked` (verknüpft und leer) oder `Empty` (nicht aktiv
  verknüpft) auf der GPO-Seite, in der neuen Tabelle **Hinweise** der `index.html` und in `Findings.csv`.

## Siehe auch

- [Registry-Werte und Kommentare](settings.de.md): was in die Vergleiche einfließt
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md): die Hinweise `EmptyLinked`, `Empty` und die übrigen
- [Cross-Forest](cross-forest.de.md): `-Credential` für die Vergleichsbefehle
- [Benachrichtigungen](notifications.de.md): das Ergebnis eines Laufs an ein Ticketsystem senden
