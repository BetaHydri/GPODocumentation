# Batch operation: several domains and forests from one admin host

English | [Deutsch](batch.de.md)

[Documentation index](README.md) > Batch operation

One JSON file, one scheduled task, any number of domains and forests. Related topics:
[Cross-forest](cross-forest.md) (the credential mechanism), [Notifications](notifications.md) (the ticket systems),
[Performance](performance.md) (switches for big forests).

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

## Architecture

```mermaid
flowchart LR
    ADMIN["Central admin host<br/>one scheduled task<br/>batch.json and secret store"]
    subgraph TARGETS["Target domains"]
        T1["Contoso<br/>contoso.local<br/>cross-forest, own credential"]
        T2["Fabrikam<br/>corp.fabrikam.com<br/>cross-forest, own credential"]
        T3["Local<br/>domain of the host<br/>local mode, current account"]
    end
    OUT["Output root<br/>domain and run per target<br/>Batch summaries"]
    TICKET["Ticket system or webhook<br/>per target or default"]

    ADMIN -->|"netonly logon"| T1
    ADMIN -->|"netonly logon"| T2
    ADMIN -->|"as the task account"| T3
    ADMIN --> OUT
    ADMIN --> TICKET
```

## What a run does for each target

```mermaid
flowchart TD
    START["Invoke-GPODocumentationBatch"] --> READ["Read batch.json and validate it"]
    READ --> VO{"-ValidateOnly?"}
    VO -->|"yes"| VOEND["Resolve every secret. No domain contacted, nothing sent"]
    VO -->|"no"| NEXT["Next enabled target"]
    NEXT --> SECRET["Resolve secrets<br/>secret, clixml or env"]
    SECRET --> DOC["New-GPODocumentation -Quiet"]
    DOC --> OK{"Documentation succeeded?"}
    OK -->|"no"| FAILED["Status Failed<br/>the other targets continue"]
    FAILED --> NF{"Notification configured and DocumentationFailed not yet reported?"}
    NF -->|"yes"| SENDF["Send one DocumentationFailed notice"]
    NF -->|"no"| SUMMARY
    SENDF --> SUMMARY
    OK -->|"yes"| FE{"A failOnFinding code matched?"}
    FE -->|"yes"| FEX["Status FindingsExceeded<br/>documentation is still written"]
    FE -->|"no"| NOTIFY
    FEX --> NOTIFY["Send-GPODocumentationNotification<br/>changes and new critical findings"]
    NOTIFY --> SUMMARY["Add the target to the summary"]
    SUMMARY --> MORE{"More targets?"}
    MORE -->|"yes"| NEXT
    MORE -->|"no"| JSON["Write Batch summary json without secrets"]
    JSON --> FOE{"-FailOnError and a target failed, a code matched or a notice was not sent?"}
    FOE -->|"yes"| THROW["Throw an error<br/>scheduled task ends with exit code not 0"]
    FOE -->|"no"| DONE["Return the summary objects"]
```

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

A complete example is in [Examples/batch-config.sample.json](../Examples/batch-config.sample.json).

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
| `benchmark`, `evaluateWmiFilter`, `benchmarkRecurse` | defaults or target | true / false: rate the hardening against security benchmarks ([Security benchmark](benchmark.md)); `"benchmark": false` on a target switches it off even when the defaults enable it; `benchmarkRecurse` rates all Windows servers below each `benchmarkTargetOu` one by one |
| `benchmarkProfile`, `benchmarkComputer`, `benchmarkTargetOu` | defaults or target | Lists of texts (profiles, computers, OU distinguished names); need `"benchmark": true` |
| `baselinePath`, `baselineName`, `deviationFile` | defaults or target | Texts (`%ENV%` is expanded): folder with the baseline GPO backups, its profile name, CSV with justified deviations; the paths must exist (also checked by `-ValidateOnly`) |
| `benchmarkLanguage` | defaults or target | `de` (default) or `en`: language of the benchmark report `SecurityBenchmark.html` only, if it should differ from `language` ([Report language](benchmark.md#report-language)) |
| `language` | defaults or target | `de` (default) or `en`: language of all generated pages and finding texts, like `-Language` ([Output](output.md#language-of-the-generated-pages)); it does not need `benchmark` |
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

## See also

- [Cross-forest](cross-forest.md): how the credential of a target domain is used
- [Notifications](notifications.md): formats, dedup memory and the ticket systems behind `notification`
- [Who changed a GPO?](change-origin.md): `resolveChangedBy` and `skipChangeOrigin`
- [Automation, integrity and housekeeping](automation.md): `failOnFinding`, `keepRuns`
- [Performance](performance.md): `skipBackup`, `skipHtmlReports` and friends
