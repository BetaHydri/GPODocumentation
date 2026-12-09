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
        |-- Summary.json
        `-- Manifest.sha256
```

## Ausgabe von `New-GPODocumentation`

| Pfad | Inhalt |
| --- | --- |
| `<OutputPath>\<Domäne>\<Lauf>\index.html` | Scope des Laufs (Forest, Domäne, DC, Konto), Inventar, Verknüpfungen und Link-Order je Domäne/OU/Site, effektive Reihenfolge, Change Log |
| `<Lauf>\GPOs\<Name>.html` | Eine Seite je GPO nach der Dokumentationsvorlage |
| `<Lauf>\Reports\` | Nativer `Get-GPOReport` als HTML und XML je GPO |
| `<Lauf>\AllGPOs.html` | Nativer Report aller GPOs |
| `<Lauf>\Backup\` | `Backup-GPO -All` (Wiederherstellungsbefehle stehen auf jeder GPO-Seite) |
| `<Lauf>\*.csv` | `Inventory`, `Links`, `LinkTargets`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<OutputPath>\<Domäne>\GPOMetadata.csv` | Manuell gepflegt: Verantwortlicher, Zweck, betroffene Benutzer/Computer, Nebenwirkungen, Test, Freigabe |
| `<OutputPath>\<Domäne>\ChangeLog.csv` | Zwischen Läufen erkannte Änderungen (Einstellungen, Links, Status, WMI-Filter, Vererbung) |
| `<OutputPath>\<Domäne>\State\` | Snapshots für die Änderungserkennung |

Eine GPO-Seite enthält: allgemeine Informationen, Verknüpfung (OUs, Domäne, Sicherheitsfilterung, WMI-Filter,
Durchsetzung, Vererbungsblockade), Konfiguration nach Kategorien (Windows-Einstellungen,
Sicherheitseinstellungen, Administrative Vorlagen, Softwareinstallation, Skripts, Ordnerumleitung), Zweck,
Auswirkungen, Test und Freigabe, Change Log sowie Rollback.

## Siehe auch

- [Manuell gepflegte Felder](metadata.de.md) (`GPOMetadata.csv`)
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md) (`Findings.csv`, `Conflicts.csv`)
- [Registry-Werte und Kommentare](settings.de.md) (`RegistryValues.csv`)
- [Automatisierung, Integrität und Aufräumen](automation.de.md) (`Summary.json`, `Manifest.sha256`, `-KeepRuns`)
- [Wer hat eine GPO geändert?](change-origin.de.md) (`ChangeLog.csv`)
