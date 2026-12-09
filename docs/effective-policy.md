# Effective policy: which GPOs apply to a computer or user

English | [Deutsch](effective-policy.de.md)

[Documentation index](README.md) > Effective policy

`Get-GPOEffectivePolicy` answers "which GPOs apply to this computer or user, in which order, and why does a linked GPO
**not** apply?". It works from Active Directory alone: nothing is executed on the client.

## What is taken into account

| Factor | Handling |
| --- | --- |
| Links on the domain and OUs, Enforced, Block Inheritance, Link Order | Modeled like the effective order per OU in `index.html` |
| **Security filtering** | The computer or user needs **Apply group policy** on the GPO and must not be denied apply or read. The check uses the token groups of the object from AD (nested groups, primary group, Everyone, Authenticated Users). A GPO filtered to a group therefore applies only to members of that group; an **Edit** right alone does not make a GPO apply |
| Disabled computer or user configuration | The GPO does not apply to that scope |
| **WMI filter** | The WQL rules are read from AD. They are evaluated on the computer with `-EvaluateWmiFilter` (CIM, needs local administrator rights on the computer). Without it, or when the query fails, the GPO is **Conditional**: it counts as applied, the reason says so, and it is never silently dropped. A WMI filter on a user GPO is always Conditional |
| Site links, loopback processing | Not modeled |

The result is a model from AD, not a measurement. What a client really processed is shown by its own Resultant Set of
Policy (see [Comparing](compare.md), `Compare-GroupPolicySettings`).

## Examples

```powershell
# GPOs of a server with reason and state
Get-GPOEffectivePolicy -Computer SRV01 | Format-Table Precedence, GpoName, State, Reason -AutoSize

# Only what applies or may apply, WMI filters evaluated on the server
Get-GPOEffectivePolicy -Computer SRV01 -EvaluateWmiFilter -OnlyApplied

# User configuration of an account in another domain, with an admin forest account
Get-GPOEffectivePolicy -User jdoe -Domain customer.local -Credential (Get-Credential)
```

## Result

| Column | Meaning |
| --- | --- |
| `Principal`, `Scope` | Computer or user name; `Computer` evaluates the computer configuration, `User` the user configuration |
| `Precedence` | 1 wins; 0 for a GPO that does not apply |
| `GpoId`, `GpoName`, `LinkedAt`, `Enforced` | The GPO and where it is linked |
| `State` | `Applied`, `Conditional` (depends on a WMI filter or unknown security filtering) or `NotApplied` |
| `Reason` | Why: for example `Apply allowed for Server Group`, `The computer is not in the security filtering`, `WMI filter "x" does not match` |

A computer in a container such as `CN=Computers` (or a user in `CN=Users`) gets the GPOs of the closest domain or OU
above it.

## In the documentation run

`New-GPODocumentation` stores what is needed to repeat this offline: `Permissions.csv` (who may read, apply or edit
each GPO, including deny entries and SIDs), `WmiFilters.csv` (name, namespace and WQL query of every WMI filter) and
the `WmiFilterId` column in `Inventory.csv`. The effective order in `index.html` shows a **Filter** column: GPOs that
are filtered to groups are marked **gefiltert** with the groups, and a WMI filter is shown with its name. The order
itself does not include the filters; use `Get-GPOEffectivePolicy` for a concrete computer or user.
