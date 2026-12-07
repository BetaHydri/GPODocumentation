# Referenz: Befehle, Hinweise und Tests

[English](reference.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Referenz

Alle exportierten Befehle mit dem Dokument, das sie erklärt, die allgemeinen Hinweise und wie man die Tests ausführt.

## Befehlsübersicht

Hauptbefehle (alle mit Hilfe im Quelltext: `Get-Help <Befehl> -Full`):

| Befehl | Zweck | Dokument |
| --- | --- | --- |
| `New-GPODocumentation` | Dokumentiert eine Domäne: Index, GPO-Seiten, CSV-Dateien, Backup, Change Log | [Ausgabe](output.de.md) |
| `Invoke-GPODocumentationBatch` | Dokumentiert mehrere Domänen / Forests von einem Admin-Host (JSON-Konfiguration, Geheimnis-Verweise) und meldet jede an ein Ticketsystem | [Batch-Betrieb](batch.de.md) |
| `Compare-GPODocumentation` | Vergleicht zwei Dokumentationsläufe (was hat sich geändert?) | [Vergleichen](compare.de.md) |
| `Compare-GPO` | Vergleicht zwei GPOs einer Domäne | [Vergleichen](compare.de.md) |
| `Compare-GPOReportFile` | Vergleicht zwei GPOs offline aus Report-XML-Dateien oder Backup-Ordnern | [Vergleichen](compare.de.md) |
| `Compare-GroupPolicySettings` | Vergleicht die angewendeten GPOs zweier Member-Server | [Vergleichen](compare.de.md) |
| `Get-EmptyGPO` | Findet GPOs ohne Einstellungen (verknüpfte ohne Wirkung) | [Vergleichen](compare.de.md) |
| `Get-GPOSettingConflict` | Einstellungen, die in GPOs desselben Containers unterschiedlich gesetzt sind | [Prüfungen](findings.de.md) |
| `Get-GPOCpassword` | SYSVOL-Scan auf GPP-`cpassword` (MS14-025) | [Prüfungen](findings.de.md) |
| `Get-GPORegistryPolicy` | Liest eine `registry.pol` (Schlüssel, Wertname, Typ, Daten) | [Einstellungen](settings.de.md) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | SHA-256-Manifest eines Laufs prüfen bzw. schreiben | [Automatisierung](automation.de.md) |
| `Remove-GPOOldRun` | Löscht alte Läufe, behält die neuesten n | [Automatisierung](automation.de.md) |
| `Send-GPODocumentationNotification` | Sendet Änderungen und neue kritische Findings an Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk oder einen beliebigen JSON-Webhook | [Benachrichtigungen](notifications.de.md) |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Konsolenübersichten vorhandener Ergebnisse | [Konsole und Eingabeprüfung](console-and-validation.de.md) |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Ermittlung der Zieldomäne und alternative Netzwerk-Anmeldedaten | [Cross-Forest](cross-forest.de.md) |

Bausteine (zur Wiederverwendung und für die Tests exportiert): `Get-GPOInventory`, `Get-GPOContainerInventory`,
`Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertFrom-GPOReportXml`, `Export-GPOReportSet`, `Backup-GPOSet`,
`ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOFinding`, `Get-GPOSettingRow`, `Compare-GPOSettingRow`,
`Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-AppliedGroupPolicies`,
`Get-GroupPolicySettings`, `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`,
`Import-GPOMetadata`, `Update-GPOMetadataFile`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`,
`Get-GPOChangeActor`, `Add-GPOChangeOrigin`, `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState`,
`Read-GPOBatchConfig`, `Resolve-GPOBatchReference`, `Import-GPORun`,
`Compare-GPORunData`, `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `New-GPORunComparePage`,
`ConvertTo-SafeFileName`, `Write-Utf8File`.

Die Versionshistorie steht in [CHANGELOG.md](../CHANGELOG.md). Eine Beispielkonfiguration für den Batch-Betrieb steht in
[Examples/batch-config.sample.json](../Examples/batch-config.sample.json).

## Hinweise

- Felder, die AD nicht kennt (Verantwortlicher, Zweck, Test, Freigabe), stammen aus `GPOMetadata.csv`. Für neue GPOs
  werden automatisch Zeilen angelegt, vorhandene Einträge werden nie überschrieben (siehe
  [Manuelle Felder](metadata.de.md)).
- Der Change Log erfasst, *was* sich seit dem letzten Lauf geändert hat. `RecordedBy` ist das Konto, das die
  Dokumentation erzeugt hat; *wann*, *wo* und (optional) *von wem* eine Änderung gemacht wurde, steht in `ChangedAt`,
  `ChangedOnDc` und `ChangedBy` (siehe „Wer hat eine GPO geändert?“ unter [Änderungsherkunft](change-origin.de.md)).
- „Erstellt von“ ist der Owner der GPO.
- Die effektive Reihenfolge berücksichtigt Enforced und Block Inheritance. Sicherheitsfilterung, WMI-Filter und
  Site-Links fließen nicht in die Berechnung ein.
- Einstellungswerte werden generisch abgeflacht (`Pfad=Wert`), damit jeder Erweiterungstyp abgedeckt ist. Für die
  formatierte Ansicht den nativen Report verwenden.

## Tests

```powershell
.\tools\Invoke-Tests.ps1            # installiert bei Bedarf Pester 5.7.1 und PSScriptAnalyzer, führt alle Tests aus, Exitcode 1 bei Fehlern
Invoke-Pester -Path .\GPODocumentation.Tests.ps1, .\GPODocumentation.Contract.Tests.ps1, .\GPODocumentation.Batch.Tests.ps1
```

Jeder Push und jeder Pull Request führt die Tests unter PowerShell 7 und unter Windows PowerShell 5.1 aus (GitHub
Actions, [ci.yml](../.github/workflows/ci.yml)) und prüft die Dokumentationslinks (`tools/Test-DocLinks.ps1`: relative
Links und das deutsche/englische Gegenstück jedes Dokuments).

- `GPODocumentation.Tests.ps1`: Unit-Tests der Logik (Parsing, Vergleich, Rendering, Validierung).
- `GPODocumentation.Batch.Tests.ps1`: Batch-Betrieb (JSON-Konfiguration, Geheimnis-Verweise, Ziele, Benachrichtigungen).
- `GPODocumentation.Contract.Tests.ps1`: schützt davor, `GroupPolicy`-/`ActiveDirectory`-Cmdlets mit nicht
  existierenden Parametern aufzurufen. Eine statische Prüfung parst das Modul und gleicht jeden benannten und
  gesplatteten Parameter mit dem echten Cmdlet ab (oder mit der dokumentierten Parameterliste, wenn RSAT fehlt).
  End-to-End-Tests lassen die komplette Dokumentation, beide Vergleiche und `Get-EmptyGPO` gegen Mocks laufen, die die
  echten Parametersätze behalten und bei jeder Warnung fehlschlagen. Weder RSAT noch eine Domäne sind nötig.

## Siehe auch

- [Dokumentationsübersicht](README.de.md)
- [Versionshistorie](../CHANGELOG.md)
- [Lizenz](../LICENSE)
