# Wirksame Richtlinie: welche GPOs auf einen Computer oder Benutzer wirken

[English](effective-policy.md) | Deutsch

[Dokumentationsindex](README.de.md) > Wirksame Richtlinie

`Get-GPOEffectivePolicy` beantwortet: „Welche GPOs wirken auf diesen Computer oder Benutzer, in welcher Reihenfolge,
und warum wirkt eine verknüpfte GPO **nicht**?“ Die Auswertung kommt allein aus dem Active Directory, auf dem Client
wird nichts ausgeführt.

## Was berücksichtigt wird

| Faktor | Behandlung |
| --- | --- |
| Verknüpfungen auf Domäne und OUs, Enforced, Block Inheritance, Link Order | Modelliert wie die effektive Reihenfolge je OU in `index.html` |
| **Sicherheitsfilterung** | Der Computer oder Benutzer braucht **Gruppenrichtlinie anwenden** auf der GPO und darf weder Anwenden noch Lesen verweigert bekommen. Geprüft wird mit den Token-Gruppen des Objekts aus dem AD (verschachtelte Gruppen, primäre Gruppe, Jeder, Authentifizierte Benutzer). Eine auf eine Gruppe gefilterte GPO wirkt also nur auf Mitglieder dieser Gruppe; das Recht **Bearbeiten** allein lässt eine GPO nicht wirken |
| Deaktivierte Computer- oder Benutzerkonfiguration | Die GPO wirkt für diesen Bereich nicht |
| **WMI-Filter** | Die WQL-Regeln werden aus dem AD gelesen. Mit `-EvaluateWmiFilter` werden sie auf dem Computer ausgewertet (CIM, braucht lokale Administratorrechte auf dem Computer). Ohne den Schalter oder bei einem Fehler ist die GPO **Conditional**: sie zählt als angewendet, der Grund nennt das, und sie wird nie stillschweigend weggelassen. Ein WMI-Filter an einer Benutzer-GPO ist immer Conditional |
| Site-Links, Loopback-Verarbeitung | Nicht modelliert |

Das Ergebnis ist ein Modell aus dem AD, keine Messung. Was ein Client wirklich verarbeitet hat, zeigt sein eigener
Resultant Set of Policy (siehe [Vergleichen](compare.de.md), `Compare-GroupPolicySettings`).

## Beispiele

```powershell
# GPOs eines Servers mit Grund und Zustand
Get-GPOEffectivePolicy -Computer SRV01 | Format-Table Precedence, GpoName, State, Reason -AutoSize

# Nur was wirkt oder wirken kann, WMI-Filter auf dem Server ausgewertet
Get-GPOEffectivePolicy -Computer SRV01 -EvaluateWmiFilter -OnlyApplied

# Benutzerkonfiguration eines Kontos in einer anderen Domäne, mit einem Konto aus dem Admin-Forest
Get-GPOEffectivePolicy -User jdoe -Domain customer.local -Credential (Get-Credential)
```

## Ergebnis

| Spalte | Bedeutung |
| --- | --- |
| `Principal`, `Scope` | Computer- oder Benutzername; `Computer` wertet die Computerkonfiguration aus, `User` die Benutzerkonfiguration |
| `Precedence` | 1 gewinnt; 0 bei einer GPO, die nicht wirkt |
| `GpoId`, `GpoName`, `LinkedAt`, `Enforced` | Die GPO und wo sie verknüpft ist |
| `State` | `Applied`, `Conditional` (hängt von einem WMI-Filter ab oder Sicherheitsfilterung unbekannt) oder `NotApplied` |
| `Reason` | Warum: zum Beispiel `Apply allowed for Server Group`, `The computer is not in the security filtering`, `WMI filter "x" does not match` |

Ein Computer in einem Container wie `CN=Computers` (oder ein Benutzer in `CN=Users`) bekommt die GPOs der nächsten
darüber liegenden Domäne oder OU.

## Im Dokumentationslauf

`New-GPODocumentation` speichert, was nötig ist, um das offline zu wiederholen: `Permissions.csv` (wer jede GPO lesen,
anwenden oder bearbeiten darf, mit Deny-Einträgen und SIDs), `WmiFilters.csv` (Name, Namespace und WQL-Abfrage jedes
WMI-Filters) und die Spalte `WmiFilterId` in `Inventory.csv`. Die effektive Reihenfolge in `index.html` hat eine Spalte
**Filter**: auf Gruppen gefilterte GPOs sind mit den Gruppen als **gefiltert** markiert, ein WMI-Filter steht mit seinem
Namen da. Die Reihenfolge selbst rechnet die Filter nicht ein; für einen konkreten Computer oder Benutzer dient
`Get-GPOEffectivePolicy`.
