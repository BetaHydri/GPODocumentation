# GPODocumentation

**English** | [Deutsch](README.de.md)

PowerShell module that creates **revision-proof documentation of Active Directory Group Policy** (inventory,
links and Link Order per OU, effective precedence, settings, change log, backup/rollback) and **compares GPOs**,
the applied GPOs of servers, and **two assessments over time** (what changed since the last documentation).
It can document another forest/domain from an admin forest account.

## Requirements

- PowerShell 5.1 or 7
- RSAT: Group Policy Management (`GroupPolicy` module) and Active Directory PowerShell (`ActiveDirectory` module)
- Read access to all GPOs (Backup needs read permission on the GPOs as well)
- `Compare-GPODocumentation` works offline on the CSV files of two runs and needs neither RSAT nor AD access

## Quick start

```powershell
Import-Module .\GPODocumentation.psd1

# Full documentation (index, one page per GPO, native reports, backup, CSV, change log)
New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose

# What changed since the previous assessment? (compares the two most recent runs)
Compare-GPODocumentation -DomainPath D:\GPO-Dokumentation\corp.local -OutputPath D:\GPO-Dokumentation\corp.local\Comparisons

# Compare two GPOs (HTML + CSV report)
Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath D:\GPO-Vergleich

# Compare the applied GPO settings of two servers
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -DomainName corp.local `
    -OutputFilePath D:\GPO-Vergleich\Server.csv
```

## Output of `New-GPODocumentation`

| Path | Content |
| --- | --- |
| `<OutputPath>\<domain>\<run>\index.html` | Scope of the run (forest, domain, DC, account), inventory, links and Link Order per domain/OU/site, effective precedence, change log |
| `<run>\GPOs\<name>.html` | One page per GPO following the documentation template |
| `<run>\Reports\` | Native `Get-GPOReport` HTML and XML per GPO |
| `<run>\AllGPOs.html` | Native report of all GPOs |
| `<run>\Backup\` | `Backup-GPO -All` (restore commands are printed on each GPO page) |
| `<run>\*.csv` | `Inventory`, `Links`, `Containers`, `EffectivePolicy`, `Settings`, `RegistryValues`, `Findings`, `Conflicts` |
| `<OutputPath>\<domain>\GPOMetadata.csv` | Manually maintained: owner, purpose, affected users/computers, side effects, test, approval |
| `<OutputPath>\<domain>\ChangeLog.csv` | Changes detected between runs (settings, links, status, WMI filter, inheritance) |
| `<OutputPath>\<domain>\State\` | Snapshots used for change detection |

A GPO page contains: general information, scope (OUs, domain, security filtering, WMI filter, enforced,
block inheritance), configuration by category (Windows settings, security settings, administrative
templates, software installation, scripts, folder redirection), purpose, impact, test and approval, change
log, and rollback.

## Compare two assessments (what changed?)

`Compare-GPODocumentation` compares two run folders of `New-GPODocumentation` and answers: *what changed from the
old assessment to the new one?* It reads only the CSV files of the runs, so it works offline, for example on
documentation archived from a customer.

```powershell
# The two most recent runs of a domain
Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Docs\customer.local\Comparisons

# Two specific runs
Compare-GPODocumentation -ReferencePath D:\Docs\customer.local\20261001-090000 `
    -DifferencePath D:\Docs\customer.local\20261207-153000 -OutputPath D:\Reports
```

The result (objects, plus `GPORunCompare_<old>_vs_<new>.html` and `.csv` with `-OutputPath`) contains:

| Area | Reported changes |
| --- | --- |
| `GPO` | added, removed, renamed (matched by GPO id), status, WMI filter, security filtering, owner, description |
| `Link` | added, removed, Link Order, enforced, enabled |
| `Container` | new or removed OUs |
| `Inheritance` | Block Inheritance switched on or off |
| `Setting` | added, removed and changed settings (old and new value) of GPOs present in both runs |

Runs created by version 1.0.0 (without `GpoId` in `Settings.csv` and without `Containers.csv`) can be compared as
well. In that case settings are matched via the GPO name, and container changes are limited to Block Inheritance
of OUs that have links.

## Compare GPOs from files (offline, baselines)

`Compare-GPOReportFile` compares two GPOs without a domain, a domain controller or the GroupPolicy module. Each path is
a GPO report XML file (`Get-GPOReport -ReportType Xml`, or `<run>\Reports\*.xml`) or a GPO backup folder (`{GUID}` with
`gpreport.xml`, as written by `Backup-GPO`, by this tool in `<run>\Backup\` and in Microsoft security baselines).
Typical uses: GPO versus a Microsoft baseline, GPO versus an old backup, GPO of customer A versus customer B.

```powershell
Compare-GPOReportFile -ReferencePath '.\Baseline\GPOs\{GUID}' -DifferencePath '.\Backup\{GUID}' -OutputPath C:\Reports
```

Registry values (`registry.pol`) are included for backup folders, a bare XML file does not contain them
(`-SkipRegistryPol` leaves them out). The result, the console summary and the HTML/CSV report are the same as for
`Compare-GPO`.

## Find GPOs without settings

`Get-EmptyGPO` finds GPOs that do not contain a single configured setting. A **linked** empty GPO has no effect,
but still clutters the link order and is processed by every client, so it is a clean-up candidate.

```powershell
Get-EmptyGPO -LinkedOnly | Format-Table GpoName, LinkedTo
Get-EmptyGPO -Domain customer.local -Credential $cred | Export-Csv EmptyGpos.csv -NoTypeInformation
```

- A GPO is empty when neither the computer nor the user configuration holds a configured setting. A GPO whose
  sections are only *disabled* but still hold settings is not empty (it is reported as `AllSettingsDisabled`).
- Links on the domain, OUs and sites are considered; disabled links are marked `(disabled)` and do not count as
  active (`-LinkedOnly` needs at least one enabled link).
- A GPO whose report cannot be read is returned with `IsEmpty = $null` and `ReadError`, never as empty or fine.
- `New-GPODocumentation` reports the same: finding `EmptyLinked` (linked and empty) or `Empty` (not actively
  linked) on the GPO page, in the new **Hinweise** table of `index.html` and in `Findings.csv`.

## Admin forest / other domain (cross-forest)

Typical setup: the customer has a separate **admin forest**. You log on to a member server of the customer
domain with a privileged admin forest account that has rights in the customer forest.

**Which domain is documented?**

| Call | Documented domain |
| --- | --- |
| no `-Domain`, no `-Server` | the domain of **this computer** (the member server), never the domain of the logged-on account |
| `-Domain customer.local` | that domain |
| `-Server dc01.customer.local` only | the domain of that domain controller |

**Which account is used?**

| Call | Account for all access to the target domain |
| --- | --- |
| no `-Credential` | the current account |
| `-Credential (Get-Credential)` | the given account (UPN `adm@adminforest.local` or `ADMINFOREST\adm`) |

```powershell
# Run on a member server of customer.local, logged on as admin forest account
Import-Module .\GPODocumentation.psd1
$cred = Get-Credential 'adm-jt@adminforest.local'

# Documents customer.local (domain of the member server) as the dedicated admin account
New-GPODocumentation -OutputPath D:\Docs -Credential $cred -Verbose

# Explicitly document another domain/forest
New-GPODocumentation -Domain other.customer.com -Credential $cred -OutputPath D:\Docs

# Compare / server comparison with the same options
Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -Credential $cred
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -Credential $cred
```

How it works:

- The `GroupPolicy` cmdlets have no `-Credential` parameter. The module therefore logs on with
  `LOGON32_LOGON_NEW_CREDENTIALS` and impersonates it on the current thread, the same mechanism as
  `runas /netonly`. Local file access (output folder) stays with the current user, every network access to the
  target domain (LDAP, ADWS, RPC, SYSVOL) uses the given account. `Invoke-AsCredential` is exported if you
  want to use it for your own GroupPolicy calls.
- Before anything is read, `Resolve-GPOTarget` locates a domain controller, queries the domain with the
  credential and fails with a clear message when the account is wrong or the domain is unreachable (the
  netonly logon itself never validates a password).
- One domain controller is used for the whole run, so inventory, links and reports are consistent.
- Output goes to `<OutputPath>\<domain>\...`. Change log, metadata and snapshots are per domain, so several
  customers can share one output root without mixing.
- The index page lists forest, domain, domain controller, executing account and computer, and the change log
  records the executing account (`RecordedBy`).

Prerequisites:

- Name resolution (DNS) for the target domain and network access to a domain controller (ADWS 9389, LDAP,
  RPC, SMB to SYSVOL).
- The account needs read access to the GPOs and containers (Domain Admin or delegated "read GPO"); for
  `Compare-GroupPolicySettings` also WMI/RPC access to the servers.
- With a trust, Kerberos is used when the admin forest's KDC is reachable, otherwise NTLM.
- Windows only (RSAT). The module cannot authenticate as a different account for a *local* file path;
  use a share the current user can write to as `-OutputPath`.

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

The message contains GPO names, containers and account names, never a password value (the `cpassword` scan only
reports the file name). Decide whether that may leave your network before you use a public service.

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

## Batch operation: several domains and forests from one admin host

`Invoke-GPODocumentationBatch` documents any number of domains or forests in one run from a JSON file and reports the
result of each domain to a ticket system. That is the enterprise setup: **one central admin host**, one scheduled task,
a service account per customer domain, and the findings and changes end up as tickets, incidents or alerts.

```powershell
Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError
```

Two ways to run it (also mixed in one file):

| Mode | Target in the file | What happens |
| --- | --- | --- |
| **Central host, cross-forest** | `domain` (+ optional `server`) and `credential` | The target domain is reached over the network with the credential of that domain (netonly logon, the local session stays as it is). |
| **Local, per domain** | no `domain`, no `credential` | The domain of the computer is documented as the account that runs the task. Typical for a member server of the customer. |

**Requirements for the central host:** the target domains must be resolvable (DNS conditional forwarder, or give a
domain controller with `server`), and the host must reach a domain controller of each domain: AD Web Services
(TCP 9389), LDAP (389), Kerberos (88) / NTLM, SMB to SYSVOL (445), DNS; for `-ResolveChangedBy` also remote event log
access (RPC). Check with `Test-NetConnection dc01.customer.local -Port 9389`. A read-only account without administrative
rights is enough to document GPOs (authenticated users may read them; verified in a lab with a Domain Users account:
documentation, backup, SYSVOL scan and registry values work); `resolveChangedBy` additionally needs read
access to the Security log of the domain controllers (group *Event Log Readers*). **Use a service account that can read every GPO**: the read permission of the GPO itself counts, a domain-wide group
membership is not enough. A GPO without read permission for the account is invisible. It shows up as a `DanglingLink`
finding with its id and as `GpoNotVisible` in the change log, and the documentation of that GPO is missing. Always run a
target with the same account, otherwise the change log mixes up "removed" and "not visible".

**Secrets are never part of the file.** Passwords, tokens and URLs are references: `{ "secret": "Name" }` (a
`Microsoft.PowerShell.SecretManagement` vault, optional `"vault"`), `{ "clixml": "path" }` (`Get-Credential | Export-Clixml`,
protected by DPAPI: only the same account on the same computer can read it, create it as the account that runs the
task) or `{ "env": "NAME" }` (environment variable, strings only). A URL may also be written directly as a string.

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

A complete example is in [Examples/batch-config.sample.json](Examples/batch-config.sample.json).

| Setting | Where | Meaning |
| --- | --- | --- |
| `outputPath` | file | Output root (same layout as `New-GPODocumentation`: `<outputPath>\<domain>\<run>`), plus `<outputPath>\Batch` for the summaries |
| `defaults` | file | Run settings and notification for all targets |
| `name` | target | Unique name (letters, digits, space, `.`, `_`, `-`); used for the console, the summary and the notification memory |
| `domain`, `server` | target | Target domain and optional domain controller; without `domain` the domain of the computer |
| `credential` | target | Reference (`secret` or `clixml`) of a PSCredential for that domain; without it the current account |
| `customerName`, `enabled` | target | Customer name in the reports (default: `name`); `false` skips the target unless it is named with `-Target` |
| `skipBackup`, `skipSites`, `skipSysvolScan`, `skipRegistryPol`, `skipHtmlReports`, `skipChangeOrigin`, `resolveChangedBy`, `requireComment` | defaults or target | true / false, same meaning as the parameters of `New-GPODocumentation` |
| `staleAfterDays`, `keepRuns`, `throttleLimit` | defaults or target | Numbers, same meaning as the parameters |
| `failOnFinding` | defaults or target | Finding codes that mark the target as failed (`FindingsExceeded`) for `-FailOnError`; the documentation is still written |
| `notification` | defaults or target | `format`, `uri`, `credential`, `headers`, `options`, `notifyOn`, `criticalFinding`, `repeat`, `maxItem` as for `Send-GPODocumentationNotification`, plus `onFailure` (default true) and `enabled`; `false` switches it off for a target |

A target notification with its own `format` or `uri` replaces `defaults.notification` completely (so that the credential of
one system is never sent to another); otherwise single settings override the defaults. Unknown settings are rejected, so
a typo does not silently disable something.

**What a run does:** every enabled target is documented one after the other (`New-GPODocumentation -Quiet`), then its
result goes to the configured destination (only changes and new critical findings, see above). A target that fails
(domain unreachable, wrong password, ...) never stops the others. If a notification is configured it also creates **one**
notification `DocumentationFailed` for the failed target, repeated only after the target worked in between, so a broken
nightly job is not silent and does not flood the ticket system. The console shows one line per target and a summary
table; `<outputPath>\Batch\batch-<time>.json` contains the same without any secret, and the summary objects are returned
(`Name`, `Domain`, `Status`, `GpoCount`, `ChangeCount`, `FindingCount`, `NotificationSent`, `Error`, ...).

| Parameter | Meaning |
| --- | --- |
| `-ConfigPath` | JSON file |
| `-Target` | Run only these targets (by name) |
| `-OutputPath` | Overrides `outputPath` |
| `-ValidateOnly` | Checks the file and resolves every secret, but contacts no domain and sends nothing; run it after every change of the file |
| `-FailOnError` | At the end, throw if a target failed, a `failOnFinding` code matched or a notification was not sent, so a scheduled task ends with a non-zero exit code |
| `-Quiet` | No console output |

```powershell
# Scheduled task on the central admin host (run as the service account that owns the secrets)
$action  = New-ScheduledTaskAction -Execute 'pwsh.exe' -Argument '-NoProfile -Command "Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError -Quiet"'
$trigger = New-ScheduledTaskTrigger -Daily -At 02:00
Register-ScheduledTask -TaskName 'GPO documentation' -Action $action -Trigger $trigger -User 'CORP\svc-gpodoc' -Password $pw -RunLevel Limited
```

The targets run one after the other. To run customers in parallel, start several tasks with different `-Target` lists.
Two runs of the same target at the same time must be avoided (use different start times).

## Who changed a GPO? (change origin)

The change log answers *what* changed since the last run. *When*, *where* and *by whom* come from AD, in two cheap
stages (never a query of all domain controllers):

| Stage | Switch | Result | Cost |
| --- | --- | --- | --- |
| 1 Replication metadata | on by default, `-SkipChangeOrigin` turns it off | `ChangedAt` and `ChangedOnDc`: time and the domain controller where the last change of the GPO (or of the link/inheritance attribute of the OU) was made | one `Get-ADReplicationAttributeMetadata` query per changed object against the DC in use |
| 2 Account | `-ResolveChangedBy` | `ChangedBy` (`DOMAIN\user`) from event 5136 in the Security log of **that one** originating DC, searched in a window of two minutes around the change | one event log query per changed object on one DC |

Notes: only changes since the last run are looked up (nothing happens in the first run or without changes). The audit
policy must already be active when the change is made; events are not created retroactively. If an
attribute changed several times between two runs, only the last change is visible. Stage 2 needs the audit policy
"Audit Directory Service Changes" on the DCs (with an audit entry on the GPO objects) and read access to the Security
log of the DC; if the event cannot be found, the entry says `nicht ermittelbar` and one warning explains why. Failures
never stop the documentation. `RecordedBy` ("Erstellt von") stays the account that ran the documentation; the AD facts
are shown in the column "Geändert (laut AD)" as `time / DC / account`.

## Performance: what costs time, and what to run first

Every run prints the duration of each step on the console (`[3/7] ... (12.4 s)`), and `Summary.json` contains
`Timings` (seconds per step) and `DurationSeconds`, so you can see where time goes in *your* forest. The ranking below
is derived from the number of remote calls and the amount of data per step, it is not a benchmark; typical for large
forests is that the reports and the backup dominate.

| Step | What happens | Cost driver | Switch |
| --- | --- | --- | --- |
| 3 Native reports | `Get-GPOReport -All` as HTML plus XML and HTML per GPO | (2 x GPOs) + 1 server-side report runs, usually the **most expensive** step | `-SkipHtmlReports` (keeps the XML, which is the basis of all settings) |
| 4 Backup | `Backup-GPO -All` copies every GPO incl. SYSVOL content | GPO size and number, disk and SMB I/O | `-SkipBackup` |
| 6 SYSVOL scan | recursive search for `cpassword` in the SYSVOL folder of every GPO | many small files over SMB, slow over WAN/VPN | `-SkipSysvolScan` |
| 6 Registry values | reads `registry.pol` of every GPO | 1-2 files per GPO, parallel on PowerShell 7 (`-ThrottleLimit`) | `-SkipRegistryPol` |
| 1 Inventory | `Get-GPO -All` and `Get-GPPermission` per GPO | 1 call per GPO | none |
| 2 Links | `Get-GPInheritance` per OU, plus the site links | 1 call per OU/site | `-SkipSites` (sites only) |
| 5, 7 Change detection, pages, CSV | local processing and file writes | number of settings, CPU and disk only | none |

**Recommended order**

1. **First run, documentation only:** `New-GPODocumentation -OutputPath D:\GPO-Dokumentation -SkipBackup -SkipSysvolScan -SkipHtmlReports`.
   This gives index, GPO pages, links, link order, settings, registry values, findings, conflicts and the change
   baseline without the slowest optional steps (backup, SYSVOL scan, native HTML reports; in a lab run the native
   reports took about 87 % of the time). The GPO pages then show "Backup vorhanden: Nein" and have no link to the
   native report.
2. **Then the complete run** (without the skip switches) when time is not an issue, for example at night or weekly:
   it adds the backup (needed for revision-proof rollback) and the `cpassword` security check.
3. Run the tool on a domain controller or a server in the same site as the DC (or pass a close DC with `-Server`) and
   use PowerShell 7 for the parallel reading of the registry values. Avoid running over a VPN.
4. Use `-KeepRuns` so old runs, which contain the backup, do not fill the disk.

The change log and the snapshots do not depend on the backup, so a mix of fast and complete runs works.

## Manually maintained fields (`GPOMetadata.csv`)

AD cannot know why a GPO exists or who approved it. These fields are kept in `<OutputPath>\<domain>\GPOMetadata.csv`
(next to the run folders, so it survives all runs and `-KeepRuns`):

| Column | Shown on the GPO page in |
| --- | --- |
| `Verantwortlicher` | General information |
| `Zweck`, `BetroffeneSysteme` | Purpose of the policy |
| `BetroffeneBenutzergruppen`, `BetroffeneComputer`, `Nebenwirkungen`, `Abhaengigkeiten` | Impact |
| `Testumgebung`, `Testdatum`, `Tester`, `FreigabeDurch` | Test and approval |
| `RollbackHinweis` | Rollback |

1. Run the tool once: it adds a row with empty fields for every new GPO (matched by `GpoId`).
2. Fill in the columns (Excel or any editor, save as UTF-8 with `;` as separator) and run the tool again.
3. The values appear on the GPO pages; fields that are still empty show an orange placeholder with the column name.

Existing entries are never overwritten, only `GpoName` is refreshed. If `Zweck` is empty, the GPMC comment is shown
as the purpose (marked "aus AD-Beschreibung"). The affected containers (active links) are filled in automatically.
The fields are not part of the CSV exports, findings or comparisons.

## Notes
- Fields that AD cannot know (owner, purpose, test, approval) come from `GPOMetadata.csv`. Rows are created
  automatically for new GPOs and are never overwritten.
- The change log records *what* changed since the last run. `RecordedBy` is the account that generated the
  documentation; *when*, *where* and (optionally) *by whom* a change was made are in `ChangedAt`, `ChangedOnDc` and
  `ChangedBy` (see "Who changed a GPO?").
- "Created by" is the GPO owner.
- Effective precedence considers Enforced and Block Inheritance. Security filtering, WMI filters and site
  links are not part of that calculation.
- Setting values are flattened generically (`path=value`), so every extension type is covered. Use the native
  report for the formatted view.

## Security and hygiene checks

`New-GPODocumentation` adds these findings (GPO page, **Hinweise** table in `index.html`, `Findings.csv`, console):

| Code | Meaning |
| --- | --- |
| `CpasswordFound` | A GPP file in SYSVOL (Groups.xml, Services.xml, ScheduledTasks.xml, DataSources.xml, Drives.xml, Printers.xml) contains a `cpassword` (MS14-025). The password value is never read out or logged, only the file name. Skip with `-SkipSysvolScan` |
| `NoAuthenticatedUsersRead` | Neither Authenticated Users nor Domain Computers can read the GPO, so user policy is not applied since MS16-072 |
| `NonAdminEdit` | A non-administrative account may edit the GPO (Domain/Enterprise Admins, Group Policy Creator Owners, SYSTEM, Administrators are allowed) |
| `UnknownTrustee` | The ACL contains unresolved SIDs (deleted accounts or groups) |
| `DanglingLink` | A link points to a GPO that no longer exists |
| `Stale` | Not modified for `-StaleAfterDays` days (off by default) |
| `NoComment` | No GPO comment maintained (only with `-RequireComment`) |
| `EmptyLinked`, `Unlinked`, `AllSettingsDisabled`, `ReportFailed`, ... | see above |

Delegation checks use SIDs, so they work on localized systems. A GPO folder in SYSVOL that cannot be read is
reported as a warning and never treated as clean.

## Setting conflicts

`Conflicts.csv` and the **Einstellungskonflikte** table in `index.html` list settings that are configured with
different values in several GPOs that apply to the same container. The GPO with the lowest precedence number wins;
the others are shown as overridden. Identical conflicts of several OUs are merged. Only categories with a single
value per setting are checked (administrative templates, security settings, Windows settings), list-like
categories (scripts, software installation, preferences) are skipped. Security filtering and WMI filters are not
considered. `Get-GPOSettingConflict` is available as a command as well.

## Registry values (key, value name, type, data)

The native GPO report does not contain the registry key and value name of an administrative template. The tool reads
`registry.pol` (`Machine` and `User`) of every GPO from SYSVOL and documents the result in the category
**Registry-Werte** of the GPO page, in `Settings.csv` (`Extension` = `registry.pol`) and in `RegistryValues.csv`
(`Hive`, `Key`, `ValueName`, `Type`, `Data`). With these values a setting can be looked up in tools such as
<https://gpsearch.azurewebsites.net/> (search by registry key or value name). Delete markers (`**del.`,
`**DeleteValues`, `**DeleteKeys`) are shown as such, a GPO folder that cannot be read raises a warning. The values take
part in `Compare-GPO`, `Compare-GroupPolicySettings`, the run comparison and the conflict detection. Skip with
`-SkipRegistryPol`; `Get-GPORegistryPolicy -Path <registry.pol>` reads a single file. On PowerShell 7+ the files of
20 or more GPOs are read in parallel (`-ThrottleLimit`, default 8, also with `-Credential`); Windows PowerShell 5.1 reads
sequentially.

## Comments

The GPO comment (GPMC: *Properties > Comment*) is read and shown as **Kommentar (GPMC)** on the GPO page, as a
column in the index, in `Inventory.csv` (`Description`) and in the comparison (`Compare-GPODocumentation`). Comments
of individual administrative-template settings are read from the GPO report into the `Comment` column of
`Settings.csv` and shown next to the setting; a changed comment counts as a difference in `Compare-GPO`.

## Automation, integrity and housekeeping

| Feature | Description |
| --- | --- |
| `Summary.json` | Machine readable result of every run (counts, findings by code, findings) |
| `Manifest.sha256` | SHA256 of every file of the run (`sha256sum -c` compatible). `Test-GPODocumentationIntegrity -RunPath ...` reports Modified, Missing and Added files (revision proof) |
| `-KeepRuns <n>` / `Remove-GPOOldRun` | Keep only the newest n runs (minimum 2); ChangeLog, metadata and State are never deleted; `-WhatIf` supported |
| `-FailOnFinding <codes>` | Documentation is written first, then a terminating error is raised if one of the codes occurs (non-zero exit code for scheduled tasks and CI) |
| `-CustomerName` | Shown in the reports, the console banner and `Summary.json` |
| Filter box | The index has a client-side filter for the GPO, findings and conflict tables (works offline) |

```powershell
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso' -KeepRuns 12 `
    -StaleAfterDays 730 -FailOnFinding CpasswordFound, NoAuthenticatedUsersRead -Quiet
Test-GPODocumentationIntegrity -RunPath D:\Docs\corp.local\20261207-153000 | Where-Object Status -ne OK
```

## Console output

Every command that produces a result prints a compact, colored summary to the console, and still returns its
objects: `New-GPODocumentation` (banner with forest, domain, DC and account, six progress steps, summary of
findings), `Compare-GPODocumentation` (changes per area with `[ADD ]` / `[DEL ]` / `[CHG ]` markers),
`Compare-GPO` and `Compare-GroupPolicySettings` (settings table). The output is plain ASCII (boxes, tables and
markers), so it looks the same in Windows PowerShell 5.1 and PowerShell 7 in any console font or code page.

The object returned by `New-GPODocumentation` shows only the key properties (domain, paths, counts, duration). The
findings are in `$result.Findings` (`GpoName`, `Code`, `Finding` as plain text), for example
`$result.Findings | Format-Table GpoName, Code, Finding -Wrap`; `$result | Format-List *` shows everything.

```text
+------------------------------------------------------------------+
| GPODocumentation 1.3.0 - Summary                                 |
+------------------------------------------------------------------+
| Domain: customer.local                                           |
| Run:    20261207-153000 (2026-12-07 15:30)                       |
+------------------------------------------------------------------+

-- Overview ---------------------------------------------------------
[INFO] 6 GPOs, 2 containers with links, 4 links
[WARN] 1 linked GPO(s) without any setting (no effect)
[WARN] 2 GPO(s) not linked anywhere
```

- `-Quiet` suppresses the console output (the objects are still returned), useful in scripts and scheduled tasks.
- The `NO_COLOR` environment variable disables colors.
- The output goes to the host only and never into the object pipeline, so `$r = New-GPODocumentation` or
  `| Export-Csv` are not affected.
- `Show-GPODocumentationSummary -RunPath <run folder>` shows the summary of an existing run offline (it reads the
  run's CSV files); `Show-GPORunComparison` and `Show-GPOSettingComparison` render stored comparison results.

## Input validation

Parameters are checked before anything is executed, with a clear message:

- `-Domain`, `-Server`, `-DomainName`: DNS or NetBIOS name only. A DN (`DC=corp,DC=local`), URL, `DOMAIN\name`,
  blanks or wildcards are rejected. If `-Domain` is actually a domain controller name, the error tells you to use
  `-Server`.
- `-ServerName`: host name, FQDN or `domain\computer`.
- `-Credential`: needs `DOMAIN\user` or `user@domain` (a plain user name would be a local account) and a password.
- Paths: `-OutputPath` must not be an existing file, `-OutputFilePath` not an existing folder, run folders must
  exist; relative paths are resolved against the current PowerShell location.
- Comparing something with itself (same GPO, same server, same run folder) is refused.

## Tests

```powershell
Invoke-Pester -Path .\GPODocumentation.Tests.ps1, .\GPODocumentation.Contract.Tests.ps1, .\GPODocumentation.Batch.Tests.ps1
```

- `GPODocumentation.Tests.ps1`: unit tests of the logic (parsing, comparison, rendering, validation).
- `GPODocumentation.Batch.Tests.ps1`: batch operation (JSON configuration, secret references, targets, notifications).
- `GPODocumentation.Contract.Tests.ps1`: protects against calling `GroupPolicy`/`ActiveDirectory` cmdlets with
  parameters that do not exist. A static check parses the module and verifies every named and splatted parameter
  against the real cmdlet (or the documented parameter list when RSAT is not installed). End-to-end tests run the
  whole documentation, both comparisons and `Get-EmptyGPO` against mocks that keep the real parameter sets and
  fail on any warning. No RSAT and no domain are needed.

## Command reference

Main commands (all have comment-based help: `Get-Help <command> -Full`):

| Command | Purpose |
| --- | --- |
| `New-GPODocumentation` | Documents a domain: index, GPO pages, CSV files, backup, change log |
| `Invoke-GPODocumentationBatch` | Documents several domains / forests from one admin host (JSON configuration, secret references) and reports each to a ticket system |
| `Compare-GPODocumentation` | Compares two documentation runs (what changed?) |
| `Compare-GPO` | Compares two GPOs of a domain |
| `Compare-GPOReportFile` | Compares two GPOs offline from report XML files or backup folders |
| `Compare-GroupPolicySettings` | Compares the applied GPOs of two member servers |
| `Get-EmptyGPO` | Finds GPOs without settings (linked ones without effect) |
| `Get-GPOSettingConflict` | Settings configured differently in GPOs of the same container |
| `Get-GPOCpassword` | SYSVOL scan for GPP `cpassword` (MS14-025) |
| `Get-GPORegistryPolicy` | Reads a `registry.pol` file (key, value name, type, data) |
| `Test-GPODocumentationIntegrity`, `Write-GPORunManifest` | Verify or write the SHA-256 manifest of a run |
| `Remove-GPOOldRun` | Deletes old runs, keeps the newest n |
| `Send-GPODocumentationNotification` | Sends changes and new critical findings to Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk or any JSON webhook |
| `Show-GPODocumentationSummary`, `Show-GPORunComparison`, `Show-GPOSettingComparison` | Console summaries of existing results |
| `Resolve-GPOTarget`, `Invoke-AsCredential` | Target domain detection and alternate network credentials |

Building blocks (exported for reuse and for the tests): `Get-GPOInventory`, `Get-GPOContainerInventory`,
`Get-GPOSiteContainerInventory`, `ConvertFrom-GPLink`, `ConvertFrom-GPOReportXml`, `Export-GPOReportSet`, `Backup-GPOSet`,
`ConvertTo-GPOLinkRow`, `Get-GPOEffectiveOrder`, `Get-GPOFinding`, `Get-GPOSettingRow`, `Compare-GPOSettingRow`,
`Get-GPORegistrySettingRow`, `Get-GPOReportRegistryRow`, `Get-GPORegistryRowBatch`, `Get-AppliedGroupPolicies`,
`Get-GroupPolicySettings`, `New-GPOSnapshot`, `Compare-GPOSnapshot`, `Save-GPOSnapshot`, `Get-LatestGPOSnapshot`,
`Import-GPOMetadata`, `Update-GPOMetadataFile`, `Add-GPOChangeLog`, `Get-GPOChangeLog`, `Get-GPOChangeOrigin`,
`Get-GPOChangeActor`, `Add-GPOChangeOrigin`, `New-GPONotice`, `New-GPONotificationPayload`, `Get-GPONotificationState`,
`Read-GPOBatchConfig`, `Resolve-GPOBatchReference`, `Import-GPORun`,
`Compare-GPORunData`, `New-GPODocumentPage`, `New-GPOIndexPage`, `New-GPOComparePage`, `New-GPORunComparePage`,
`ConvertTo-SafeFileName`, `Write-Utf8File`.

The release history is in [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE). Provided as is, without warranty. Test in a lab first; the module only reads from AD and
GPOs (`Backup-GPO` writes to the output folder), but it runs with the privileges of the account you give it.
