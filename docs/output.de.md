# Ausgabe von `New-GPODocumentation`

[English](output.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Ausgabe

Was `New-GPODocumentation` schreibt und wohin. Weiterführende Themen: [Vergleichen](compare.de.md),
[Manuelle Felder](metadata.de.md), [Automatisierung und Integrität](automation.de.md).

## Ordnerstruktur

```text
<OutputPath>\
`-- <Domäne>\
    |-- GPOMetadata.csv        manuell gepflegte Felder
    |-- ChangeLog.csv          zwischen Läufen erkannte Änderungen
    |-- State\                 Snapshots für die Änderungserkennung
    `-- <Lauf>\                zum Beispiel 20261207-153000
        |-- index.html
        |-- AllGPOs.html
        |-- GPOs\<Name>.html   eine Seite je GPO
        |-- Reports\           nativer Get-GPOReport als HTML und XML je GPO
        |-- Backup\            Backup-GPO -All
        |-- Inventory.csv, Links.csv, LinkTargets.csv, EffectivePolicy.csv
        |-- Settings.csv, RegistryValues.csv, Findings.csv, Conflicts.csv, Delegations.csv, Permissions.csv, WmiFilters.csv
        |-- SecurityBenchmark.html, BenchmarkResults.csv, BenchmarkScores.csv, BenchmarkRules.csv   nur mit -Benchmark
        |-- BenchmarkBsi.csv       nur mit -Benchmark und Profil BSI
        |-- Summary.json
        `-- Manifest.sha256
```

## Ausgabe von `New-GPODocumentation`

Die Indexseite eines Laufs (Scope, Inventar, Hinweise, Verknüpfungen je Domäne, OU und Site, Change Log):

![Dokumentationsindex eines Laufs](images/documentation-index.png)

| Pfad | Inhalt |
| --- | --- |
| `<OutputPath>\<Domäne>\<Lauf>\index.html` | Scope des Laufs (Forest, Domäne, DC, Konto), Inventar, Verknüpfungen und Link-Order je Domäne/OU/Site, effektive Reihenfolge, Change Log |
| `<Lauf>\GPOs\<Name>.html` | Eine Seite je GPO nach der Dokumentationsvorlage |
| `<Lauf>\Reports\` | Nativer `Get-GPOReport` als HTML und XML je GPO |
| `<Lauf>\AllGPOs.html` | Nativer Report aller GPOs |
| `<Lauf>\Backup\` | `Backup-GPO -All` (Wiederherstellungsbefehle stehen auf jeder GPO-Seite) |
| `<Lauf>\*.csv` | `Inventory`, `Links`, `LinkTargets`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<Lauf>\SecurityBenchmark.html`, `<Lauf>\Benchmark*.csv` | Nur mit `-Benchmark`: Score und Bericht zur Härtung sowie die flachen CSV-Dateien (siehe [Security-Benchmark](benchmark.de.md)) |
| `<OutputPath>\<Domäne>\GPOMetadata.csv` | Manuell gepflegt: Verantwortlicher, Zweck, betroffene Benutzer/Computer, Nebenwirkungen, Test, Freigabe |
| `<OutputPath>\<Domäne>\ChangeLog.csv` | Zwischen Läufen erkannte Änderungen (Einstellungen, Links, Status, WMI-Filter, Vererbung) |
| `<OutputPath>\<Domäne>\State\` | Snapshots für die Änderungserkennung |

Eine GPO-Seite enthält: allgemeine Informationen, Verknüpfung (OUs, Domäne, Sicherheitsfilterung, WMI-Filter,
Durchsetzung, Vererbungsblockade), Konfiguration nach Kategorien (Windows-Einstellungen,
Sicherheitseinstellungen, Administrative Vorlagen, Softwareinstallation, Skripts, Ordnerumleitung), Zweck,
Auswirkungen, Test und Freigabe, Change Log sowie Rollback.

![GPO-Seite der Default Domain Controllers Policy](images/gpo-page.png)

## Sprache der erzeugten Seiten

`New-GPODocumentation -Language en` schreibt alles auf Englisch, Standard ist `de` (Deutsch). `-Language` gilt für:

- die HTML-Seiten: `index.html`, eine Seite je GPO und den Benchmark-Bericht `SecurityBenchmark.html`,
- die Texte der Findings (`Findings.csv`, Tabelle **Hinweise** im Index, Benachrichtigungen),
- die Bezeichnungen im Change Log und die Anzeigenamen der Einstellungskategorien („Security settings“ statt „Sicherheitseinstellungen“).

Im Batch-Betrieb `"language": "en"` setzen ([Batch-Betrieb](batch.de.md)). `-BenchmarkLanguage` ändert nur die Sprache des Benchmark-Berichts, zum Beispiel
um den Bericht in einer englischen Dokumentation deutsch zu lassen.

Nicht übersetzt, damit die Daten zwischen Läufen vergleichbar bleiben: die Spaltennamen und Codes in den CSV-Dateien und in `Summary.json`, die in `Settings.csv`
gespeicherten Kategorienamen, die Spaltennamen von `GPOMetadata.csv` (die Datei, die Sie pflegen) und die Konsolentexte (immer englisch).
Was sich zwischen zwei Läufen geändert hat, wird unabhängig von der Sprache jedes Laufs gefunden, siehe [Vergleichen](compare.de.md#änderungen-zwischen-läufen-und-die-sprache).
Trotzdem je Domäne bei einer Sprache bleiben, weil die Texte der Findings in der Sprache des Laufs gespeichert werden.

## Eingabedatei des Benchmarks: das Abweichungsregister

Das Modul schreibt die oben genannten Benchmark-Dateien, liest aber auch eine Datei, die Sie selbst pflegen: das **Abweichungsregister**, eine CSV
mit bewussten Abweichungen vom Benchmark. Eine dort eingetragene Prüfung zählt als erfüllt und steht im Bericht als „Begründete Abweichung“ mit
Begründung und freigebender Person. Das Modul erzeugt oder überschreibt diese Datei nie; als Vorlage dient
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv).

```text
RuleId;Reason;Target;Profile;ApprovedBy;ExpiresOn
UR-014;Druckoperatoren brauchen Debug-Rechte für das Herstellerwerkzeug;SRV01;*;J. Mustermann;2027-06-30
```

```powershell
# Dokumentationslauf mit Benchmark und Abweichungsregister
New-GPODocumentation -OutputPath D:\Docs -Benchmark -DeviationFile D:\Docs\abweichungen.csv

# Einen vorhandenen Lauf mit dem Register erneut bewerten
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -DeviationFile D:\Docs\abweichungen.csv
```

Im Batch-Betrieb heißt der Schlüssel `deviationFile` ([Batch-Betrieb](batch.de.md)). Spalten und Regeln: [Abweichungsregister](benchmark.de.md#abweichungsregister).

## Siehe auch

- [Manuell gepflegte Felder](metadata.de.md) (`GPOMetadata.csv`)
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md) (`Findings.csv`, `Conflicts.csv`)
- [Registry-Werte und Kommentare](settings.de.md) (`RegistryValues.csv`)
- [Automatisierung, Integrität und Aufräumen](automation.de.md) (`Summary.json`, `Manifest.sha256`, `-KeepRuns`)
- [Wer hat eine GPO geändert?](change-origin.de.md) (`ChangeLog.csv`)
- [Security-Benchmark](benchmark.de.md) (`SecurityBenchmark.html`, `Benchmark*.csv`, Abweichungsregister)
