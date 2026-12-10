# Admin-Forest / andere Domäne (Cross-Forest)

[English](cross-forest.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Cross-Forest

Wie man mit dem Konto eines Admin-Forests eine fremde Domäne oder einen fremden Forest dokumentiert. Für viele Ziele
von einem Host aus siehe [Batch-Betrieb](batch.de.md).

## Admin-Forest / andere Domäne (Cross-Forest)

Typisches Szenario: Der Kunde hat einen separaten **Admin-Forest**. Du meldest dich auf einem Member Server der
Kundendomäne mit einem privilegierten Admin-Forest-Konto an, das Rechte im Kunden-Forest hat.

**Welche Domäne wird dokumentiert?**

| Aufruf | Dokumentierte Domäne |
| --- | --- |
| kein `-Domain`, kein `-Server` | die Domäne **dieses Computers** (des Member Servers), nie die Domäne des angemeldeten Kontos |
| `-Domain customer.local` | diese Domäne |
| nur `-Server dc01.customer.local` | die Domäne dieses Domain Controllers |
| `-Forest` (mit einem der obigen Aufrufe für die Startdomäne) | **jede Domäne des Forests** dieser Domäne: Root-, Child- und Tree-Domänen |

**Ganzer Forest (`-Forest`).** `New-GPODocumentation -Forest` liest die Liste der Domänen des Forests und dokumentiert sie nacheinander mit denselben
Parametern (`-Benchmark`, `-KeepRuns`, ...). Jede Domäne bekommt ihren eigenen Ordner `<OutputPath>\<Domäne>\<Lauf>` mit eigenem Änderungsprotokoll
und eigenen Metadaten. Ohne `-Forest` bleibt das Verhalten unverändert: nur die Domäne des Computers (oder `-Domain`) wird dokumentiert. Das Konto braucht Leserechte
auf die GPOs jeder Domäne (ein Admin-Forest-Konto mit Rechten im ganzen Forest, oder Enterprise Admins / eine forestweite Delegation); `-Server` gilt nur für
die Startdomäne, für jede weitere Domäne wird ein Domain Controller gesucht. Eine Domäne, die fehlschlägt, stoppt die anderen nicht: nach allen Domänen
bricht der Befehl mit einem Fehler ab, der die fehlgeschlagenen Domänen nennt, die Ergebnisse der erfolgreichen Domänen werden zurückgegeben. Die Konsole
endet mit einer Tabelle je Domäne. Vertrauensstellungen zu anderen Forests werden nicht verfolgt; einen anderen Forest dokumentierst du mit einem eigenen Aufruf oder
Batch-Ziel.

```powershell
New-GPODocumentation -Forest -OutputPath D:\Docs -Credential (Get-Credential 'adm-jt@adminforest.local')

# Eine Domäne überspringen, von der bekannt ist, dass sie nicht erreichbar ist
New-GPODocumentation -Forest -ExcludeDomain 'old-branch.corp.local' -OutputPath D:\Docs
```

**Ein nicht erreichbarer Domain Controller.** Für jede Domäne wird ein Domain Controller mit Active Directory Web Services (TCP 9389) gesucht. Antwortet er nicht, fragt das
Modul den Locator noch einmal, liest die DNS-SRV-Einträge der Domäne, überspringt Hosts ohne Antwort auf TCP 9389 und nimmt den ersten Domain Controller, der
funktioniert (eine Warnung nennt ihn). Funktioniert keiner, listet der Fehler jeden versuchten Host mit seinem Grund und die üblichen Ursachen auf (DNS, Firewall für
TCP 9389, der Dienst „Active Directory Web Services“ auf den Domain Controllern); dann kannst du mit `-Server` einen erreichbaren nennen. Falsche Anmeldedaten werden
als solche gemeldet und starten keine Suche. Mit `-Server` wird kein anderer Domain Controller versucht.

**Welches Konto wird verwendet?**

| Aufruf | Konto für alle Zugriffe auf die Zieldomäne |
| --- | --- |
| kein `-Credential` | das aktuelle Konto |
| `-Credential (Get-Credential)` | das angegebene Konto (UPN `adm@adminforest.local` oder `ADMINFOREST\adm`) |

```powershell
# Auf einem Member Server von customer.local, angemeldet mit dem Admin-Forest-Konto
Import-Module .\GPODocumentation.psd1
$cred = Get-Credential 'adm-jt@adminforest.local'

# Dokumentiert customer.local (Domäne des Member Servers) mit dem dedizierten Admin-Konto
New-GPODocumentation -OutputPath D:\Docs -Credential $cred -Verbose

# Explizit eine andere Domäne/einen anderen Forest dokumentieren
New-GPODocumentation -Domain other.customer.com -Credential $cred -OutputPath D:\Docs

# Vergleich / Server-Vergleich mit denselben Optionen
Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -Credential $cred
Compare-GroupPolicySettings -ServerName1 SRV01 -ServerName2 SRV02 -Credential $cred
```

## Wie die netonly-Anmeldung funktioniert

```mermaid
flowchart LR
    HOST["Zentraler Host oder Member Server<br/>läuft als aktueller Benutzer"]
    CRED["-Credential<br/>Admin-Forest-Konto"]
    LOGON["Netonly-Anmeldung<br/>LogonUser mit LOGON32_LOGON_NEW_CREDENTIALS<br/>im aktuellen Thread impersoniert"]
    RESOLVE["Resolve-GPOTarget<br/>einen DC suchen, Konto testen"]
    DC["Domain Controller der Zieldomäne<br/>LDAP, ADWS, RPC, SMB auf SYSVOL"]
    OUT["Ausgabeordner<br/>lokaler Dateizugriff als aktueller Benutzer"]
    FAIL["Klare Fehlermeldung<br/>Konto falsch oder Domäne nicht erreichbar"]

    HOST --> CRED
    CRED --> LOGON
    LOGON --> RESOLVE
    RESOLVE -->|"Konto und DC sind gültig"| DC
    RESOLVE -->|"nicht gültig"| FAIL
    DC -->|"jeder Netzwerkzugriff als das angegebene Konto"| HOST
    HOST -->|"lokale Dateien als aktueller Benutzer"| OUT
```

So funktioniert es:

- Die `GroupPolicy`-Cmdlets haben kein `-Credential`. Das Modul meldet sich deshalb mit
  `LOGON32_LOGON_NEW_CREDENTIALS` an und impersoniert diese Anmeldung im aktuellen Thread, derselbe Mechanismus wie
  bei `runas /netonly`. Lokale Dateizugriffe (Ausgabeordner) laufen weiter als aktueller Benutzer, jeder
  Netzwerkzugriff auf die Zieldomäne (LDAP, ADWS, RPC, SYSVOL) als das angegebene Konto. `Invoke-AsCredential` ist
  exportiert und kann für eigene GroupPolicy-Aufrufe genutzt werden.
- Bevor etwas gelesen wird, sucht `Resolve-GPOTarget` einen Domain Controller, fragt die Domäne mit dem Credential ab
  und bricht mit klarer Meldung ab, wenn das Konto falsch oder die Domäne nicht erreichbar ist (die netonly-Anmeldung
  selbst prüft das Passwort nie).
- Für den ganzen Lauf wird ein Domain Controller verwendet, damit Inventar, Links und Reports konsistent sind.
- Die Ausgabe landet in `<OutputPath>\<Domäne>\...`. Change Log, Metadaten und Snapshots gibt es je Domäne, mehrere
  Kunden können sich also ein Ausgabeverzeichnis teilen, ohne sich zu vermischen.
- Die Index-Seite nennt Forest, Domäne, Domain Controller, ausführendes Konto und Computer, und der Change Log
  hält das ausführende Konto fest (`RecordedBy`).

Voraussetzungen:

- Namensauflösung (DNS) für die Zieldomäne und Netzwerkzugriff auf einen Domain Controller (ADWS 9389, LDAP, RPC,
  SMB auf SYSVOL).
- Das Konto braucht Leserechte auf GPOs sowie auf Domäne, OUs und Sites (Domänen-Admin oder delegiertes „GPO lesen“); für
  `Compare-GroupPolicySettings` zusätzlich lokale Administratorrechte auf beiden Servern (Remote-RSoP über WMI/DCOM).
- Bei einer Vertrauensstellung wird Kerberos verwendet, wenn der KDC des Admin-Forests erreichbar ist, sonst NTLM.
- Nur Windows (RSAT). Für einen *lokalen* Dateipfad kann sich das Modul nicht als anderes Konto anmelden; als
  `-OutputPath` eine Freigabe verwenden, auf die der aktuelle Benutzer schreiben darf.

## Siehe auch

- [Batch-Betrieb](batch.de.md): derselbe netonly-Mechanismus für viele Domänen und Forests von einem Admin-Host
- [Eingabeprüfung](console-and-validation.de.md): was `-Domain`, `-Server` und `-Credential` akzeptieren
- [Wer hat eine GPO geändert?](change-origin.de.md): `-ResolveChangedBy` braucht Leserechte auf das Security-Log des DCs
