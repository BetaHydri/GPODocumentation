# GPODocumentation

[English](README.md) | **Deutsch**

[![CI](https://github.com/BetaHydri/GPODocumentation/actions/workflows/ci.yml/badge.svg)](https://github.com/BetaHydri/GPODocumentation/actions/workflows/ci.yml)

PowerShell-Modul, das eine **revisionssichere Dokumentation der Active-Directory-Gruppenrichtlinien** erstellt
(Inventar, Verknüpfungen und Link-Order je OU, effektive Reihenfolge, Einstellungen, Change Log,
Backup/Rollback) und **GPOs vergleicht**, die GPOs, die auf zwei Server wirken (Remote-Abfrage vom Admin-Host), sowie **zwei Assessments im
Zeitverlauf** (was hat sich seit der letzten Dokumentation geändert). Es kann über ein Konto aus einem
Admin-Forest einen anderen Forest bzw. eine andere Domäne dokumentieren.

## Hauptfunktionen

- **Dokumentation** einer Domäne: Index mit Suche, eine Seite je GPO (mit Einstellungssuche), native Reports, Backup, CSV-Dateien, Change Log
  ([Ausgabe](docs/output.de.md))
- **Vergleichen** von zwei Assessments, zwei GPOs, GPOs aus Dateien und Baselines sowie den GPOs, die auf zwei Server wirken
  (Remote-Abfrage vom Admin-Host); was sich zwischen Läufen geändert hat, wird unabhängig von der Sprache des jeweiligen Laufs gefunden
  ([Vergleichen](docs/compare.de.md))
- **Deutsch oder Englisch**: `-Language en` schreibt die HTML-Seiten, den Benchmark-Bericht und die Finding-Texte auf Englisch (Standard `de`)
  ([Ausgabe](docs/output.de.md#sprache-der-erzeugten-seiten))
- **Sicherheits- und Hygiene-Prüfungen** (`cpassword`, Delegation, hängende Links) und Einstellungskonflikte
  ([Prüfungen](docs/findings.de.md))
- **Registry-Werte** (Schlüssel, Wertname, Typ, Daten) Administrativer Vorlagen ([Einstellungen](docs/settings.de.md))
- **Wirksame Richtlinie** eines Computers oder Benutzers aus dem AD: Sicherheitsfilterung (Gruppen, Deny), WMI-Filter, deaktivierte Bereiche
  ([Wirksame Richtlinie](docs/effective-policy.de.md))
- **Security-Benchmark** für Domain Controller und Member Server (Microsoft-Baseline, CIS, STIG, BSI IT-Grundschutz mit Anforderungs-IDs
  oder eigene Baseline), bewertet in einem HTML-Bericht und CSV-Dateien für Excel; optional mit dem tatsächlichen Zustand jedes Systems (`-ReadSystemState`) ([Security-Benchmark](docs/benchmark.de.md))
- **Anderer Forest oder andere Domäne** mit einem Admin-Forest-Konto; mit `-Forest` der ganze Forest mit allen Child-Domänen
  ([Cross-Forest](docs/cross-forest.de.md))
- **Batch-Betrieb**: mehrere Domänen und Forests von einem Admin-Host mit einer JSON-Datei
  ([Batch-Betrieb](docs/batch.de.md))
- **Benachrichtigungen** an Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk oder einen beliebigen Webhook
  ([Benachrichtigungen](docs/notifications.de.md))
- **Wer hat eine GPO geändert**, wann und auf welchem DC ([Änderungsherkunft](docs/change-origin.de.md))
- **Integrität und Aufräumen**: `Summary.json`, SHA-256-Manifest, `-KeepRuns`
  ([Automatisierung](docs/automation.de.md))
- **Performance-Schalter** für große Forests ([Performance](docs/performance.de.md))

## Screenshots

Berichte aus einer Testumgebung (deutsch, der Standard; mit `-Language en` entstehen sie auf Englisch):

| Dokumentationsindex (`index.html`) | Security-Benchmark (`SecurityBenchmark.html`) |
| --- | --- |
| [![Dokumentationsindex mit Scope, Inventar, Hinweisen und Verknüpfungen je Domäne, OU und Site](docs/images/documentation-index.png)](docs/output.de.md) | [![Security-Benchmark mit angehefteter Filterleiste, Ergebnismatrix, Scorecards und Details](docs/images/benchmark-report.png)](docs/benchmark.de.md#ausgabe) |

Weiteres: [eine Seite je GPO](docs/output.de.md#ausgabe-von-new-gpodocumentation).

## Neu

Änderungen seit dem letzten Release (Einzelheiten im [Änderungsprotokoll](CHANGELOG.md)):

| Neu | Beispiel | Dokumentation |
| --- | --- | --- |
| **Die ganze Dokumentation auf Englisch**: Index, GPO-Seiten, Benchmark-Bericht und Finding-Texte; der Vergleich von Läufen ist von der Sprache nicht betroffen | `New-GPODocumentation -Language en` (Batch: `"language": "en"`) | [Ausgabe](docs/output.de.md#sprache-der-erzeugten-seiten) |
| Englische Berichte für die Vergleichsbefehle | `Compare-GPODocumentation -DomainPath D:\Docs\customer.local -Language en` | [Vergleichen](docs/compare.de.md#änderungen-zwischen-läufen-und-die-sprache) |
| Benchmark-Bericht: Filterknöpfe **Profil** und **System**; die Status-Zahlen folgen der Auswahl, statt alle Profile zu addieren | `SecurityBenchmark.html` öffnen | [Ausgabe](docs/benchmark.de.md#ausgabe) |
| `Invoke-GPOSecurityBenchmark` hat die Parametersätze `Run` (offline, `-RunPath`) und `Live` | `Get-Help Invoke-GPOSecurityBenchmark` | [Offline-Lauf oder Live-Abfrage](docs/benchmark.de.md#offline-lauf-oder-live-abfrage) |
| Der Benchmark liest den **tatsächlichen Zustand jedes Systems** (`secedit`, `auditpol`, Registry, Dienste) und vergleicht ihn mit dem GPO-Ergebnis (`Confirmed`, `Drift`, `SystemBetter`, `Gap`); braucht lokalen Admin und WinRM je System | `Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -ReadSystemState` | [Systemzustand lesen](docs/benchmark.de.md#systemzustand-lesen) |
| Dasselbe für einen Server einer anderen Domäne mit einem Admin-Konto | `Invoke-GPOSecurityBenchmark -Domain child.corp.local -Server dc1.child.corp.local -Computer SRV07 -ReadSystemState -Credential (Get-Credential)` | [Security-Benchmark](docs/benchmark.de.md) |
| Benchmark-Bericht: **Filterleiste oben angeheftet** beim Scrollen, Tabellenköpfe darunter, Score-Farben bleiben beim Überfahren, Legende eingeklappt | `SecurityBenchmark.html` öffnen | [Ausgabe](docs/benchmark.de.md#ausgabe) |
| Mehr **bekannte SIDs mit Namen** in Benutzerrechten (zum Beispiel `S-1-5-32-554` = Pre-Windows 2000 Compatible Access) | Spalte „Ist“ der Recht-Prüfungen | [Security-Benchmark](docs/benchmark.de.md) |

## Benchmark-Profile im Überblick

Der Security-Benchmark bewertet gegen diese Profile (`-Profile MS-Baseline, CIS-L1, STIG`; Einzelheiten unter [Security-Benchmark](docs/benchmark.de.md#profile-und-quellen)):

| Profil | Herkunft | Charakter |
| --- | --- | --- |
| `MS-Baseline` (Standard) | Microsoft Security Baselines | Microsofts eigene Empfehlung je Windows-Server-Version |
| `CIS-L1` | CIS Benchmarks, Level 1 | Basis-Härtung, geringes Betriebsrisiko |
| `CIS-L2` | CIS Benchmarks, Level 2 | Hoher Schutzbedarf, strenger (enthält Level 1) |
| `STIG` | DISA STIG (US-Verteidigungsministerium) | Streng, verbindlich für US-Behörden |
| `BSI` | BSI IT-Grundschutz (SYS.1.2.3, APP.2.2) | Überwiegend Prozessanforderungen; GPO-Prüfungen plus Anforderungssicht |
| importierte Baseline | `-BaselinePath` (GPO-Backups) | Erwartet genau die Werte der Baseline |

Der eingebaute Katalog ist ein kuratierter Startersatz und eine technische Vorprüfung, kein zertifiziertes CIS- oder STIG-Audit.

## Voraussetzungen

- PowerShell 5.1 oder 7
- RSAT: Module `GroupPolicy` und `ActiveDirectory`
- Leserechte auf alle GPOs; `Compare-GPODocumentation` arbeitet offline auf den CSV-Dateien zweier Läufe

Details: [Erste Schritte](docs/getting-started.de.md).

## Schnellstart

```powershell
# Aus der PowerShell Gallery installieren (später aktualisieren mit Update-Module GPODocumentation)
Install-Module GPODocumentation -Scope CurrentUser
Import-Module GPODocumentation
# Stattdessen aus einem Klon dieses Repositorys: Import-Module .\GPODocumentation.psd1

# Komplette Dokumentation (Index, eine Seite je GPO, native Reports, Backup, CSV, Change Log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# Dazu der Security-Benchmark (Microsoft-Baseline und BSI) als eigener HTML-Bericht mit Score
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Benchmark -BenchmarkProfile MS-Baseline, BSI

# Ganzer Forest mit allen Child-Domänen (ohne -Forest nur die Domäne des Servers)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Forest
# Was hat sich seit dem letzten Assessment geändert? (vergleicht die beiden neuesten Läufe)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Mehrere Domänen und Forests von einem Admin-Host
Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError
```

## Dokumentation

Die Dokumentation hat je Thema ein Dokument in [docs/](docs/README.de.md), jeweils auf Deutsch und Englisch
(englische Dateien ohne `.de` im Namen).

| Thema | Dokument |
| --- | --- |
| Übersicht und Ablaufdiagramm | [docs/README.de.md](docs/README.de.md) |
| Voraussetzungen, Schnellstart, welcher Befehl für welche Aufgabe | [Erste Schritte](docs/getting-started.de.md) |
| Dateien und Ordner eines Laufs | [Ausgabe](docs/output.de.md) |
| Assessments, GPOs, Dateien, Server vergleichen | [Vergleichen](docs/compare.de.md) |
| Andere Domäne oder anderer Forest | [Cross-Forest](docs/cross-forest.de.md) |
| Viele Domänen von einem Host | [Batch-Betrieb](docs/batch.de.md) |
| Webhooks und Ticketsysteme | [Benachrichtigungen](docs/notifications.de.md) |
| Wer hat eine GPO geändert | [Änderungsherkunft](docs/change-origin.de.md) |
| Was kostet Zeit | [Performance](docs/performance.de.md) |
| `GPOMetadata.csv` | [Manuelle Felder](docs/metadata.de.md) |
| Sicherheitsprüfungen und Konflikte | [Prüfungen](docs/findings.de.md) |
| Registry-Werte und Kommentare | [Einstellungen](docs/settings.de.md) |
| Welche GPOs auf einen Computer oder Benutzer wirken (Sicherheitsfilterung, WMI-Filter) | [Wirksame Richtlinie](docs/effective-policy.de.md) |
| Security-Benchmark: Score und Bericht zur Härtung | [Security-Benchmark](docs/benchmark.de.md) |
| `Summary.json`, Manifest, Aufräumen | [Automatisierung](docs/automation.de.md) |
| Konsolenausgabe und Eingabeprüfung | [Konsole und Eingabeprüfung](docs/console-and-validation.de.md) |
| Befehle, Hinweise, Tests | [Referenz](docs/reference.de.md) |

## Änderungsprotokoll

Die Versionshistorie steht in [CHANGELOG.md](CHANGELOG.md).

## Lizenz

[MIT](LICENSE). Bereitgestellt ohne Gewährleistung. Zuerst in einer Testumgebung ausprobieren; das Modul liest nur aus
AD und GPOs (`Backup-GPO` schreibt in den Ausgabeordner), läuft aber mit den Rechten des angegebenen Kontos.
