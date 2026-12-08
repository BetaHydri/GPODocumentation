# Benachrichtigungen und Ticketsysteme (Webhooks)

[English](notifications.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Benachrichtigungen

Änderungen und neue kritische Findings eines Laufs an Teams, Slack oder ein Ticketsystem senden. Für viele Domänen auf
einmal erledigt das der Batch-Betrieb, siehe [Batch-Betrieb](batch.de.md).

## Benachrichtigungen und Ticketsysteme (Webhooks)

`Send-GPODocumentationNotification` nimmt das Ergebnis von `New-GPODocumentation` und sendet eine kurze Nachricht an
einen Webhook oder ein Ticketsystem. Gedacht ist es für geplante Läufe: Niemand muss die Berichte öffnen, um zu
erfahren, dass sich etwas geändert hat.

```powershell
$result = New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Quiet
$result | Send-GPODocumentationNotification -Uri $webhookUri -Format Teams
```

**Wann wird etwas gesendet?** Standardmäßig nur, wenn der Lauf Änderungen (Change Log, ohne die erste Basislinie) oder
**neue** kritische Findings gefunden hat (`CpasswordFound`, `NonAdminEdit`, `NoAuthenticatedUsersRead`,
`UnknownTrustee`). Sonst wird nichts gesendet und der Befehl liefert `Sent = False, Reason = nothing to report`.
`-NotifyOn` ändert das (`Changes`, `CriticalFindings`, `Findings`, `Always`), `-CriticalFinding` die Liste der
kritischen Codes. Findings, die an dasselbe Ziel schon gemeldet wurden, werden nicht erneut gemeldet (Statusdatei
`State\Notifications-<Hash>.json` der Domäne, ohne die URL). Ein nächtlicher Lauf eröffnet also nicht jede Nacht
dasselbe Ticket. Ein behobenes Finding, das später wiederkehrt, wird erneut gemeldet. `-Repeat` schaltet das Gedächtnis ab.

```mermaid
flowchart TD
    RESULT["Ergebnis von New-GPODocumentation"] --> Q1{"Änderungen oder neue kritische Findings?<br/>-NotifyOn entscheidet"}
    Q1 -->|"nein"| NOTHING["Es wird nichts gesendet<br/>Sent False, Reason nothing to report"]
    Q1 -->|"ja"| DEDUP{"Gedächtnis gegen Doppelmeldungen<br/>an dieses Ziel schon gemeldet?"}
    DEDUP -->|"ja, und kein -Repeat"| NOTHING
    DEDUP -->|"nein, neu oder wiedergekehrt"| BUILD["Payload für das -Format bauen<br/>Generic, Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk"]
    BUILD --> WHATIF{"-WhatIf?"}
    WHATIF -->|"ja"| SHOW["Nur das Payload zurückgeben<br/>es wird nichts gesendet"]
    WHATIF -->|"nein"| SEND["Mit Wiederholung senden<br/>Netzwerkfehler, HTTP 429 und 5xx"]
    SEND --> OK{"Gesendet?"}
    OK -->|"ja"| REMEMBER["Gemeldete Findings merken<br/>State Notifications Hash json"]
    REMEMBER --> RETURN["Sent, Reason, Severity, Title, Payload, Response zurückgeben"]
    OK -->|"nein"| ERROR["Nicht terminierender Fehler<br/>-ErrorAction Stop lässt die geplante Aufgabe fehlschlagen"]
```

| Parameter | Bedeutung |
| --- | --- |
| `-Uri` | https-URL des Webhooks bzw. der API (http nur mit `-AllowHttp`, für Testsysteme) |
| `-Format` | `Generic` (Standard, vollständiges JSON), `Teams`, `Slack`, `ServiceNow`, `Jira`, `PagerDuty`, `Opsgenie`, `Splunk` |
| `-Header` | Zusätzliche HTTP-Header, z. B. `@{ Authorization = 'Bearer ...' }` |
| `-Credential` | Benutzer und Kennwort / API-Token, als HTTP-Basic-Authentifizierung gesendet |
| `-Option` | Formatspezifische Einstellungen (siehe Beispiele) |
| `-NotifyOn`, `-CriticalFinding`, `-Repeat`, `-MaxItem` | Was gemeldet wird, welche Codes kritisch sind, bekannte Findings wiederholen, Anzahl aufgelisteter Einträge (Standard 20) |
| `-RetryCount`, `-RetryDelaySeconds`, `-TimeoutSeconds` | Wiederholungen bei Netzwerkfehlern, HTTP 429 und 5xx (Standard 2 Wiederholungen, 3 s), Timeout je Anfrage |
| `-WhatIf` | Sendet nichts; das zurückgegebene `Payload` zeigt das JSON, das gesendet würde |

Der Befehl liefert ein Objekt mit `Sent`, `Reason`, `Severity`, `Title`, `Payload` und `Response` (die Antwort des
Ticketsystems, z. B. die Ticketnummer). Ein fehlgeschlagenes Senden ist ein nicht terminierender Fehler und ändert die
bereits geschriebene Dokumentation nie; mit `-ErrorAction Stop` lässt man eine geplante Aufgabe fehlschlagen.

**Sicherheit:** Die URL eines Webhooks ist ein Geheimnis. Sie wird nie in eine Datei oder auf die Konsole geschrieben
(Meldungen zeigen nur den Hostnamen), der PagerDuty-Routing-Key ist im `Payload` maskiert, und der rohe Fehler wird aus
`$Error` entfernt. URLs und Token gehören in einen Secret Store, z. B. `Microsoft.PowerShell.SecretManagement`:

```powershell
$uri = Get-Secret -Name GpoDocTeamsWebhook -AsPlainText
$credential = Get-Secret -Name ServiceNowIntegration        # ein PSCredential
```

Die Nachricht enthält GPO-Namen, Verknüpfungsziele und Kontonamen, nie einen Kennwortwert (der `cpassword`-Scan meldet nur den
Dateinamen). Vor dem Einsatz eines öffentlichen Dienstes prüfen, ob das Ihr Netzwerk verlassen darf.

## Unterstützte Systeme

```mermaid
flowchart LR
    MODULE["Send-GPODocumentationNotification"]
    subgraph CHAT["Chat"]
        TEAMS["Teams<br/>-Format Teams<br/>Adaptive Card"]
        SLACK["Slack<br/>-Format Slack<br/>Incoming Webhook"]
    end
    subgraph TICKET["Tickets"]
        SNOW["ServiceNow<br/>-Format ServiceNow<br/>Incident über die Table API"]
        JIRA["Jira<br/>-Format Jira<br/>Issue über REST API v2"]
    end
    subgraph ALERT["Alarmierung"]
        PD["PagerDuty<br/>-Format PagerDuty<br/>Events API v2"]
        OG["Opsgenie<br/>-Format Opsgenie<br/>Alert-API"]
    end
    subgraph SIEM["SIEM und Logs"]
        SPLUNK["Splunk<br/>-Format Splunk<br/>HTTP Event Collector"]
    end
    subgraph OTHER["Alles andere"]
        GENERIC["-Format Generic<br/>vollständiges JSON"]
        FLOW["Power Automate, Logic App, n8n, Zapier<br/>BMC Helix, Freshservice, Zendesk, Azure DevOps, Sentinel"]
    end

    MODULE --> TEAMS
    MODULE --> SLACK
    MODULE --> SNOW
    MODULE --> JIRA
    MODULE --> PD
    MODULE --> OG
    MODULE --> SPLUNK
    MODULE --> GENERIC
    GENERIC --> FLOW
```

### Microsoft Teams

Im Kanal einen **Workflow** anlegen (*Workflows* > Vorlage *Post to a channel when a webhook request is received*) und
die URL kopieren; die klassischen „Incoming Webhook“-Connectors werden von Microsoft abgekündigt. Das Modul sendet eine
Adaptive Card.

```powershell
$result | Send-GPODocumentationNotification -Uri $teamsWorkflowUri -Format Teams
```

### Slack

Für einen Kanal einen *Incoming Webhook* anlegen (Slack-App > Incoming Webhooks).

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://hooks.slack.com/services/T000/B000/XXXX' -Format Slack
```

### ServiceNow (Incident über die Table API)

Einen Integrationsbenutzer verwenden, der Incidents anlegen darf (Rolle beim ServiceNow-Administrator erfragen,
typischerweise `itil` plus REST-Zugriff). Beliebige Tabellenfelder lassen sich mit `-Option` mitgeben; `urgency` und
`impact` werden aus dem Schweregrad gesetzt (kritisch = 1, Warnung = 2, sonst 3), sofern man sie nicht überschreibt.
Die Antwort enthält die Incident-Nummer.

```powershell
$snow = Get-Secret -Name ServiceNowIntegration                # PSCredential des Integrationsbenutzers
$out = $result | Send-GPODocumentationNotification `
    -Uri 'https://contoso.service-now.com/api/now/table/incident' -Format ServiceNow -Credential $snow `
    -Option @{ assignment_group = 'Windows Server'; category = 'Software'; cmdb_ci = 'AD-Forest-corp' }
$out.Response.result.number        # INC0012345
```

Mit OAuth statt `-Credential` den Header `-Header @{ Authorization = "Bearer $token" }` verwenden. Für eine andere
Tabelle (z. B. `change_request`) genügt eine andere URL.

### Jira (Cloud, Data Center)

Legt ein Issue an (REST API v2, Beschreibung als Klartext). `-Option` braucht `ProjectKey`; `IssueType` (Standard
`Task`), `Labels` (Standard `gpo-documentation`) und `Priority` sind optional.

```powershell
# Jira Cloud: E-Mail-Adresse und API-Token als Basic-Authentifizierung
$jira = Get-Secret -Name JiraApiToken                         # PSCredential: Benutzer = E-Mail, Kennwort = API-Token
$result | Send-GPODocumentationNotification -Uri 'https://contoso.atlassian.net/rest/api/2/issue' -Format Jira `
    -Credential $jira -Option @{ ProjectKey = 'OPS'; IssueType = 'Task'; Priority = 'High' }

# Jira Data Center / Server: Personal Access Token
$result | Send-GPODocumentationNotification -Uri 'https://jira.contoso.com/rest/api/2/issue' -Format Jira `
    -Header @{ Authorization = "Bearer $pat" } -Option @{ ProjectKey = 'OPS' }
```

Für Jira Service Management oder einen selbst gebauten Ablauf eine *Jira-Automation*-Regel mit dem Trigger
**Incoming webhook** anlegen, mit `-Format Generic` das vollständige JSON senden und die Daten in der Regel nutzen
(Smart Value `{{webhookData.title}}`, `{{webhookData.findings}}`); das Geheimnis der Regel kommt in `-Header`
(`X-Automation-Webhook-Token`).

### PagerDuty (Events API v2)

Einen Service mit der Integration *Events API v2* anlegen und deren Integration Key als `RoutingKey` verwenden. Der
Schweregrad kommt aus der Meldung (`critical`, `warning`, `info`), sofern `Severity` nicht gesetzt ist.

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://events.pagerduty.com/v2/enqueue' -Format PagerDuty `
    -Option @{ RoutingKey = $pagerDutyKey }
```

### Opsgenie

Eine *API*-Integration anlegen und den Schlüssel als `GenieKey` senden (EU-Instanzen: `api.eu.opsgenie.com`). Priorität
`P1` (kritisch), `P3` (Warnung) oder `P5`; `Priority`, `Tags`, `Responders` und `Alias` lassen sich setzen.

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://api.opsgenie.com/v2/alerts' -Format Opsgenie `
    -Header @{ Authorization = "GenieKey $opsgenieKey" } `
    -Option @{ Priority = 'P2'; Tags = 'AD', 'GPO'; Responders = @(@{ type = 'team'; name = 'Windows' }) }
```

### Splunk (HTTP Event Collector) und andere SIEM- / Log-Werkzeuge

Das Ereignis enthält dasselbe JSON wie `Generic`. Optional `Index` und `SourceType` (Standard `_json`).

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://splunk.contoso.com:8088/services/collector/event' -Format Splunk `
    -Header @{ Authorization = "Splunk $hecToken" } -Option @{ Index = 'ad_audit' }
```

### Alles andere (BMC Helix, Freshservice, Zendesk, Azure DevOps, Microsoft Sentinel, n8n, Zapier, ...)

`-Format Generic` sendet das vollständige Ergebnis als JSON (`severity`, `title`, `domain`, `changes[]` mit
`changedAt`/`changedOnDc`/`changedBy`, `findings[]`, `reportPath`). Zwischen Modul und dem Werkzeug, das das Ticket
erzeugt, einen *Power-Automate*-Flow („When an HTTP request is received“), eine *Azure Logic App*, einen n8n- oder
Zapier-Webhook setzen, oder an einen beliebigen Endpunkt senden, der JSON annimmt:

```powershell
$result | Send-GPODocumentationNotification -Uri $flowUri -Format Generic
```

### Beispiel für eine geplante Aufgabe

```powershell
# Run-GPODocumentation.ps1 (Aufgabe: pwsh.exe -NoProfile -File ...), Dienstkonto mit Leserechten auf die GPOs
Import-Module GPODocumentation
$cred   = Get-Secret -Name CustomerAdmin                      # PSCredential der Kundendomäne
$result = New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Domain customer.local -Credential $cred `
    -Quiet -SkipBackup -SkipHtmlReports -KeepRuns 30
$result | Send-GPODocumentationNotification -Uri (Get-Secret -Name GpoDocTeams -AsPlainText) -Format Teams -ErrorAction Stop
```

## Siehe auch

- [Batch-Betrieb](batch.de.md): der Block `notification` der JSON-Datei, einschließlich `DocumentationFailed`
- [Wer hat eine GPO geändert?](change-origin.de.md): `changedAt`, `changedOnDc` und `changedBy` in der Nachricht
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md): die kritischen Finding-Codes
- [Automatisierung, Integrität und Aufräumen](automation.de.md): `-FailOnFinding`, `-KeepRuns`
