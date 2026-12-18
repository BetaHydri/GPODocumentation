# GPODocumentation: documentation

English | [Deutsch](README.de.md)

[Project README](../README.md) > Documentation index

GPODocumentation is a PowerShell module that creates **revision-proof documentation of Active Directory Group
Policy** (inventory, links and Link Order per OU, effective precedence, settings, change log, backup/rollback) and
**compares GPOs**, the GPOs that apply to two servers (queried remotely from the admin host), and **two assessments over time**. This index shows how the pieces fit
together and which document you need.

## Overall flow

```mermaid
flowchart TD
    subgraph SRC["Sources"]
        AD["Active Directory<br/>GroupPolicy and ActiveDirectory module"]
        SYSVOL["SYSVOL<br/>registry.pol and GPP files"]
        REPL["Replication metadata"]
        EVT["Security log event 5136<br/>optional"]
    end

    subgraph RUN["New-GPODocumentation"]
        S1["1 Inventory"] --> S2["2 Links and Link Order"]
        S2 --> S3["3 Native reports"]
        S3 --> S4["4 Backup"]
        S4 --> S5["5 Change detection"]
        S5 --> S6["6 Security checks, registry values, conflicts"]
        S6 --> S7["7 Pages, CSV, Summary, manifest"]
    end

    subgraph OUT["Outputs"]
        O1["index.html"]
        O2["GPO pages"]
        O3["CSV files"]
        O4["Summary.json"]
        O5["Manifest.sha256"]
        O6["Backup"]
        O7["ChangeLog.csv"]
    end

    subgraph NEXT["Follow-ups"]
        F1["Compare-GPODocumentation<br/>what changed between two runs"]
        F2["Send-GPODocumentationNotification<br/>Teams, Slack, ticket systems"]
        F3["Invoke-GPODocumentationBatch<br/>runs New-GPODocumentation per target and notifies"]
    end

    SRC --> RUN
    RUN --> OUT
    OUT --> NEXT
```

## Documents

### Getting started

| Document | Description |
| --- | --- |
| [Getting started](getting-started.md) | Requirements, quick start and a table "I want to ... command ... document" |

### Documenting

| Document | Description |
| --- | --- |
| [Output](output.md) | Folder layout and files that `New-GPODocumentation` writes, content of a GPO page |
| [Manual fields](metadata.md) | `GPOMetadata.csv`: owner, purpose, test and approval of a GPO |
| [Findings](findings.md) | Security and hygiene checks and setting conflicts |
| [Settings](settings.md) | Registry values (key, value name, type, data) and comments |
| [Automation](automation.md) | `Summary.json`, `Manifest.sha256`, `-KeepRuns`, `-FailOnFinding` |
| [Cross-forest](cross-forest.md) | Document another domain or forest from an admin forest account |

### Comparing

| Document | Description |
| --- | --- |
| [Comparing](compare.md) | Two assessments, two GPOs, GPOs from files and baselines, two servers, GPOs without settings |
| [Effective policy](effective-policy.md) | Which GPOs apply to a computer or user: security filtering (groups), WMI filters, disabled sections |
| [Security benchmark](benchmark.md) | Score and report of the hardening of domain controllers and member servers (Microsoft baseline, CIS, STIG, own baseline), CSV files for Excel; which baseline fits which Windows version, `New-GPOBenchmarkCatalog` and how to keep baselines and STIGs current |

### Operating at scale

| Document | Description |
| --- | --- |
| [Batch operation](batch.md) | Several domains and forests from one admin host with one JSON file |
| [Notifications](notifications.md) | Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie, Splunk and any JSON webhook |
| [Change origin](change-origin.md) | Who changed a GPO, when and on which domain controller |
| [Performance](performance.md) | What costs time in a run and what to run first |

### Reference

| Document | Description |
| --- | --- |
| [Console and validation](console-and-validation.md) | Console output, `-Quiet`, and the checks of parameter values |
| [Reference](reference.md) | Command reference, notes, tests |

## Which document do I need?

| Scenario | Start with | Then |
| --- | --- | --- |
| Single domain, documentation and findings | [Getting started](getting-started.md) | [Output](output.md), [Findings](findings.md), [Manual fields](metadata.md) |
| Customer on site: member server of the customer domain, admin forest account | [Cross-forest](cross-forest.md) | [Output](output.md), [Comparing](compare.md) |
| Central admin host with several domains and forests | [Batch operation](batch.md) | [Cross-forest](cross-forest.md), [Automation](automation.md) |
| Ticket system or chat integration | [Notifications](notifications.md) | [Batch operation](batch.md) |
| Who changed what, and what changed since the last assessment | [Change origin](change-origin.md) | [Comparing](compare.md) |
| Big forests, runs that take too long | [Performance](performance.md) | [Batch operation](batch.md), [Automation](automation.md) |
| Rate the hardening of servers, keep the baseline or STIG of my Windows Server version current | [Security benchmark](benchmark.md) | [Effective policy](effective-policy.md), [Batch operation](batch.md) |

## See also

- [Release history](../CHANGELOG.md)
- [License](../LICENSE)
