# Automatisierung, Integrität und Aufräumen

[English](automation.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Automatisierung

Was eine geplante Aufgabe oder ein CI-Job braucht: maschinenlesbare Ergebnisse, eine Manipulationsprüfung, Aufräumen
alter Läufe und Exitcodes.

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

## Siehe auch

- [Ausgabe](output.de.md): wo `Summary.json` und `Manifest.sha256` geschrieben werden
- [Batch-Betrieb](batch.de.md): `-FailOnError`, `failOnFinding` und `keepRuns` für viele Ziele
- [Benachrichtigungen](notifications.de.md): eine geplante Aufgabe, die an Teams oder ein Ticketsystem meldet
- [Performance](performance.de.md): `Timings` in `Summary.json`
