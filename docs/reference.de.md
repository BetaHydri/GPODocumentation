# Referenz: Befehle, Hinweise und Tests

[English](reference.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Referenz

Alle exportierten Befehle mit dem Dokument, das sie erklärt, die allgemeinen Hinweise und wie man die Tests ausführt.

## Befehlsübersicht

Das Modul exportiert 21 Befehle, nämlich die, die ein Administrator sinnvoll einzeln nutzt. Alle haben Hilfe im
Quelltext mit Beschreibung, Beispielen und Parameterbeschreibungen (`Get-Help <Befehl> -Full`; ein Test erzwingt das).
Einstellungskonflikte sind Teil jedes Laufs (`Conflicts.csv`, siehe [Prüfungen](findings.de.md)) und kein eigener
Befehl.

Alle Befehle laufen auf dem Host, auf dem du sie startest (dein Admin-Host), und fragen Domänencontroller oder Server
aus der Ferne ab; auf den Servern wird nichts installiert oder ausgeführt. `Compare-GPOReportFile`,
`Compare-GPODocumentation`, `Get-GPORegistryPolicy`, `Test-GPODocumentationIntegrity`, `Show-*` und `Remove-GPOOldRun`
arbeiten nur mit lokalen Dateien und brauchen keine Domäne. Details zu den Vergleichsbefehlen:
[Vergleichen](compare.de.md).

| Befehl | Zweck | Dokument |
| --- | --- | --- |
| `New-GPODocumentation` | Dokumentiert eine Domäne: Index, GPO-Seiten, CSV-Dateien, Backup, Change Log | [Ausgabe](output.de.md) |
| `Invoke-GPODocumentationBatch` | Dokumentiert mehrere Domänen / Forests von einem Admin-Host (JSON-Konfiguration, Geheimnis-Verweise) und meldet jede an ein Ticketsystem | [Batch-Betrieb](batch.de.md) |
| `Compare-GPODocumentation` | Vergleicht zwei Dokumentationsläufe (was hat sich geändert?) | [Vergleichen](compare.de.md) |
| `Compare-GPO` | Vergleicht zwei GPOs einer Domäne | [Vergleichen](compare.de.md) |
| `Compare-GPOReportFile` | Vergleicht zwei GPOs offline aus Report-XML-Dateien oder Backup-Ordnern | [Vergleichen](compare.de.md) |
| `Compare-GroupPolicySettings` | Vergleicht die Einstellungen der GPOs, die auf zwei Member-Server einer Domäne wirken; läuft auf deinem Admin-Host und fragt die Server aus der Ferne ab (RSoP), liest die Einstellungen vom Domänencontroller | [Vergleichen](compare.de.md) |
| `Get-EmptyGPO` | Findet GPOs ohne Einstellungen (verknüpfte ohne Wirkung) | [Vergleichen](compare.de.md) |
| `Get-GPOCpassword` | SYSVOL-Scan auf GPP-`cpassword` (MS14-025) | [Prüfungen](findings.de.md) |
| `Get-GPORegistryPolicy` | Liest eine `registry.pol` (Schlüssel, Wertname, Typ, Daten) | [Einstellungen](settings.de.md) |
| `Get-GPOEffectivePolicy` | Zeigt, welche GPOs auf Computer oder Benutzer wirken, mit Sicherheitsfilterung (Gruppen, Deny), deaktivierten Bereichen und WMI-Filtern; aus dem AD, ohne Zugriff auf den Client | [Wirksame Richtlinie](effective-policy.de.md) |
| `Invoke-GPOSecurityBenchmark` | Bewertet die Härtung von Domain Controllern und Member Servern gegen Microsoft-Baseline, CIS, STIG oder eine importierte Baseline; Score und Note, HTML-Bericht, CSV-Dateien für Excel; mit `-ReadSystemState` auch der tatsächliche Zustand jedes Systems (`secedit`, `auditpol`) | [Security-Benchmark](benchmark.de.md) |
| `New-GPOBenchmarkCatalog` | Wandelt eine Microsoft-Baseline (GPO-Backups), eine DISA-STIG (XCCDF oder ZIP) oder die wirksame Richtlinie einer OU in einem Dokumentationslauf (Kunden-Baseline) in eine Katalogdatei für `-CatalogPath` um; listet die STIG-Regeln, die sich mit Gruppenrichtlinien nicht prüfen lassen | [Benchmarks aktuell halten](benchmark.de.md#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | SHA-256-Manifest eines Laufs prüfen bzw. schreiben | [Automatisierung](automation.de.md) |
| `Remove-GPOOldRun` | Löscht alte Läufe, behält die neuesten n | [Automatisierung](automation.de.md) |
| `Send-GPODocumentationNotification` | Sendet Änderungen und neue kritische Findings an Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk oder einen beliebigen JSON-Webhook | [Benachrichtigungen](notifications.de.md) |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Konsolenübersichten vorhandener Ergebnisse | [Konsole und Eingabeprüfung](console-and-validation.de.md) |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Ermittlung der Zieldomäne und alternative Netzwerk-Anmeldedaten | [Cross-Forest](cross-forest.de.md) |

### Interne Funktionen (nicht exportiert)

Alles andere sind interne Bausteine und werden nicht exportiert; `Get-Command -Module GPODocumentation` zeigt nur die
Befehle oben. Sie sind für Entwickler gedacht; die Tests erreichen sie über `Tests/GPODocumentation.TestHelper.ps1` und
`InModuleScope`. Wer wirklich eine braucht, ruft sie mit `& (Get-Module GPODocumentation) { <Funktion> ... }` auf.

| Gruppe | Funktionen | Zweck |
| --- | --- | --- |
| Datenerfassung | `Get-GPOInventory`, `Get-GPOContainerInventory`, `Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOWmiFilterInventory`, `ConvertFrom-GPOWmiFilterRule` | GPOs, Verknüpfungen, Verknüpfungsziele (Domäne, OUs, Sites) und WMI-Filter lesen; effektive Reihenfolge berechnen |
| Wirksame Richtlinie | `Get-GPOComputerContext`, `Get-GPOUserContext`, `Test-GPOSecurityFilter`, `Test-GPOWmiFilter`, `Get-GPOAppliedPolicy`, `Invoke-GPOEffectivePolicyCore` | Token-Gruppen eines Computers oder Benutzers, Sicherheitsfilterung, Auswertung von WMI-Filtern, GPOs, die auf einen Computer oder Benutzer wirken |
| Security-Benchmark | `Get-GPOBenchmarkCatalog`, `ConvertFrom-GPOBaseline`, `ConvertFrom-GPOStig`, `ConvertTo-GPOBenchmarkCatalogDocument`, `Import-GPOBenchmarkDeviation`, `ConvertTo-GPOBenchmarkSetting`, `Get-GPOBenchmarkEffectiveSetting`, `Test-GPOBenchmarkExpectation`, `Get-GPOOuPolicy`, `Invoke-GPOBenchmarkTarget`, `Invoke-GPOBenchmarkAssessment`, `Invoke-GPOBenchmarkCore`, `Invoke-GPOBenchmarkForRun`, `Get-GPOBenchmarkScore`, `New-GPOBenchmarkPage`, `Write-GPOBenchmarkFile`, `Get-GPOSidDisplayName` | Katalog- und Baseline-Import, normalisierte Einstellungen, Auswertung, Scores, Bericht und CSV-Dateien, SID-Namen |
| Systemzustand | `Get-GPOSystemState`, `Get-GPOSystemStateRequest`, `ConvertFrom-GPOSecedit`, `ConvertFrom-GPOAuditpol`, `ConvertTo-GPOSystemState`, `Add-GPOBenchmarkSystemResult` | `-ReadSystemState`: `secedit`, `auditpol /backup`, Registry und Dienste eines Systems lesen, sprachunabhängig auswerten, mit dem GPO-Ergebnis vergleichen |
| Reports und Backup | `Export-GPOReportSet`, `ConvertFrom-GPOReportXml`, `Backup-GPOSet` | Native HTML-/XML-Reports, Report-Parsing, GPO-Backup |
| Einstellungen | `Get-GPOSettingRow`, `Compare-GPOSettingRow`, `Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-GroupPolicySettings`, `Get-AppliedGroupPolicies` | Einstellungen abflachen und vergleichen, Registry-Werte lesen (auch parallel), Remote-RSoP: welche GPOs auf einen Server wirken |
| Analyse | `Get-GPOFinding`, `Get-GPOSettingConflict` | Sicherheits-Findings und Einstellungskonflikte |
| Snapshot und Change Log | `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`, `Get-GPOChangeActor`, `Add-GPOChangeOrigin` | Änderungserkennung zwischen Läufen und Herkunft einer Änderung |
| Manuelle Felder | `Import-GPOMetadata`, `Update-GPOMetadataFile` | `GPOMetadata.csv` lesen und pflegen |
| Laufvergleich | `Import-GPORun`, `Compare-GPORunData`, `New-GPORunComparePage` | Zwei Läufe laden und vergleichen |
| Benachrichtigungen | `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState` | Meldungen und Payloads bauen, Dedup-Gedächtnis |
| Batch | `Read-GPOBatchConfig`, `Resolve-GPOBatchReference` | JSON-Konfiguration prüfen, Geheimnis-Verweise auflösen |
| HTML-Ausgabe | `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `Get-GPOText`, `Get-GPOBenchmarkText` | Seiten rendern; die Texte beider Sprachen (`-Language` `de` oder `en`) stehen in zwei Tabellen |
| Helfer | `ConvertTo-SafeFileName`, `Write-Utf8File`, `Assert-*` | Dateinamen, UTF-8-Ausgabe, Eingabeprüfung |

Die Versionshistorie steht in [CHANGELOG.md](../CHANGELOG.md). Beispiele: die Konfiguration für den Batch-Betrieb
[Examples/batch-config.sample.json](../Examples/batch-config.sample.json), das Abweichungsregister
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv) und die Umwandlung einer STIG und einer Microsoft-Baseline in Kataloge mit der Bewertung eines Laufs
[Examples/New-BenchmarkCatalogs.sample.ps1](../Examples/New-BenchmarkCatalogs.sample.ps1) und die Kunden-Baseline aus der wirksamen Richtlinie
[Examples/New-CustomerBaselineCatalog.sample.ps1](../Examples/New-CustomerBaselineCatalog.sample.ps1).

## Hinweise

- Felder, die AD nicht kennt (Verantwortlicher, Zweck, Test, Freigabe), stammen aus `GPOMetadata.csv`. Für neue GPOs
  werden automatisch Zeilen angelegt, vorhandene Einträge werden nie überschrieben (siehe
  [Manuelle Felder](metadata.de.md)).
- Der Change Log erfasst, *was* sich seit dem letzten Lauf geändert hat. `RecordedBy` ist das Konto, das die
  Dokumentation erzeugt hat; *wann*, *wo* und (optional) *von wem* eine Änderung gemacht wurde, steht in `ChangedAt`,
  `ChangedOnDc` und `ChangedBy` (siehe „Wer hat eine GPO geändert?“ unter [Änderungsherkunft](change-origin.de.md)).
- GPOs lassen sich nur mit **Domäne, OUs und Sites** verknüpfen, nicht mit anderen AD-Containern wie `CN=Users`. Das
  Tool nennt diese drei daher *Verknüpfungsziele* (nicht „Container“); nur sie werden gelesen.
- „Erstellt von“ ist der Owner der GPO.
- Parametersätze gibt es dort, wo ein Befehl sich ausschließende Betriebsarten hat: `Compare-GPODocumentation` (`Runs` / `Latest`) und
  `Invoke-GPOSecurityBenchmark` (`Run` / `Live`). `New-GPODocumentation` hat bewusst keine: `-Forest` und `-Benchmark` sind unabhängige Optionen, die sich
  kombinieren lassen; Parametersätze könnten das nur mit Pflicht-Schaltern ausdrücken, und ein Pflicht-Schalter lässt PowerShell in einem unbeaufsichtigten Lauf
  *nachfragen*. Die Abhängigkeiten (`-ExcludeDomain` braucht `-Forest`, die Benchmark-Parameter brauchen `-Benchmark`) werden daher zur Laufzeit mit klarer Meldung geprüft.
- Die HTML-Seiten und die Finding-Texte gibt es auf Deutsch und Englisch (`-Language`, siehe [Ausgabe](output.de.md#sprache-der-erzeugten-seiten)). Die Daten, die die
  Änderungserkennung liest, sind sprachneutral, siehe [Vergleichen](compare.de.md#änderungen-zwischen-läufen-und-die-sprache).
- Die effektive Reihenfolge berücksichtigt Enforced und Block Inheritance. Sicherheitsfilterung, WMI-Filter und
  Site-Links fließen nicht in die Berechnung ein.
- Einstellungswerte werden generisch abgeflacht (`Pfad=Wert`), damit jeder Erweiterungstyp abgedeckt ist. Für die
  formatierte Ansicht den nativen Report verwenden.

## Tests

```powershell
.\tools\Invoke-Tests.ps1            # installiert bei Bedarf Pester 5.7.1 und PSScriptAnalyzer, führt alle Tests des Ordners Tests aus, Exitcode 1 bei Fehlern
Invoke-Pester -Path .\Tests\GPODocumentation.Tests.ps1, .\Tests\GPODocumentation.Contract.Tests.ps1, .\Tests\GPODocumentation.Batch.Tests.ps1
```

Jeder Push und jeder Pull Request führt die Tests unter PowerShell 7 und unter Windows PowerShell 5.1 aus (GitHub
Actions, [ci.yml](../.github/workflows/ci.yml)) und prüft die Dokumentationslinks (`tools/Test-DocLinks.ps1`: relative
Links und das deutsche/englische Gegenstück jedes Dokuments). Alle Testskripte liegen im Ordner [Tests](../Tests).

- `Tests/GPODocumentation.Tests.ps1`: Unit-Tests der Logik (Parsing, Vergleich, Rendering, Validierung).
- `Tests/GPODocumentation.Batch.Tests.ps1`: Batch-Betrieb (JSON-Konfiguration, Geheimnis-Verweise, Ziele, Benachrichtigungen).
- `Tests/GPODocumentation.EffectivePolicy.Tests.ps1`: Wirksame Richtlinie (Sicherheitsfilterung, WMI-Filter, Token-Gruppen).
- `Tests/GPODocumentation.Benchmark.Tests.ps1`: Security-Benchmark (Katalog, Auswertung, Score, Bericht, BSI-Sicht, Rekursion).
- `Tests/GPODocumentation.Catalog.Tests.ps1`: `New-GPOBenchmarkCatalog` (Umwandlung von Baseline und DISA-STIG, Liste der nicht umgewandelten Regeln, ZIP, Überschreibschutz, Namensprüfung).
- `Tests/GPODocumentation.SystemState.Tests.ps1`: `-ReadSystemState` (Parser für `secedit` und `auditpol` mit deutschen und englischen Beispielen, Konsistenz, Score, CSV und Bericht).
- `Tests/GPODocumentation.Language.Tests.ps1`: deutsche und englische Texte (gleiche Schlüssel, jeder Schlüssel genutzt), Seiten auf Englisch, Laufvergleich unabhängig von der Sprache.
- `Tests/GPODocumentation.ParameterSets.Tests.ps1`: Parametersätze von `Invoke-GPOSecurityBenchmark` und `Compare-GPODocumentation`, keine Befehle, die nachfragen.
- `Tests/GPODocumentation.Contract.Tests.ps1`: schützt davor, `GroupPolicy`-/`ActiveDirectory`-Cmdlets mit nicht
  existierenden Parametern aufzurufen. Eine statische Prüfung parst das Modul und gleicht jeden benannten und
  gesplatteten Parameter mit dem echten Cmdlet ab (oder mit der dokumentierten Parameterliste, wenn RSAT fehlt).
  End-to-End-Tests lassen die komplette Dokumentation, beide Vergleiche und `Get-EmptyGPO` gegen Mocks laufen, die die
  echten Parametersätze behalten und bei jeder Warnung fehlschlagen. Weder RSAT noch eine Domäne sind nötig.

## Release-Workflow (PowerShell Gallery)

`.github/workflows/publish.yml` veröffentlicht das Modul aus GitHub Actions im PowerShell Gallery. Der Workflow läuft,
wenn ein Versions-Tag (`v1.2.3`) gepusht wird, wiederholt als Gate die Tests unter PowerShell 7 und 5.1 sowie die
Dokumentationsprüfung (er nutzt dafür `ci.yml`), stellt das Modul bereit (`tools/Publish-GPODocumentation.ps1`: nur
Modul, Manifest, Lizenz, READMEs, Changelog, Doku und Beispiele) und veröffentlicht es nach der Genehmigung der Umgebung
`PSGallery`. Der Tag muss `ModuleVersion` im Manifest entsprechen, und eine Version, die es im Gallery schon gibt, wird
übersprungen; ein erneuter Lauf schadet also nicht. Ein manueller Start (Actions > Publish > Run workflow) testet und
stellt nur bereit, er veröffentlicht nie.

Einmalige Einrichtung im GitHub-Repository (Settings > Environments): die Umgebung `PSGallery` anlegen, sich selbst als
Genehmiger eintragen und das Umgebungs-Secret `PSGALLERY_API_KEY` (PowerShell-Gallery-API-Key, Scope "push new
packages and new package versions", Glob-Muster `GPODocumentation`) anlegen. Ablauf eines Releases: `ModuleVersion` und
Changelog erhöhen, Tests ausführen, committen, pushen, dann taggen (`git tag v1.2.3; git push origin v1.2.3`). Lokaler
Probelauf ohne Upload: `.\tools\Publish-GPODocumentation.ps1 -Tag v1.2.3`.

## Siehe auch

- [Dokumentationsübersicht](README.de.md)
- [Versionshistorie](../CHANGELOG.md)
- [Lizenz](../LICENSE)
