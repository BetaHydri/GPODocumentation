# Erste Schritte

[English](getting-started.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Erste Schritte

Voraussetzungen, die ersten Befehle und eine Tabelle, die zeigt, welcher Befehl und welches Dokument zu welcher Aufgabe passt.

## Voraussetzungen

- PowerShell 5.1 oder 7
- RSAT: Gruppenrichtlinienverwaltung (Modul `GroupPolicy`) und Active-Directory-PowerShell (Modul `ActiveDirectory`)
- Leserechte auf alle GPOs (auch das Backup benötigt Leserechte auf die GPOs)
- `Compare-GPODocumentation` arbeitet offline auf den CSV-Dateien zweier Läufe und braucht weder RSAT noch AD-Zugriff

## Schnellstart

```powershell
# Aus der PowerShell Gallery installieren (später aktualisieren mit Update-Module GPODocumentation)
Install-Module GPODocumentation -Scope CurrentUser
Import-Module GPODocumentation
# Stattdessen aus einem Klon dieses Repositorys: Import-Module .\GPODocumentation.psd1

# Komplette Dokumentation (Index, eine Seite je GPO, native Reports, Backup, CSV, Change Log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# Was hat sich seit dem letzten Assessment geändert? (vergleicht die beiden neuesten Läufe)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Zwei GPOs vergleichen (HTML- und CSV-Report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# GPO-Einstellungen vergleichen, die auf zwei Server wirken (Remote-Abfrage, läuft einmal auf diesem Host)
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

Was der erste Befehl schreibt, steht unter [Ausgabe](output.de.md), die Vergleiche unter [Vergleichen](compare.de.md).

## Was möchte ich tun?

```mermaid
flowchart TD
    START["Was möchte ich tun?"]
    START --> DOC["Gruppenrichtlinien dokumentieren"]
    START --> CMP["Vergleichen"]
    START --> OPS["Regelmäßig ausführen und melden"]
    START --> CHK["Prüfen und aufräumen"]

    DOC --> DOC1["Eine Domäne oder den Member Server, auf dem ich bin"]
    DOC --> DOC2["Einen anderen Forest mit meinem Admin-Forest-Konto"]
    DOC --> DOC3["Mehrere Domänen und Forests von einem Admin-Host"]
    DOC1 --> CMD1["New-GPODocumentation<br/>siehe output.de.md"]
    DOC2 --> CMD2["New-GPODocumentation -Domain -Credential<br/>siehe cross-forest.de.md"]
    DOC3 --> CMD3["Invoke-GPODocumentationBatch<br/>siehe batch.de.md"]

    CMP --> CMP1["Was hat sich seit dem letzten Lauf geändert"]
    CMP --> CMP2["Zwei GPOs einer Domäne"]
    CMP --> CMP3["Eine GPO gegen Baseline oder Backup, offline"]
    CMP --> CMP4["GPOs, die auf zwei Server wirken<br/>Remote-Abfrage"]
    CMP1 --> CMD4["Compare-GPODocumentation<br/>siehe compare.de.md"]
    CMP2 --> CMD5["Compare-GPO<br/>siehe compare.de.md"]
    CMP3 --> CMD6["Compare-GPOReportFile<br/>siehe compare.de.md"]
    CMP4 --> CMD7["Compare-GroupPolicySettings<br/>siehe compare.de.md"]

    OPS --> OPS1["Änderungen an Teams oder ein Ticketsystem senden"]
    OPS --> OPS2["Herausfinden, wer eine GPO geändert hat"]
    OPS --> OPS3["Große Forests schneller machen"]
    OPS1 --> CMD8["Send-GPODocumentationNotification<br/>siehe notifications.de.md"]
    OPS2 --> CMD9["New-GPODocumentation -ResolveChangedBy<br/>siehe change-origin.de.md"]
    OPS3 --> CMD10["Skip-Schalter<br/>siehe performance.de.md"]

    CHK --> CHK1["GPOs ohne Einstellungen"]
    CHK --> CHK2["Läufe prüfen oder alte Läufe aufräumen"]
    CHK1 --> CMD11["Get-EmptyGPO<br/>siehe compare.de.md"]
    CHK2 --> CMD12["Test-GPODocumentationIntegrity, Remove-GPOOldRun<br/>siehe automation.de.md"]
```

| Ich möchte ... | Befehl | Dokument |
| --- | --- | --- |
| eine Domäne dokumentieren, oder die Domäne des Member Servers, auf dem ich angemeldet bin | `New-GPODocumentation` | [Ausgabe](output.de.md) |
| eine andere Domäne oder einen anderen Forest mit einem Admin-Forest-Konto dokumentieren | `New-GPODocumentation -Domain ... -Credential ...` | [Cross-Forest](cross-forest.de.md) |
| mehrere Domänen und Forests von einem zentralen Admin-Host dokumentieren | `Invoke-GPODocumentationBatch` | [Batch-Betrieb](batch.de.md) |
| sehen, was sich seit dem letzten Assessment geändert hat | `Compare-GPODocumentation` | [Vergleichen](compare.de.md) |
| zwei GPOs einer Domäne vergleichen | `Compare-GPO` | [Vergleichen](compare.de.md) |
| eine GPO ohne Domäne mit einer Baseline oder einem Backup vergleichen | `Compare-GPOReportFile` | [Vergleichen](compare.de.md) |
| die GPOs vergleichen, die auf zwei Server wirken (Remote-Abfrage, gleiche Domäne) | `Compare-GroupPolicySettings` | [Vergleichen](compare.de.md) |
| GPOs finden, die keine Einstellung enthalten | `Get-EmptyGPO` | [Vergleichen](compare.de.md) |
| Änderungen und neue kritische Findings an Teams, Slack oder ein Ticketsystem senden | `Send-GPODocumentationNotification` | [Benachrichtigungen](notifications.de.md) |
| wissen, wer eine GPO wann und auf welchem DC geändert hat | `New-GPODocumentation -ResolveChangedBy` | [Änderungsherkunft](change-origin.de.md) |
| einen Lauf in einem großen Forest beschleunigen | `New-GPODocumentation -SkipBackup -SkipSysvolScan -SkipHtmlReports` | [Performance](performance.de.md) |
| Verantwortlichen, Zweck, Test und Freigabe einer GPO festhalten | `GPOMetadata.csv` | [Manuelle Felder](metadata.de.md) |
| die Sicherheits- und Hygiene-Hinweise und Einstellungskonflikte verstehen | `Findings.csv`, `Conflicts.csv` | [Prüfungen](findings.de.md) |
| Registry-Schlüssel und Wertname einer Einstellung nachschlagen | `RegistryValues.csv` | [Einstellungen](settings.de.md) |
| einen Lauf prüfen, alte Läufe aufräumen, eine geplante Aufgabe bei Findings fehlschlagen lassen | `Test-GPODocumentationIntegrity`, `-KeepRuns`, `-FailOnFinding` | [Automatisierung](automation.de.md) |
| Konsolenausgabe und Eingabeprüfung verstehen | `-Quiet`, `Show-GPODocumentationSummary` | [Konsole und Eingabeprüfung](console-and-validation.de.md) |
| einen Befehl nachschlagen | `Get-Help <Befehl> -Full` | [Referenz](reference.de.md) |

## Siehe auch

- [Dokumentationsübersicht](README.de.md)
- [Versionshistorie](../CHANGELOG.md)
