# Admin forest / other domain (cross-forest)

English | [Deutsch](cross-forest.de.md)

[Documentation index](README.md) > Cross-forest

How to document a domain or forest other than your own with the account of an admin forest. For many targets from one
host see [Batch operation](batch.md).

## Admin forest / other domain (cross-forest)

Typical setup: the customer has a separate **admin forest**. You log on to a member server of the customer
domain with a privileged admin forest account that has rights in the customer forest.

**Which domain is documented?**

| Call | Documented domain |
| --- | --- |
| no `-Domain`, no `-Server` | the domain of **this computer** (the member server), never the domain of the logged-on account |
| `-Domain customer.local` | that domain |
| `-Server dc01.customer.local` only | the domain of that domain controller |
| `-Forest` (plus one of the above for the start domain) | **every domain of the forest** of that domain: root, child and tree domains |

**Whole forest (`-Forest`).** `New-GPODocumentation -Forest` reads the list of domains of the forest and documents them one after the
other with the same parameters (`-Benchmark`, `-KeepRuns`, ...). Each domain gets its own folder `<OutputPath>\<domain>\<run>` with its own change log
and metadata. Without `-Forest` the behavior is unchanged: only the domain of the computer (or `-Domain`) is documented. The account needs read access to
the GPOs of every domain (an admin forest account with rights in the whole forest, or Enterprise Admins / a forest wide delegation); `-Server` only applies to the
start domain, a domain controller is located for each other domain. A domain that fails does not stop the others: after all domains the command
throws and lists the failed ones, the results of the successful domains are returned. The console ends with a table per domain. Trusts to other forests are
not followed; document another forest with its own call or batch target.

```powershell
New-GPODocumentation -Forest -OutputPath D:\Docs -Credential (Get-Credential 'adm-jt@adminforest.local')

# Skip a domain that is known to be unreachable
New-GPODocumentation -Forest -ExcludeDomain 'old-branch.corp.local' -OutputPath D:\Docs
```

**An unreachable domain controller.** For each domain a domain controller with Active Directory Web Services (TCP 9389) is located. If it does not answer, the
module asks the locator again and reads the DNS SRV records of the domain, skips hosts that do not answer on TCP 9389 and uses the first domain controller that
works (a warning names it). If none works, the error lists every tried host with its reason and the usual causes (DNS, firewall for TCP 9389, the service
"Active Directory Web Services" on the domain controllers); you can then name a reachable one with `-Server`. Wrong credentials are reported as such and do not
start a search. With `-Server` no other domain controller is tried.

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

## How the netonly credential works

```mermaid
flowchart LR
    HOST["Central host or member server<br/>runs as the current user"]
    CRED["-Credential<br/>admin forest account"]
    LOGON["Netonly logon<br/>LogonUser with LOGON32_LOGON_NEW_CREDENTIALS<br/>impersonated on the current thread"]
    RESOLVE["Resolve-GPOTarget<br/>locate one DC, test the account"]
    DC["Domain controller of the target domain<br/>LDAP, ADWS, RPC, SMB to SYSVOL"]
    OUT["Output folder<br/>local file access as the current user"]
    FAIL["Clear error message<br/>wrong account or domain unreachable"]

    HOST --> CRED
    CRED --> LOGON
    LOGON --> RESOLVE
    RESOLVE -->|"account and DC are valid"| DC
    RESOLVE -->|"not valid"| FAIL
    DC -->|"all network access as the given account"| HOST
    HOST -->|"local files as the current user"| OUT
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
- The account needs read access to the GPOs and the domain, OUs and sites (Domain Admin or delegated "read GPO"); for
  `Compare-GroupPolicySettings` also local administrator rights on both servers (remote RSoP over WMI/DCOM).
- With a trust, Kerberos is used when the admin forest's KDC is reachable, otherwise NTLM.
- Windows only (RSAT). The module cannot authenticate as a different account for a *local* file path;
  use a share the current user can write to as `-OutputPath`.

## See also

- [Batch operation](batch.md): the same netonly mechanism for many domains and forests from one admin host
- [Input validation](console-and-validation.md): what `-Domain`, `-Server` and `-Credential` accept
- [Who changed a GPO?](change-origin.md): `-ResolveChangedBy` needs read access to the Security log of the DC
