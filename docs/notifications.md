# Notifications and ticket systems (webhooks)

English | [Deutsch](notifications.de.md)

[Documentation index](README.md) > Notifications

Send changes and new critical findings of a run to Teams, Slack or a ticket system. For many domains at once the
batch mode does this for you, see [Batch operation](batch.md).

## Notifications and ticket systems (webhooks)

`Send-GPODocumentationNotification` takes the result of `New-GPODocumentation` and sends a short message to a webhook or
ticket system. It is meant for scheduled runs: nobody has to open the reports to learn that something changed.

```powershell
$result = New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Quiet
$result | Send-GPODocumentationNotification -Uri $webhookUri -Format Teams
```

**When is something sent?** By default only if the run found changes (change log, without the initial baseline) or
**new** critical findings (`CpasswordFound`, `NonAdminEdit`, `NoAuthenticatedUsersRead`, `UnknownTrustee`). Otherwise
nothing is sent and the command returns `Sent = False, Reason = nothing to report`. `-NotifyOn` changes this
(`Changes`, `CriticalFindings`, `Findings`, `Always`), `-CriticalFinding` changes the list of critical codes.
Findings that were already reported to the same destination are not reported again (state file
`State\Notifications-<hash>.json` of the domain, without the URL), so a nightly run does not open the same ticket every
night. A finding that is resolved and returns later is reported again. `-Repeat` disables the memory.

```mermaid
flowchart TD
    RESULT["Result of New-GPODocumentation"] --> Q1{"Changes or new critical findings?<br/>-NotifyOn decides"}
    Q1 -->|"no"| NOTHING["Nothing is sent<br/>Sent False, Reason nothing to report"]
    Q1 -->|"yes"| DEDUP{"Dedup memory<br/>already reported to this destination?"}
    DEDUP -->|"yes, and no -Repeat"| NOTHING
    DEDUP -->|"no, new or returned"| BUILD["Build the payload for the -Format<br/>Generic, Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk"]
    BUILD --> WHATIF{"-WhatIf?"}
    WHATIF -->|"yes"| SHOW["Return the Payload only<br/>nothing is sent"]
    WHATIF -->|"no"| SEND["Send with retry<br/>network errors, HTTP 429 and 5xx"]
    SEND --> OK{"Sent?"}
    OK -->|"yes"| REMEMBER["Remember the reported findings<br/>State Notifications hash json"]
    REMEMBER --> RETURN["Return Sent, Reason, Severity, Title, Payload, Response"]
    OK -->|"no"| ERROR["Non-terminating error<br/>-ErrorAction Stop fails the scheduled task"]
```

| Parameter | Meaning |
| --- | --- |
| `-Uri` | https URL of the webhook or API (http only with `-AllowHttp`, for test systems) |
| `-Format` | `Generic` (default, full JSON), `Teams`, `Slack`, `ServiceNow`, `Jira`, `PagerDuty`, `Opsgenie`, `Splunk` |
| `-Header` | Additional HTTP headers, e.g. `@{ Authorization = 'Bearer ...' }` |
| `-Credential` | User and password / API token, sent as HTTP Basic authentication |
| `-Option` | Format specific settings (see the examples) |
| `-NotifyOn`, `-CriticalFinding`, `-Repeat`, `-MaxItem` | What is reported, which codes are critical, repeat known findings, number of listed items (default 20) |
| `-RetryCount`, `-RetryDelaySeconds`, `-TimeoutSeconds` | Retries on network errors, HTTP 429 and 5xx (default 2 retries, 3 s), request timeout |
| `-WhatIf` | Sends nothing; the returned `Payload` shows the JSON that would be sent |

The command returns an object with `Sent`, `Reason`, `Severity`, `Title`, `Payload` and `Response` (the answer of the
ticket system, e.g. the incident number). A failed send is a non-terminating error and never changes the documentation
that was already written; use `-ErrorAction Stop` to let a scheduled task fail.

**Security:** The URL of a webhook is a secret. It is never written to a file or to the console (messages show only the
host name), the PagerDuty routing key is masked in `Payload`, and the raw error is removed from `$Error`. Keep URLs
and tokens in a secret store, for example `Microsoft.PowerShell.SecretManagement`:

```powershell
$uri = Get-Secret -Name GpoDocTeamsWebhook -AsPlainText
$credential = Get-Secret -Name ServiceNowIntegration        # a PSCredential
```

The message contains GPO names, link targets and account names, never a password value (the `cpassword` scan only
reports the file name). Decide whether that may leave your network before you use a public service.

## Supported systems

```mermaid
flowchart LR
    MODULE["Send-GPODocumentationNotification"]
    subgraph CHAT["Chat"]
        TEAMS["Teams<br/>-Format Teams<br/>Adaptive Card"]
        SLACK["Slack<br/>-Format Slack<br/>Incoming Webhook"]
    end
    subgraph TICKET["Tickets"]
        SNOW["ServiceNow<br/>-Format ServiceNow<br/>incident via Table API"]
        JIRA["Jira<br/>-Format Jira<br/>issue via REST API v2"]
    end
    subgraph ALERT["Alerting"]
        PD["PagerDuty<br/>-Format PagerDuty<br/>Events API v2"]
        OG["Opsgenie<br/>-Format Opsgenie<br/>alert API"]
    end
    subgraph SIEM["SIEM and logs"]
        SPLUNK["Splunk<br/>-Format Splunk<br/>HTTP Event Collector"]
    end
    subgraph OTHER["Everything else"]
        GENERIC["-Format Generic<br/>full JSON"]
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

Create a **Workflow** in the channel (*Workflows* > template *Post to a channel when a webhook request is received*) and
copy the URL; the classic "Incoming Webhook" connectors are being retired by Microsoft. The module sends an Adaptive
Card.

```powershell
$result | Send-GPODocumentationNotification -Uri $teamsWorkflowUri -Format Teams
```

### Slack

Create an *Incoming Webhook* for a channel (Slack app > Incoming Webhooks).

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://hooks.slack.com/services/T000/B000/XXXX' -Format Slack
```

### ServiceNow (incident via Table API)

Use an integration user that may create incidents (ask your ServiceNow administrator for the role, typically `itil`
plus REST access). Any table field can be passed with `-Option`; `urgency` and `impact` are set from the severity
(critical = 1, warning = 2, otherwise 3) unless you override them. The answer contains the incident number.

```powershell
$snow = Get-Secret -Name ServiceNowIntegration                # PSCredential of the integration user
$out = $result | Send-GPODocumentationNotification `
    -Uri 'https://contoso.service-now.com/api/now/table/incident' -Format ServiceNow -Credential $snow `
    -Option @{ assignment_group = 'Windows Server'; category = 'Software'; cmdb_ci = 'AD-Forest-corp' }
$out.Response.result.number        # INC0012345
```

With OAuth use `-Header @{ Authorization = "Bearer $token" }` instead of `-Credential`. Another table (for example
`change_request`) only needs a different URL.

### Jira (Cloud, Data Center)

Creates an issue (REST API v2, plain text description). `-Option` needs `ProjectKey`; `IssueType` (default `Task`),
`Labels` (default `gpo-documentation`) and `Priority` are optional.

```powershell
# Jira Cloud: e-mail address and API token as Basic authentication
$jira = Get-Secret -Name JiraApiToken                         # PSCredential: user = e-mail, password = API token
$result | Send-GPODocumentationNotification -Uri 'https://contoso.atlassian.net/rest/api/2/issue' -Format Jira `
    -Credential $jira -Option @{ ProjectKey = 'OPS'; IssueType = 'Task'; Priority = 'High' }

# Jira Data Center / Server: personal access token
$result | Send-GPODocumentationNotification -Uri 'https://jira.contoso.com/rest/api/2/issue' -Format Jira `
    -Header @{ Authorization = "Bearer $pat" } -Option @{ ProjectKey = 'OPS' }
```

For Jira Service Management or any workflow you want to build yourself, create a *Jira Automation* rule with the trigger
**Incoming webhook**, send the full JSON with `-Format Generic` and use the data in the rule (smart value
`{{webhookData.title}}`, `{{webhookData.findings}}`); the secret of the rule goes into `-Header`
(`X-Automation-Webhook-Token`).

### PagerDuty (Events API v2)

Create a service with the integration *Events API v2* and use its integration key as `RoutingKey`. The severity is
set from the notice (`critical`, `warning`, `info`) unless `Severity` is given.

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://events.pagerduty.com/v2/enqueue' -Format PagerDuty `
    -Option @{ RoutingKey = $pagerDutyKey }
```

### Opsgenie

Create an *API* integration and send the key as `GenieKey` (EU instances use `api.eu.opsgenie.com`). Priority
`P1` (critical), `P3` (warning) or `P5`; `Priority`, `Tags`, `Responders` and `Alias` can be set.

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://api.opsgenie.com/v2/alerts' -Format Opsgenie `
    -Header @{ Authorization = "GenieKey $opsgenieKey" } `
    -Option @{ Priority = 'P2'; Tags = 'AD', 'GPO'; Responders = @(@{ type = 'team'; name = 'Windows' }) }
```

### Splunk (HTTP Event Collector) and other SIEM / log tools

The event contains the same JSON as `Generic`. Optional `Index` and `SourceType` (default `_json`).

```powershell
$result | Send-GPODocumentationNotification -Uri 'https://splunk.contoso.com:8088/services/collector/event' -Format Splunk `
    -Header @{ Authorization = "Splunk $hecToken" } -Option @{ Index = 'ad_audit' }
```

### Everything else (BMC Helix, Freshservice, Zendesk, Azure DevOps, Microsoft Sentinel, n8n, Zapier, ...)

`-Format Generic` sends the complete result as JSON (`severity`, `title`, `domain`, `changes[]` with
`changedAt`/`changedOnDc`/`changedBy`, `findings[]`, `reportPath`). Put a *Power Automate* flow ("When an HTTP request is
received"), an *Azure Logic App*, an n8n or Zapier webhook between the module and the tool that creates the ticket,
or send to any endpoint that accepts JSON:

```powershell
$result | Send-GPODocumentationNotification -Uri $flowUri -Format Generic
```

### Scheduled task example

```powershell
# Run-GPODocumentation.ps1 (task: pwsh.exe -NoProfile -File ...), service account with read access to the GPOs
Import-Module GPODocumentation
$cred   = Get-Secret -Name CustomerAdmin                      # PSCredential of the customer domain
$result = New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Domain customer.local -Credential $cred `
    -Quiet -SkipBackup -SkipHtmlReports -KeepRuns 30
$result | Send-GPODocumentationNotification -Uri (Get-Secret -Name GpoDocTeams -AsPlainText) -Format Teams -ErrorAction Stop
```

## See also

- [Batch operation](batch.md): the `notification` block of the JSON file, including `DocumentationFailed`
- [Who changed a GPO?](change-origin.md): `changedAt`, `changedOnDc` and `changedBy` in the message
- [Security and hygiene checks](findings.md): the critical finding codes
- [Automation, integrity and housekeeping](automation.md): `-FailOnFinding`, `-KeepRuns`
