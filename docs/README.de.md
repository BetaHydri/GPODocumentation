# GPODocumentation: Dokumentation

[English](README.md) | Deutsch

[Projekt-README](../README.de.md) > Dokumentationsübersicht

GPODocumentation ist ein PowerShell-Modul, das eine **revisionssichere Dokumentation der Active-Directory-
Gruppenrichtlinien** erstellt (Inventar, Verknüpfungen und Link-Order je OU, effektive Reihenfolge, Einstellungen,
Change Log, Backup/Rollback) und **GPOs vergleicht**, die GPOs, die auf zwei Server wirken (Remote-Abfrage vom Admin-Host), sowie **zwei Assessments im
Zeitverlauf**. Diese Übersicht zeigt, wie die Teile zusammenhängen und welches Dokument Sie brauchen.

## Gesamtablauf

```mermaid
flowchart TD
    subgraph SRC["Quellen"]
        AD["Active Directory<br/>Module GroupPolicy und ActiveDirectory"]
        SYSVOL["SYSVOL<br/>registry.pol und GPP-Dateien"]
        REPL["Replikationsmetadaten"]
        EVT["Security-Log Ereignis 5136<br/>optional"]
    end

    subgraph RUN["New-GPODocumentation"]
        S1["1 Inventar"] --> S2["2 Verknüpfungen und Link-Order"]
        S2 --> S3["3 Native Reports"]
        S3 --> S4["4 Backup"]
        S4 --> S5["5 Änderungserkennung"]
        S5 --> S6["6 Sicherheitsprüfungen, Registry-Werte, Konflikte"]
        S6 --> S7["7 Seiten, CSV, Summary, Manifest"]
    end

    subgraph OUT["Ausgaben"]
        O1["index.html"]
        O2["GPO-Seiten"]
        O3["CSV-Dateien"]
        O4["Summary.json"]
        O5["Manifest.sha256"]
        O6["Backup"]
        O7["ChangeLog.csv"]
    end

    subgraph NEXT["Folgeschritte"]
        F1["Compare-GPODocumentation<br/>was hat sich zwischen zwei Läufen geändert"]
        F2["Send-GPODocumentationNotification<br/>Teams, Slack, Ticketsysteme"]
        F3["Invoke-GPODocumentationBatch<br/>führt New-GPODocumentation je Ziel aus und benachrichtigt"]
    end

    SRC --> RUN
    RUN --> OUT
    OUT --> NEXT
```

## Dokumente

### Erste Schritte

| Dokument | Beschreibung |
| --- | --- |
| [Erste Schritte](getting-started.de.md) | Voraussetzungen, Schnellstart und eine Tabelle „Ich möchte ... Befehl ... Dokument“ |

### Dokumentieren

| Dokument | Beschreibung |
| --- | --- |
| [Ausgabe](output.de.md) | Ordnerstruktur und Dateien, die `New-GPODocumentation` schreibt, Inhalt einer GPO-Seite |
| [Manuelle Felder](metadata.de.md) | `GPOMetadata.csv`: Verantwortlicher, Zweck, Test und Freigabe einer GPO |
| [Prüfungen](findings.de.md) | Sicherheits- und Hygiene-Prüfungen und Einstellungskonflikte |
| [Einstellungen](settings.de.md) | Registry-Werte (Schlüssel, Wertname, Typ, Daten) und Kommentare |
| [Automatisierung](automation.de.md) | `Summary.json`, `Manifest.sha256`, `-KeepRuns`, `-FailOnFinding` |
| [Cross-Forest](cross-forest.de.md) | Eine andere Domäne oder einen anderen Forest mit einem Admin-Forest-Konto dokumentieren |

### Vergleichen

| Dokument | Beschreibung |
| --- | --- |
| [Vergleichen](compare.de.md) | Zwei Assessments, zwei GPOs, GPOs aus Dateien und Baselines, zwei Server, GPOs ohne Einstellungen |
| [Wirksame Richtlinie](effective-policy.de.md) | Welche GPOs auf einen Computer oder Benutzer wirken: Sicherheitsfilterung (Gruppen), WMI-Filter, deaktivierte Bereiche |
| [Security-Benchmark](benchmark.de.md) | Score und Bericht zur Härtung von Domain Controllern und Member Servern (Microsoft-Baseline, CIS, STIG, eigene Baseline), CSV-Dateien für Excel; welche Baseline zu welcher Windows-Version passt, `New-GPOBenchmarkCatalog` und wie Baselines und STIGs aktuell bleiben |

### Betrieb im großen Maßstab

| Dokument | Beschreibung |
| --- | --- |
| [Batch-Betrieb](batch.de.md) | Mehrere Domänen und Forests von einem Admin-Host mit einer JSON-Datei |
| [Benachrichtigungen](notifications.de.md) | Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk und beliebige JSON-Webhooks |
| [Änderungsherkunft](change-origin.de.md) | Wer hat eine GPO wann und auf welchem Domänencontroller geändert |
| [Performance](performance.de.md) | Was in einem Lauf Zeit kostet und was zuerst ausgeführt wird |

### Referenz

| Dokument | Beschreibung |
| --- | --- |
| [Konsole und Eingabeprüfung](console-and-validation.de.md) | Konsolenausgabe, `-Quiet` und die Prüfungen der Parameterwerte |
| [Referenz](reference.de.md) | Befehlsübersicht, Hinweise, Tests |

## Welches Dokument brauche ich?

| Szenario | Beginnen mit | Danach |
| --- | --- | --- |
| Einzelne Domäne, Dokumentation und Findings | [Erste Schritte](getting-started.de.md) | [Ausgabe](output.de.md), [Prüfungen](findings.de.md), [Manuelle Felder](metadata.de.md) |
| Kunde vor Ort: Member Server der Kundendomäne, Admin-Forest-Konto | [Cross-Forest](cross-forest.de.md) | [Ausgabe](output.de.md), [Vergleichen](compare.de.md) |
| Zentraler Admin-Host mit mehreren Domänen und Forests | [Batch-Betrieb](batch.de.md) | [Cross-Forest](cross-forest.de.md), [Automatisierung](automation.de.md) |
| Anbindung an Ticketsystem oder Chat | [Benachrichtigungen](notifications.de.md) | [Batch-Betrieb](batch.de.md) |
| Wer hat was geändert, und was hat sich seit dem letzten Assessment geändert | [Änderungsherkunft](change-origin.de.md) | [Vergleichen](compare.de.md) |
| Große Forests, Läufe dauern zu lange | [Performance](performance.de.md) | [Batch-Betrieb](batch.de.md), [Automatisierung](automation.de.md) |

## Siehe auch

- [Versionshistorie](../CHANGELOG.md)
- [Lizenz](../LICENSE)
