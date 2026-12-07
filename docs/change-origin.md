# Who changed a GPO? (change origin)

English | [Deutsch](change-origin.de.md)

[Documentation index](README.md) > Change origin

When, where and by whom a GPO was changed, in two cheap stages. Related topics: [Output](output.md) (`ChangeLog.csv`),
[Performance](performance.md), [Notifications](notifications.md).

## Who changed a GPO? (change origin)

The change log answers *what* changed since the last run. *When*, *where* and *by whom* come from AD, in two cheap
stages (never a query of all domain controllers):

| Stage | Switch | Result | Cost |
| --- | --- | --- | --- |
| 1 Replication metadata | on by default, `-SkipChangeOrigin` turns it off | `ChangedAt` and `ChangedOnDc`: time and the domain controller where the last change of the GPO (or of the link/inheritance attribute of the OU) was made | one `Get-ADReplicationAttributeMetadata` query per changed object against the DC in use |
| 2 Account | `-ResolveChangedBy` | `ChangedBy` (`DOMAIN\user`) from event 5136 in the Security log of **that one** originating DC, searched in a window of two minutes around the change | one event log query per changed object on one DC |

```mermaid
flowchart TD
    RUN["New-GPODocumentation compares the run with the last one"] --> Q0{"Change found?"}
    Q0 -->|"no, or first run"| NONE["Nothing is looked up"]
    Q0 -->|"yes"| S1["Stage 1: replication metadata<br/>on by default, -SkipChangeOrigin turns it off<br/>one query per changed object against the DC in use"]
    S1 --> R1["ChangedAt and ChangedOnDc<br/>time and originating domain controller"]
    R1 --> Q1{"-ResolveChangedBy set?"}
    Q1 -->|"no"| E1["Entry shows time and DC"]
    Q1 -->|"yes"| S2["Stage 2: event 5136 in the Security log<br/>of that one originating DC only<br/>window of two minutes around the change"]
    S2 --> Q2{"Event found?"}
    Q2 -->|"yes"| R2["ChangedBy DOMAIN user<br/>column Geändert laut AD shows time, DC, account"]
    Q2 -->|"no"| R3["nicht ermittelbar (reason)<br/>one warning explains why<br/>the documentation continues"]
```

Notes: only changes since the last run are looked up (nothing happens in the first run or without changes). The audit
policy must already be active when the change is made; events are not created retroactively. If an
attribute changed several times between two runs, only the last change is visible. Stage 2 needs the audit policy
"Audit Directory Service Changes" on the DCs (with an audit entry on the GPO objects) and read access to the Security
log of the DC; if the event cannot be found, the entry says `nicht ermittelbar` and one warning explains why. Failures
never stop the documentation. `RecordedBy` ("Erstellt von") stays the account that ran the documentation; the AD facts
are shown in the column "Geändert (laut AD)" as `time / DC / account`.

## See also

- [Batch operation](batch.md): the settings `resolveChangedBy` and `skipChangeOrigin` per target
- [Cross-forest](cross-forest.md): remote access to the event log of the DC
- [Notifications](notifications.md): `changedAt`, `changedOnDc` and `changedBy` in the message
