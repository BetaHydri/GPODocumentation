# Vergleichen

[English](compare.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Vergleichen

Alles, was vergleicht: zwei Assessments im Zeitverlauf, zwei GPOs, GPOs aus Dateien, die angewendeten GPOs zweier
Server und die Suche nach GPOs ohne Einstellungen.

## Zwei GPOs und zwei Server vergleichen

```powershell
# Zwei GPOs vergleichen (HTML- und CSV-Report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Angewendete GPO-Einstellungen zweier Server vergleichen
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

Beide Befehle akzeptieren `-Credential` für eine andere Domäne, siehe [Cross-Forest](cross-forest.de.md). Ohne
Domänencontroller `Compare-GPOReportFile` verwenden (unten).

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

## Siehe auch

- [Registry-Werte und Kommentare](settings.de.md): was in die Vergleiche einfließt
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md): die Hinweise `EmptyLinked`, `Empty` und die übrigen
- [Cross-Forest](cross-forest.de.md): `-Credential` für die Vergleichsbefehle
- [Benachrichtigungen](notifications.de.md): das Ergebnis eines Laufs an ein Ticketsystem senden
