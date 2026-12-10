# Performance: Was kostet Zeit, und was zuerst ausführen

[English](performance.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Performance

Wo ein Lauf seine Zeit verbringt und welche Schalter die teuren Schritte überspringen. Verwandte Themen:
[Batch-Betrieb](batch.de.md) (dieselben Schalter je Ziel), [Wer hat eine GPO geändert?](change-origin.de.md).

## Performance: Was kostet Zeit, und was zuerst ausführen

Jeder Lauf gibt die Dauer jedes Schritts auf der Konsole aus (`[3/7] ... (12.4 s)`), und `Summary.json` enthält
`Timings` (Sekunden je Schritt) und `DurationSeconds`. So sieht man, wo in *der eigenen* Umgebung die Zeit bleibt. Die
Reihenfolge unten ergibt sich aus der Anzahl der Remote-Aufrufe und der Datenmenge je Schritt, sie ist kein Benchmark;
in großen Forests dominieren typischerweise Reports und Backup.

```mermaid
flowchart TD
    C1["1 Native Reports, Schritt 3<br/>meist der teuerste Schritt<br/>überspringen mit -SkipHtmlReports"]
    C2["2 Backup, Schritt 4<br/>überspringen mit -SkipBackup"]
    C3["3 SYSVOL-Scan, Schritt 6<br/>überspringen mit -SkipSysvolScan"]
    C4["4 Registry-Werte, Schritt 6<br/>überspringen mit -SkipRegistryPol"]
    C5["5 Inventar, Schritt 1<br/>kein Schalter"]
    C6["6 Verknüpfungen, Schritt 2<br/>-SkipSites überspringt nur die Sites"]
    C7["7 Änderungserkennung, Seiten, CSV, Schritte 5 und 7<br/>kein Schalter"]
    C1 -->|"weniger teuer"| C2
    C2 -->|"weniger teuer"| C3
    C3 -->|"weniger teuer"| C4
    C4 -->|"weniger teuer"| C5
    C5 -->|"weniger teuer"| C6
    C6 -->|"am wenigsten teuer"| C7
```

| Schritt | Was passiert | Kostentreiber | Schalter |
| --- | --- | --- | --- |
| 3 Native Reports | `Get-GPOReport -All` als HTML plus XML und HTML je GPO | (2 x GPOs) + 1 serverseitige Report-Läufe, meist der **teuerste** Schritt | `-SkipHtmlReports` (behält das XML, die Basis aller Einstellungen) |
| 4 Backup | `Backup-GPO -All` kopiert jede GPO inkl. SYSVOL-Inhalt | Größe und Anzahl der GPOs, Platten- und SMB-I/O | `-SkipBackup` |
| 6 SYSVOL-Scan | rekursive Suche nach `cpassword` im SYSVOL-Ordner jeder GPO | viele kleine Dateien über SMB, langsam über WAN/VPN | `-SkipSysvolScan` |
| 6 Registry-Werte | liest `registry.pol` jeder GPO | 1-2 Dateien je GPO, parallel unter PowerShell 7 (`-ThrottleLimit`) | `-SkipRegistryPol` |
| 1 Inventar | `Get-GPO -All` und `Get-GPPermission` je GPO | 1 Aufruf je GPO | keiner |
| 2 Verknüpfungen | `Get-GPInheritance` je OU, dazu die Site-Links | 1 Aufruf je OU/Site | `-SkipSites` (nur Sites) |
| 5, 7 Änderungserkennung, Seiten, CSV | lokale Verarbeitung und Dateien schreiben | Anzahl der Einstellungen, nur CPU und Platte | keiner |

Mit `-SkipHtmlReports` läuft Schritt 3 trotzdem, aber nur der XML-Export je GPO (ein `Get-GPOReport`-Aufruf je GPO): Die Einstellungen jeder GPO werden aus dem XML gelesen, deshalb lässt es sich nicht überspringen. Die Konsole zeigt „Exporting GPO report XML (HTML skipped ...)“, und die Schrittzeile endet mit „XML reports, HTML skipped“. Gespart werden `AllGPOs.html` und ein HTML-Report je GPO (die Hälfte der Report-Aufrufe). Mit `-Forest` gilt der Schalter für jede Domäne.

**Empfohlene Reihenfolge**

```mermaid
flowchart LR
    FAST["1 Erster Lauf, nur dokumentieren<br/>-SkipBackup -SkipSysvolScan -SkipHtmlReports"]
    FULL["2 Vollständiger Lauf ohne Skip-Schalter<br/>nachts oder wöchentlich"]
    TUNE["3 Nah am DC ausführen<br/>PowerShell 7, kein VPN, -Server für einen nahen DC"]
    KEEP["4 -KeepRuns<br/>alte Läufe samt Backup füllen die Platte nicht"]
    FAST --> FULL
    FULL --> TUNE
    TUNE --> KEEP
```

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

## Siehe auch

- [Automatisierung, Integrität und Aufräumen](automation.de.md): `-KeepRuns` und `Summary.json` mit `Timings`
- [Registry-Werte und Kommentare](settings.de.md): `-SkipRegistryPol` und `-ThrottleLimit`
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md): `-SkipSysvolScan` und die `cpassword`-Prüfung
- [Batch-Betrieb](batch.de.md): `skipBackup`, `skipHtmlReports`, `skipSysvolScan` in der JSON-Datei
