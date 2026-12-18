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

## So nutzen Sie das Tool am besten

1. **Regelmäßig dokumentieren.** `New-GPODocumentation` (oder `Invoke-GPODocumentationBatch` für mehrere Domänen und Forests) als geplante Aufgabe ausführen, immer mit demselben `-OutputPath`
   und derselben `-Language`. Jeder Lauf ist ein eigener Schnappschuss; das Änderungsprotokoll wächst mit jedem Lauf. `-KeepRuns` begrenzt den Speicherplatz, `-FailOnFinding` lässt die Aufgabe bei gewählten Findings fehlschlagen.
2. **Änderungen sehen.** Nach jedem Lauf zeigt `Compare-GPODocumentation`, was sich zwischen den beiden neuesten Läufen geändert hat; der Batch-Betrieb kann Änderungen und neue kritische Findings an Teams oder ein Ticketsystem senden
   ([Benachrichtigungen](notifications.de.md)). Der Vergleich arbeitet offline auf den CSV-Dateien und braucht keine Domäne.
3. **Manuelle Felder einmal pflegen** (`GPOMetadata.csv`: Verantwortlicher, Zweck, Test, Freigabe; [Manuelle Felder](metadata.de.md)).
4. **Härtung bewerten.** `-Benchmark` zum Lauf hinzufügen (Standard: die Domain Controller; `-BenchmarkTargetOu 'OU=Server,...' -BenchmarkRecurse` für Member Server) oder einen vorhandenen Lauf
   später mit `Invoke-GPOSecurityBenchmark -RunPath` bewerten, beliebig oft und mit anderen Profilen, ohne die Domäne zu berühren ([RunPath oder live](benchmark.de.md#-runpath-oder-live-was-wann)).
5. **Die Baseline der eigenen Windows-Server-Version verwenden** und aktuell halten: Microsoft-Baseline oder DISA-STIG dieser Version laden, einmal mit `New-GPOBenchmarkCatalog` umwandeln
   und die Datei mit `-CatalogPath` verwenden ([Benchmarks aktuell halten](benchmark.de.md#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge)).
6. **Ausnahmen dokumentieren und den Stand belegen.** Begründete Abweichungen kommen ins Abweichungsregister (`-DeviationFile`), das SHA-256-Manifest eines Laufs belegt, dass er nicht verändert wurde
   (`Test-GPODocumentationIntegrity`, [Automatisierung](automation.de.md)).

### Optionen von `New-GPODocumentation` im Überblick

| Sie möchten | Optionen | Dokument |
| --- | --- | --- |
| Eine andere Domäne oder den ganzen Forest | `-Domain`, `-Server`, `-Credential`; `-Forest`, `-ExcludeDomain` | [Cross-Forest](cross-forest.de.md) |
| Einen schnelleren Lauf in einem großen Forest | `-SkipBackup`, `-SkipSysvolScan`, `-SkipHtmlReports`, `-SkipRegistryPol`, `-SkipChangeOrigin`, `-SkipSites`, `-ThrottleLimit` | [Performance](performance.de.md) |
| Mehr Detail zu Änderungen und Hygiene | `-ResolveChangedBy`, `-RequireComment`, `-StaleAfterDays` | [Änderungsherkunft](change-origin.de.md), [Prüfungen](findings.de.md) |
| Englische Seiten und Texte | `-Language en` (Standard `de`; zwischen Läufen gleich lassen) | [Ausgabe](output.de.md#sprache-der-erzeugten-seiten) |
| Kundenname in den Berichten | `-CustomerName` | [Ausgabe](output.de.md) |
| Unbeaufsichtigte Läufe | `-Quiet`, `-KeepRuns`, `-FailOnFinding` | [Automatisierung](automation.de.md), [Konsole und Eingabeprüfung](console-and-validation.de.md) |
| Härtungs-Score | `-Benchmark` mit `-BenchmarkProfile`, `-BenchmarkComputer` / `-BenchmarkTargetOu` / `-BenchmarkRecurse`, `-BaselinePath` / `-BaselineName` oder `-CatalogPath`, `-DeviationFile`, `-EvaluateWmiFilter` | [Security-Benchmark](benchmark.de.md) |

Dieselben Optionen gibt es als Schlüssel der Batch-Konfiguration ([Batch-Betrieb](batch.de.md)).

## Was möchte ich tun?

```mermaid
flowchart TD
    START["Was möchte ich tun?"]
    START --> DOC["Gruppenrichtlinien dokumentieren"]
    START --> CMP["Vergleichen"]
    START --> OPS["Regelmäßig ausführen und melden"]
    START --> CHK["Prüfen und aufräumen"]
    START --> SEC["Härtung bewerten und sehen, was wirkt"]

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

    SEC --> SEC1["Härtung von DCs und Member Servern bewerten"]
    SEC --> SEC2["Microsoft-Baseline oder STIG meiner Windows-Version aktuell halten"]
    SEC --> SEC3["Welche GPOs auf einen Computer oder Benutzer wirken"]
    SEC1 --> CMD13["Invoke-GPOSecurityBenchmark<br/>siehe benchmark.de.md"]
    SEC2 --> CMD14["New-GPOBenchmarkCatalog<br/>siehe benchmark.de.md"]
    SEC3 --> CMD15["Get-GPOEffectivePolicy<br/>siehe effective-policy.de.md"]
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
| die Härtung von Domain Controllern und Member Servern bewerten (Score, Bericht, CSV) | `Invoke-GPOSecurityBenchmark`, `New-GPODocumentation -Benchmark` | [Security-Benchmark](benchmark.de.md) |
| einen vorhandenen Lauf offline mit anderem Profil oder anderer Baseline erneut bewerten | `Invoke-GPOSecurityBenchmark -RunPath ...` | [RunPath oder live](benchmark.de.md#-runpath-oder-live-was-wann) |
| die Baseline meiner Windows-Server-Version oder eine DISA-STIG verwenden und aktualisieren | `New-GPOBenchmarkCatalog`, `-CatalogPath` | [Benchmarks aktuell halten](benchmark.de.md#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge) |
| das, was die GPOs des Kunden wirklich anwenden (Microsoft-Baseline plus eigene Überschreibungen), zur eigenen Baseline des Kunden machen und Systeme live dagegen testen | `New-GPOBenchmarkCatalog -RunPath`, `Invoke-GPOSecurityBenchmark -Computer ... -CatalogPath` | [Kunden-Baseline](benchmark.de.md#kunden-baseline-aus-der-wirksamen-richtlinie-ihrer-gpos) |
| sehen, welche GPOs auf einen Computer oder Benutzer wirken | `Get-GPOEffectivePolicy` | [Wirksame Richtlinie](effective-policy.de.md) |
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
