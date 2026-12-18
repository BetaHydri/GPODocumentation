# Batch-Betrieb: mehrere Domänen und Forests von einem Admin-Host

[English](batch.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Batch-Betrieb

Eine JSON-Datei, eine geplante Aufgabe, beliebig viele Domänen und Forests. Verwandte Themen:
[Cross-Forest](cross-forest.de.md) (der Anmeldemechanismus), [Benachrichtigungen](notifications.de.md) (die
Ticketsysteme), [Performance](performance.de.md) (Schalter für große Forests).

## Batch-Betrieb: mehrere Domänen und Forests von einem Admin-Host

`Invoke-GPODocumentationBatch` dokumentiert beliebig viele Domänen oder Forests in einem Lauf aus einer JSON-Datei und
meldet das Ergebnis jeder Domäne an ein Ticketsystem. Das ist der Enterprise-Einsatz: **ein zentraler Admin-Host**, eine
geplante Aufgabe, ein Dienstkonto je Kundendomäne, und Findings und Änderungen landen als Tickets, Incidents oder Alarme.

```powershell
Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError
```

Zwei Betriebsarten (auch gemischt in einer Datei):

| Betriebsart | Ziel in der Datei | Was passiert |
| --- | --- | --- |
| **Zentraler Host, Cross-Forest** | `domain` (+ optional `server`) und `credential` | Die Zieldomäne wird über das Netzwerk mit den Anmeldedaten dieser Domäne erreicht (netonly-Anmeldung, die lokale Sitzung bleibt unverändert). |
| **Lokal, je Domäne** | kein `domain`, kein `credential` | Die Domäne des Computers wird als das Konto dokumentiert, das die Aufgabe ausführt. Typisch für einen Member-Server beim Kunden. |

## Architektur

```mermaid
flowchart LR
    ADMIN["Zentraler Admin-Host<br/>eine geplante Aufgabe<br/>batch.json und Secret Store"]
    subgraph TARGETS["Zieldomänen"]
        T1["Contoso<br/>contoso.local<br/>Cross-Forest, eigenes Credential"]
        T2["Fabrikam<br/>corp.fabrikam.com<br/>Cross-Forest, eigenes Credential"]
        T3["Local<br/>Domäne des Hosts<br/>lokaler Modus, aktuelles Konto"]
    end
    OUT["Ausgabe-Wurzel<br/>Domäne und Lauf je Ziel<br/>Batch-Zusammenfassungen"]
    TICKET["Ticketsystem oder Webhook<br/>je Ziel oder Standard"]

    ADMIN -->|"netonly-Anmeldung"| T1
    ADMIN -->|"netonly-Anmeldung"| T2
    ADMIN -->|"als Konto der Aufgabe"| T3
    ADMIN --> OUT
    ADMIN --> TICKET
```

## Was ein Lauf je Ziel macht

```mermaid
flowchart TD
    START["Invoke-GPODocumentationBatch"] --> READ["batch.json lesen und prüfen"]
    READ --> VO{"-ValidateOnly?"}
    VO -->|"ja"| VOEND["Jedes Geheimnis auflösen. Keine Domäne kontaktiert, nichts gesendet"]
    VO -->|"nein"| NEXT["Nächstes aktiviertes Ziel"]
    NEXT --> SECRET["Geheimnisse auflösen<br/>secret, clixml oder env"]
    SECRET --> DOC["New-GPODocumentation -Quiet"]
    DOC --> OK{"Dokumentation erfolgreich?"}
    OK -->|"nein"| FAILED["Status Failed<br/>die anderen Ziele laufen weiter"]
    FAILED --> NF{"Benachrichtigung konfiguriert und DocumentationFailed noch nicht gemeldet?"}
    NF -->|"ja"| SENDF["Eine Meldung DocumentationFailed senden"]
    NF -->|"nein"| SUMMARY
    SENDF --> SUMMARY
    OK -->|"ja"| FE{"Ein failOnFinding-Code getroffen?"}
    FE -->|"ja"| FEX["Status FindingsExceeded<br/>Dokumentation wird trotzdem geschrieben"]
    FE -->|"nein"| NOTIFY
    FEX --> NOTIFY["Send-GPODocumentationNotification<br/>Änderungen und neue kritische Findings"]
    NOTIFY --> SUMMARY["Ziel in die Zusammenfassung aufnehmen"]
    SUMMARY --> MORE{"Weitere Ziele?"}
    MORE -->|"ja"| NEXT
    MORE -->|"nein"| JSON["Batch-Zusammenfassung als JSON ohne Geheimnisse schreiben"]
    JSON --> FOE{"-FailOnError und ein Ziel fehlgeschlagen, ein Code getroffen oder eine Meldung nicht gesendet?"}
    FOE -->|"ja"| THROW["Fehler auslösen<br/>geplante Aufgabe endet mit Exitcode ungleich 0"]
    FOE -->|"nein"| DONE["Zusammenfassungsobjekte zurückgeben"]
```

**Voraussetzungen für den zentralen Host:** Die Zieldomänen müssen auflösbar sein (DNS-Weiterleitung, oder mit `server`
einen Domänencontroller angeben), und der Host muss je Domäne einen Domänencontroller erreichen: AD Web Services
(TCP 9389), LDAP (389), Kerberos (88) / NTLM, SMB auf SYSVOL (445), DNS; für `-ResolveChangedBy` zusätzlich der entfernte
Zugriff auf das Ereignisprotokoll (RPC). Prüfen mit `Test-NetConnection dc01.kunde.local -Port 9389`. Ein Konto mit
reinen Leserechten ohne Administratorrechte genügt zum Dokumentieren der GPOs (authentifizierte Benutzer dürfen sie lesen;
im Lab mit einem Konto aus „Domänen-Benutzer“ geprüft: Dokumentation, Backup, SYSVOL-Scan und Registry-Werte funktionieren);
`resolveChangedBy` braucht zusätzlich Leserechte auf das Security-Log der Domänencontroller (Gruppe *Ereignisprotokollleser*).
**Ein Dienstkonto verwenden, das jede GPO lesen darf**: Maßgeblich ist die Leseberechtigung der GPO selbst, eine
domänenweite Gruppenmitgliedschaft genügt nicht. Eine GPO ohne Leserecht für das Konto ist unsichtbar. Sie erscheint als
Finding `DanglingLink` mit ihrer ID und als `GpoNotVisible` im Change Log, und die Dokumentation dieser GPO fehlt. Ein Ziel
immer mit demselben Konto ausführen, sonst vermischt der Change Log „entfernt“ und „nicht sichtbar“.

**Geheimnisse stehen nie in der Datei.** Kennwörter, Token und URLs sind Verweise: `{ "secret": "Name" }` (ein
`Microsoft.PowerShell.SecretManagement`-Tresor, optional `"vault"`), `{ "clixml": "Pfad" }` (`Get-Credential | Export-Clixml`,
per DPAPI geschützt: nur dasselbe Konto auf demselben Computer kann sie lesen, also als das Konto der Aufgabe erzeugen)
oder `{ "env": "NAME" }` (Umgebungsvariable, nur für Zeichenketten). Eine URL darf auch direkt als Zeichenkette stehen.

```json
{
  "outputPath": "D:\\GPO-Dokumentation",
  "defaults": {
    "skipBackup": true,
    "skipHtmlReports": true,
    "keepRuns": 30,
    "failOnFinding": [ "CpasswordFound" ],
    "notification": {
      "format": "ServiceNow",
      "uri": "https://contoso.service-now.com/api/now/table/incident",
      "credential": { "secret": "ServiceNowIntegration" },
      "options": { "assignment_group": "Windows Server", "category": "Software" }
    }
  },
  "targets": [
    { "name": "Contoso", "domain": "contoso.local", "server": "dc01.contoso.local",
      "credential": { "secret": "Contoso-GpoDoc" }, "customerName": "Contoso AG", "resolveChangedBy": true },
    { "name": "Fabrikam", "domain": "corp.fabrikam.com", "credential": { "clixml": "D:\\Secrets\\fabrikam.xml" },
      "notification": { "format": "Teams", "uri": { "secret": "Fabrikam-TeamsWebhook" } } },
    { "name": "Local", "notification": false },
    { "name": "Archived", "domain": "old.example.com", "enabled": false }
  ]
}
```

Ein vollständiges Beispiel steht in [Examples/batch-config.sample.json](../Examples/batch-config.sample.json).

| Einstellung | Wo | Bedeutung |
| --- | --- | --- |
| `outputPath` | Datei | Ausgabe-Wurzel (gleiches Layout wie `New-GPODocumentation`: `<outputPath>\<Domäne>\<Lauf>`), dazu `<outputPath>\Batch` für die Zusammenfassungen |
| `defaults` | Datei | Lauf-Einstellungen und Benachrichtigung für alle Ziele |
| `name` | Ziel | Eindeutiger Name (Buchstaben, Ziffern, Leerzeichen, `.`, `_`, `-`); für Konsole, Zusammenfassung und das Gedächtnis der Benachrichtigung |
| `domain`, `server` | Ziel | Zieldomäne und optional ein Domänencontroller; ohne `domain` die Domäne des Computers |
| `credential` | Ziel | Verweis (`secret` oder `clixml`) auf ein PSCredential dieser Domäne; ohne Angabe das aktuelle Konto |
| `customerName`, `enabled` | Ziel | Kundenname in den Berichten (Standard: `name`); `false` überspringt das Ziel, außer es wird mit `-Target` genannt |
| `skipBackup`, `skipSites`, `skipSysvolScan`, `skipRegistryPol`, `skipHtmlReports`, `skipChangeOrigin`, `resolveChangedBy`, `requireComment` | defaults oder Ziel | true / false, gleiche Bedeutung wie die Parameter von `New-GPODocumentation` |
| `staleAfterDays`, `keepRuns`, `throttleLimit` | defaults oder Ziel | Zahlen, gleiche Bedeutung wie die Parameter |
| `benchmark`, `evaluateWmiFilter`, `benchmarkRecurse` | defaults oder Ziel | true / false: Härtung gegen Security-Benchmarks bewerten ([Security-Benchmark](benchmark.de.md)); `"benchmark": false` an einem Ziel schaltet es ab, auch wenn die defaults es einschalten; `benchmarkRecurse` bewertet alle Windows-Server unterhalb jeder `benchmarkTargetOu` einzeln |
| `benchmarkProfile`, `benchmarkComputer`, `benchmarkTargetOu` | defaults oder Ziel | Listen von Texten (Profile, Computer, Distinguished Names von OUs); brauchen `"benchmark": true` |
| `baselinePath`, `baselineName`, `deviationFile` | defaults oder Ziel | Texte (`%ENV%` wird aufgelöst): Ordner mit den GPO-Backups der Baseline, ihr Profilname, CSV mit begründeten Abweichungen; die Pfade müssen existieren (wird auch von `-ValidateOnly` geprüft) |
| `benchmarkLanguage` | defaults oder Ziel | `de` (Standard) oder `en`: Sprache nur des Benchmark-Berichts `SecurityBenchmark.html`, wenn sie von `language` abweichen soll ([Sprache des Berichts](benchmark.de.md#sprache-des-berichts)) |
| `language` | defaults oder Ziel | `de` (Standard) oder `en`: Sprache aller erzeugten Seiten und Finding-Texte, wie `-Language` ([Ausgabe](output.de.md#sprache-der-erzeugten-seiten)); braucht kein `benchmark` |
| `failOnFinding` | defaults oder Ziel | Finding-Codes, die das Ziel für `-FailOnError` als fehlgeschlagen markieren (`FindingsExceeded`); die Dokumentation wird trotzdem geschrieben |
| `notification` | defaults oder Ziel | `format`, `uri`, `credential`, `headers`, `options`, `notifyOn`, `criticalFinding`, `repeat`, `maxItem` wie bei `Send-GPODocumentationNotification`, dazu `onFailure` (Standard true) und `enabled`; `false` schaltet sie für ein Ziel ab |

Eine Benachrichtigung am Ziel mit eigenem `format` oder `uri` ersetzt `defaults.notification` vollständig (damit die
Anmeldedaten eines Systems nie an ein anderes gehen); sonst überschreiben einzelne Einstellungen die Vorgaben. Unbekannte
Einstellungen werden abgelehnt, ein Tippfehler schaltet also nicht stillschweigend etwas ab.

**Was ein Lauf macht:** Jedes aktivierte Ziel wird nacheinander dokumentiert (`New-GPODocumentation -Quiet`), danach geht
das Ergebnis an das konfigurierte Ziel (nur Änderungen und neue kritische Findings, siehe oben). Ein Ziel, das fehlschlägt
(Domäne nicht erreichbar, falsches Kennwort, ...), stoppt die anderen nie. Ist eine Benachrichtigung konfiguriert, erzeugt es
außerdem **eine** Meldung `DocumentationFailed` für das fehlgeschlagene Ziel, die erst wiederholt wird, nachdem das Ziel
zwischendurch funktioniert hat. Ein kaputter nächtlicher Job bleibt so nicht unbemerkt und überflutet das Ticketsystem
nicht. Die Konsole zeigt eine Zeile je Ziel und eine Übersichtstabelle; `<outputPath>\Batch\batch-<Zeit>.json` enthält
dasselbe ohne Geheimnisse, und die Zusammenfassungsobjekte werden zurückgegeben (`Name`, `Domain`, `Status`, `GpoCount`,
`ChangeCount`, `FindingCount`, `NotificationSent`, `Error`, ...).

| Parameter | Bedeutung |
| --- | --- |
| `-ConfigPath` | JSON-Datei |
| `-Target` | Nur diese Ziele ausführen (nach Name) |
| `-OutputPath` | Überschreibt `outputPath` |
| `-ValidateOnly` | Prüft die Datei und löst jedes Geheimnis auf, kontaktiert aber keine Domäne und sendet nichts; nach jeder Änderung der Datei ausführen |
| `-FailOnError` | Am Ende einen Fehler auslösen, wenn ein Ziel fehlschlug, ein `failOnFinding`-Code passte oder eine Benachrichtigung nicht gesendet wurde, damit eine geplante Aufgabe mit Exitcode ungleich 0 endet |
| `-Quiet` | Keine Konsolenausgabe |

```powershell
# Geplante Aufgabe auf dem zentralen Admin-Host (als das Dienstkonto, dem die Geheimnisse gehören)
$action  = New-ScheduledTaskAction -Execute 'pwsh.exe' -Argument '-NoProfile -Command "Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError -Quiet"'
$trigger = New-ScheduledTaskTrigger -Daily -At 02:00
Register-ScheduledTask -TaskName 'GPO documentation' -Action $action -Trigger $trigger -User 'CORP\svc-gpodoc' -Password $pw -RunLevel Limited
```

Die Ziele laufen nacheinander. Für parallele Kundenläufe mehrere Aufgaben mit unterschiedlichen `-Target`-Listen starten.
Zwei gleichzeitige Läufe desselben Ziels sind zu vermeiden (unterschiedliche Startzeiten wählen).

## Siehe auch

- [Cross-Forest](cross-forest.de.md): wie die Anmeldedaten einer Zieldomäne verwendet werden
- [Benachrichtigungen](notifications.de.md): Formate, Gedächtnis gegen Doppelmeldungen und die Ticketsysteme hinter `notification`
- [Wer hat eine GPO geändert?](change-origin.de.md): `resolveChangedBy` und `skipChangeOrigin`
- [Automatisierung, Integrität und Aufräumen](automation.de.md): `failOnFinding`, `keepRuns`
- [Performance](performance.de.md): `skipBackup`, `skipHtmlReports` und weitere
