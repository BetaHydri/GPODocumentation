# Security-Benchmark: Härtung von Domain Controllern und Member Servern bewerten

[English](benchmark.md) | Deutsch

[Dokumentationsindex](README.de.md) > Security-Benchmark

`Invoke-GPOSecurityBenchmark` (und `New-GPODocumentation -Benchmark`) bewertet, was die Gruppenrichtlinien, **die wirklich
wirken**, auf Domain Controllern und Member Servern konfigurieren, gegen Benchmark-Profile. Das Ergebnis ist ein Score mit Note je
System und Profil, ein eigener Bericht (`SecurityBenchmark.html`) und flache CSV-Dateien für Excel und Pivot-Tabellen.

> Der eingebaute Katalog ist ein **kuratierter Startersatz** mit eigenen Formulierungen. Er ist eine technische Vorprüfung und kein
> zertifiziertes Audit nach CIS, DISA STIG oder BSI. „Nicht konfiguriert“ heißt nur, dass keine GPO den Wert setzt; der
> Betriebssystem-Standard oder eine lokale Einstellung kann trotzdem sicher sein. Der tatsächliche Zustand eines Systems
> (Registry, `secedit`, `auditpol`) wird nur mit `-ReadSystemState` gelesen (siehe [Systemzustand lesen](#systemzustand-lesen));
> ohne diese Option ist das Ergebnis ein Modell aus dem Active Directory.

## Schnellstart

```powershell
# Offline: die Domain-Controller-OU eines vorhandenen Dokumentationslaufs bewerten
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -Profile MS-Baseline, CIS-L1

# Live: Computer einzeln bewerten (Sicherheitsfilterung jedes Computers wird berücksichtigt)
Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, CIS-L1, STIG

# Gegen die offizielle Microsoft-Baseline testen (GPO-Backups des Security Compliance Toolkit)
Invoke-GPOSecurityBenchmark -Computer DC01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022

# Zusätzlich lesen, was die Systeme wirklich haben (secedit, auditpol, Registry, Dienste); erhöhte Sitzung, lokaler Admin und WinRM auf jedem System
Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, STIG -ReadSystemState

# Dasselbe für einen Server einer anderen Domäne, mit einem Admin-Konto
Invoke-GPOSecurityBenchmark -Domain child.corp.local -Server dc1.child.corp.local -Computer SRV07 -ReadSystemState -Credential (Get-Credential)

# Als Teil jedes Dokumentationslaufs
New-GPODocumentation -OutputPath D:\Docs -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1 `
    -BenchmarkTargetOu 'OU=Domain Controllers,DC=corp,DC=local', 'OU=Server,DC=corp,DC=local'
```

Ohne `-Computer` und `-TargetOu` wird die Domain-Controller-OU bewertet. Schlägt der Benchmark in `New-GPODocumentation` fehl,
erscheint nur eine Warnung; die Dokumentation wird nie abgebrochen.

## Member Server: Beispiele

Es gibt drei Wege, die zu bewertenden Server anzugeben. Für den ersten brauchst du keine OU.

| Du gibst an | Das wird bewertet |
| --- | --- |
| `-Computer SRV01, SRV02` | Die genannten Server. Sie werden in der **ganzen Domäne** (alle OUs) nach Name oder DNS-Name gesucht. Die Sicherheitsfilterung jedes Servers zählt. |
| `-TargetOu 'OU=Server,...' -Recurse` | **Alle Windows-Server** in der OU **und in allen OUs darunter**, jeder Server einzeln (aus dem AD gelesen, Sicherheitsfilterung jedes Servers zählt). |
| `-TargetOu 'OU=Server,...'` | Die OU **als Ganzes** (die GPOs, die auf die OU wirken, ein Score für die OU). Es werden keine Server gelesen; GPOs mit Gruppen- oder WMI-Filter zählen als bedingt. |

Die Rolle wird automatisch erkannt: Ein Computer mit der Primärgruppe eines Domain Controllers gilt als `DomainController`, jeder andere Computer und
jede OU außer „Domain Controllers“ als `MemberServer`. `-Role MemberServer` erzwingt sie; zusammen mit `-Recurse` bleiben nur die Member Server übrig
(Domain Controller unterhalb der OU werden übersprungen). `-Recurse` bewertet keine Client-Computer, sondern nur Computer, deren Betriebssystem mit
„Windows Server“ beginnt. Prüfungen, die nur auf einem Domain Controller sinnvoll sind (zum Beispiel Kerberos-Richtlinie oder LDAP-Server-Signierung), werden für Member Server nicht ausgewertet.

```powershell
# Ein Member Server gegen alle Profile auf einmal (ein Score je Profil, ein Bericht)
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline, CIS-L1, CIS-L2, STIG, BSI

# Mehrere Member Server mit Namen, egal wo sie in der Domäne liegen
Invoke-GPOSecurityBenchmark -Computer SRV01, SRV02, SQL01 -Profile MS-Baseline, CIS-L1 -OutputPath D:\Reports\Server

# Jeder Windows-Server in der OU Server und in allen OUs darunter, jeder einzeln bewertet
Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Role MemberServer -Profile MS-Baseline, CIS-L1 -CustomerName 'Contoso'

# Mehrere OUs auf einmal, dazu einzelne Server mit Namen
Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local', 'OU=Datacenter,DC=corp,DC=local' -Recurse -Computer SRV-EXTRA01 -Profile MS-Baseline

# Ohne die Server anzufassen: die OU Server und jede OU darunter aus einem vorhandenen Dokumentationslauf bewerten (offline).
# Ein Lauf enthält keine Computer, deshalb ist jede OU ein eigenes Ziel.
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Profile MS-Baseline, CIS-L1, STIG

# Gegen die offizielle Microsoft-Baseline für Member Server; der GPO-Name „Member Server“ der Backups bestimmt die Rolle
Invoke-GPOSecurityBenchmark -Computer SRV01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022

# Mit den dokumentierten Abweichungen des Kunden (sie zählen als erfüllt und stehen mit Begründung im Bericht)
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile CIS-L1, CIS-L2 -DeviationFile .\Deviations.csv

# Ein Server in einer anderen Domäne oder einem anderen Forest, mit einem Admin-Konto
Invoke-GPOSecurityBenchmark -Domain child.corp.local -Credential (Get-Credential) -Computer SRV10 -Profile MS-Baseline

# Ergebnis in PowerShell lesen: Score und Note je Profil
$result = Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline, CIS-L1, CIS-L2, STIG -Quiet
$result.Score | Format-Table Target, Role, Profile, Score, ScoreConfigured, Grade, Pass, Fail, NotConfigured
$result.Result | Where-Object Status -eq 'Fail' | Format-Table Profile, RuleId, Title, Severity
```

Welches Profil für welche Frage:

| Frage | Profil |
| --- | --- |
| Was empfiehlt der Hersteller? Ausgangsbasis für die eigene Härtung | `MS-Baseline` |
| Praxisnahe zusätzliche Härtung, die selten etwas bricht | `CIS-L1` |
| Höhere Sicherheitsanforderungen; erst testen, es kann die Kompatibilität beeinflussen | `CIS-L2` (enthält `CIS-L1`) |
| Vergleich mit sehr strengen Anforderungen | `STIG` |
| Deutsche Anforderungen (SYS.1.2.3, APP.2.2) mit Anforderungssicht | `BSI` |

Ohne `-Profile` wird nur `MS-Baseline` bewertet. Der Score eines Profils ist nicht mit dem eines anderen Profils vergleichbar: Jedes Profil hat eigene
Prüfungen. Vergleiche die Profile eines Systems untereinander oder dasselbe Profil mehrerer Systeme (`BenchmarkScores.csv` ist für eine Pivot-Tabelle in
Excel gedacht: Zeilen = `Target`, Spalten = `Profile`, Werte = `Score`).

`-Recurse` liest jeden Server der OUs und löst dessen GPOs auf; in großen OUs dauert es deshalb länger, die GPO-Einstellungen selbst werden aber nur einmal je GPO gelesen.
In einem Dokumentationslauf geht dasselbe mit `-BenchmarkRecurse`, im Batch-Betrieb mit den Schlüsseln `benchmark`, `benchmarkProfile`, `benchmarkTargetOu` und
`benchmarkRecurse` (siehe [Batch-Betrieb](batch.de.md)):

```powershell
New-GPODocumentation -OutputPath D:\Docs -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1, BSI `
    -BenchmarkTargetOu 'OU=Server,DC=corp,DC=local' -BenchmarkRecurse
```

## Profile und Quellen

| Profil | Herkunft | Charakter |
| --- | --- | --- |
| `MS-Baseline` (Standard) | Microsoft Security Baselines (Security Compliance Toolkit); der eingebaute Katalog ist ein kuratierter Startersatz, die maßgeblichen Werte kommen mit `-BaselinePath` | Microsofts eigene Empfehlung je Windows-Server-Version |
| `CIS-L1` | CIS Benchmarks (Center for Internet Security), Level 1 | Basis-Härtung mit geringem Betriebsrisiko, für fast jedes System geeignet |
| `CIS-L2` | CIS Benchmarks, Level 2 (enthält Level 1) | Für hohen Schutzbedarf; strenger, kann Funktionen oder Kompatibilität einschränken |
| `STIG` | DISA STIG (US-Verteidigungsministerium), frei und öffentlich, Regeln mit Schweregrad CAT I bis III | Verbindlich für US-Behörden; teils strenger als CIS, zum Beispiel Sperre nach höchstens 3 Versuchen |
| `BSI` | BSI IT-Grundschutz-Kompendium: Bausteine SYS.1.2.3 Windows Server und APP.2.2 Active Directory Domain Services | Überwiegend Prozess- und Konzeptanforderungen; GPO-Prüfungen plus Anforderungssicht (siehe unten) |
| Name einer importierten Baseline | `-BaselinePath`: GPO-Backups einer Baseline | **Jede** Computereinstellung der Backups wird zu einer Prüfung, die genau den Wert der Baseline erwartet |

Der eingebaute Katalog ist eine eigene Formulierung des Moduls und keine Kopie von CIS oder STIG (keine Regel-IDs). Für verbindliche Nachweise dienen CIS-CAT oder die DISA-Werkzeuge.

`-Profile` (und `-BenchmarkProfile`) nehmen mehrere Profile, durch Kommas getrennt, zum Beispiel `-Profile MS-Baseline, CIS-L1, BSI`; jedes Profil bekommt einen eigenen Score. Die Shell
vervollständigt die Namen mit der Tab-Taste (auch nach einem Komma). Profile eigener Kataloge (`-CatalogPath`) und der Name einer importierten Baseline können ebenfalls eingegeben werden.

Als Referenz empfiehlt sich die Microsoft-Baseline, weil sie maßgeblich und je Betriebssystem verfügbar ist: Baseline der eigenen
Windows-Server-Version aus dem Microsoft Security Compliance Toolkit laden, entpacken und `-BaselinePath` auf den Ordner mit den
GPO-Backups zeigen lassen. Der GPO-Name bestimmt die Rolle: „Domain Controller“ gilt für Domain Controller, „Member Server“ für Member
Server, „Domain Security“ (Kontorichtlinien) und alle übrigen Baseline-GPOs für beide. Eine importierte Baseline erwartet den exakten
Wert und ist damit strenger als eine CIS-Regel wie „mindestens 14“. Die Baselines liefert das Modul nicht mit.

## Wie ein System bewertet wird

1. **Wirksame Richtlinie:** Die GPOs, die auf das System wirken, werden wie in [Wirksame Richtlinie](effective-policy.de.md) ermittelt:
   Verknüpfungen, Enforced, Block Inheritance, **Sicherheitsfilterung des Computers** (mit verschachtelten Gruppen), deaktivierte
   Computerkonfiguration und mit `-EvaluateWmiFilter` WMI-Filter. Bei einem OU-Ziel (`-TargetOu` oder `-RunPath`) sind die Computer nicht
   bekannt, deshalb gilt eine auf Gruppen gefilterte GPO oder eine GPO mit WMI-Filter als *bedingt* und ist im Bericht markiert.
2. **Rangfolge:** Die erste GPO in der Rangfolge, die eine Einstellung setzt, gewinnt; überstimmte GPOs stehen im Bericht.
3. **Domain Controller:** Kontorichtlinien (Kennwort- und Sperrrichtlinie, Kerberos) zählen nur, wenn sie in einer GPO stehen, die an der
   **Domäne** verknüpft ist. Steht der Wert nur in einer GPO der Domain-Controller-OU, ist die Prüfung „nicht konfiguriert“ und sagt warum.
4. **Rolle:** Jede Prüfung gilt für Domain Controller, Member Server oder beide. Eine Prüfung der anderen Rolle wird nicht bewertet.

Geprüft werden Registry-Werte (registry.pol und Sicherheitsoptionen), Konto- und Kerberos-Richtlinie, Benutzerrechte (mit den
Mitglieds-SIDs), erweiterte Überwachungsrichtlinie (über die GUID der Unterkategorie, unabhängig von der GPMC-Sprache) und der Starttyp
von Systemdiensten. Administrative Vorlagen werden über ihren Registry-Wert zugeordnet, die Anzeigesprache spielt also auch dort keine Rolle.

## Status und Score

| Status | Bedeutung |
| --- | --- |
| `Pass` | Eine GPO setzt den Wert wie erwartet |
| `Fail` | Eine GPO setzt den Wert, aber nicht wie erwartet |
| `NotConfigured` | Keine wirksame GPO setzt den Wert |
| `Accepted` | „Begründete Abweichung“: die Prüfung wäre `Fail` oder `NotConfigured`, aber der Kunde hat sich bewusst so entschieden und das im Abweichungsregister dokumentiert (`-DeviationFile`, siehe unten), zum Beispiel weil eine Anwendung den Sollwert nicht verkraftet. Zählt als erfüllt; Begründung und Freigabe stehen im Bericht. Ein abgelaufener Eintrag zählt nicht mehr |

Der Bericht erklärt jeden Status im Abschnitt „So lesen Sie diesen Bericht“ und in Tooltips an den Status-Kennzeichen und Filterschaltern.

Jede Prüfung hat eine Kritikalität (Hoch 3, Mittel 2, Niedrig 1). **Score** ist der gewichtete Anteil von `Pass` und `Accepted` an
allen Prüfungen (`NotConfigured` zählt dagegen). **ScoreConfigured** lässt die `NotConfigured`-Prüfungen weg und misst nur, was die
GPOs konfigurieren. Note: A ab 90, B ab 75, C ab 60, D ab 40, sonst E.

## Abweichungsregister

Kunden bauen ihre Härtung auf einer Baseline auf und weichen bewusst ab. Das wird in einer CSV dokumentiert (siehe
[Examples/benchmark-deviations.sample.csv](../Examples/benchmark-deviations.sample.csv)) und mit `-DeviationFile` übergeben:

| Spalte | Bedeutung |
| --- | --- |
| `RuleId` | Id der Prüfung (Spalte `RuleId` in `BenchmarkResults.csv`) |
| `Reason` | Begründung (Pflicht) |
| `Target` | Computer- oder OU-Name; `*` oder leer = alle |
| `Profile` | Profil; `*` oder leer = alle |
| `ApprovedBy` | Optional: wer es freigegeben hat |
| `ExpiresOn` | Optional: Datum; eine abgelaufene Abweichung zählt nicht mehr und der Bericht sagt das |

## Ausgabe

![Security-Benchmark-Bericht mit angehefteter Filterleiste, Ergebnismatrix, Scorecards und Details](images/benchmark-report.png)

| Datei | Inhalt |
| --- | --- |
| `SecurityBenchmark.html` | Eigenes Layout mit Suchfeld und Filtern nach Status und Kritikalität: Übersichtsmatrix, Scorecards, Kategorien, Abweichungen mit Soll und Ist, wirksamer GPO und Empfehlung, Methodik |
| `BenchmarkResults.csv` | Eine Zeile je System, Profil und Prüfung |
| `BenchmarkScores.csv` | Eine Zeile je System, Profil und Kategorie (und `(All)`) |
| `BenchmarkRules.csv` | Die bewerteten Prüfungen (Id, Profil, Operator, Sollwert, Einstellung) |
| `BenchmarkBsi.csv` | Nur mit Profil `BSI`: eine Zeile je System und BSI-Anforderung mit Status (siehe unten) |

Die CSV-Dateien verwenden Semikolon und UTF-8 mit BOM, Excel öffnet sie direkt. `BenchmarkResults.csv` ist für Pivot-Tabellen gebaut:
`Domain`, `Generated`, `Target`, `TargetType`, `Role`, `Profile`, `RuleId`, `Category`, `Title`, `Severity`, `Weight` (Zahl), `Status`,
`Compliant` (1 = `Pass` oder `Accepted`, sonst 0), `Expected`, `Actual`, `SourceGpo`, `OverriddenGpo`, `Conditional`, `Reference`,
`DeviationReason`, `Note`, `Setting`, `Remediation`, `Origin`. Beispiele: Zeilen = `Category`, Spalten = `Status`, Werte = Anzahl von
`RuleId`; oder Zeilen = `Target`, Spalten = `Profile`, Werte = Mittelwert von `Compliant`. Die Score-Spalten in `BenchmarkScores.csv` verwenden
das Dezimaltrennzeichen des Rechners, der die Datei geschrieben hat.

In einem Dokumentationslauf landen die Dateien im Lauf-Ordner, `index.html` verlinkt den Bericht und `Summary.json` hat einen Abschnitt `Benchmark`.

Suchfeld und Knöpfe für Status und Kritikalität des Berichts sitzen in einer Leiste am Seitenanfang, die beim Scrollen angeheftet bleibt; die Tabellenköpfe haften direkt darunter. Bei mehreren Profilen oder Systemen enthält die Leiste zusätzlich Knöpfe für „Profil“ und „System“; die Status-Zahlen zählen dann nur das gewählte Profil beziehungsweise System (ohne Auswahl summieren sie alle Profile und Systeme, dieselbe Prüfung wird also je Profil einmal gezählt). Beispiel: `Abweichung` anklicken und `smb` eintippen, um nur die fehlgeschlagenen SMB-Prüfungen zu sehen; die Balken der Kategorien folgen dem Filter.

## BSI-IT-Grundschutz-Sicht

`-Profile BSI` (allein oder zusammen mit anderen Profilen) ergänzt eine Anforderungssicht. Die Bausteine **SYS.1.2.3 Windows Server** und
**APP.2.2 Active Directory Domain Services** bestehen überwiegend aus Prozess- und Konzeptanforderungen (MUSS, SOLLTE) ohne Einstellungswerte.
Das Modul „prüft“ deshalb nicht den IT-Grundschutz: Es listet jede Anforderung der beiden Bausteine (ID und Stufe B Basis, S Standard, H erhöht, aus dem
IT-Grundschutz-Kompendium) und bewertet den Teil, den eine Gruppenrichtlinie zeigen kann. Der Bericht erklärt die Kennungen: **SYS** und **APP** sind die Schichten
(IT-Systeme, Anwendungen), die Zahlen benennen den Baustein, **A3** ist dessen Anforderung 3 (SYS.1.2.3.A3). Eine Legende listet beide Bausteine mit Schicht und Gegenstand,
die Anforderungen sind je Baustein gruppiert.

| Status | Bedeutung |
| --- | --- |
| `Met` | Anforderung mit vollständig prüfbarem Inhalt (zum Beispiel Telemetrie-Level 0): alle Prüfungen erfüllt |
| `TechnicallyMet` | Alle GPO-Prüfungen der Anforderung sind erfüllt, der Rest (Konzept, Prozess, AD-Daten) ist anderweitig nachzuweisen |
| `Deviation` | Eine Prüfung ist fehlgeschlagen (begründete Abweichungen zählen als erfüllt) |
| `NotConfigured` | Eine geprüfte Einstellung wird von keiner GPO konfiguriert |
| `Manual` | Aus GPOs nicht bewertbar (zum Beispiel Server-Core-Installation, Vertrauensstellungen, Protected Users, Datensicherung, Schichtenmodell); das ist **keine** Abweichung |

Beispiele für geprüfte Inhalte: Telemetrie-Level 0 und Blockieren von Microsoft-Konten (SYS.1.2.3.A3, A1), Remote Desktop mit NLA, Verschlüsselung, Schutz der
Anmeldeinformationen, Berechtigte und Umleitungen (A6), PowerShell-Protokollierung und Ausführungsrichtlinie (A7), der sichere Kanal (APP.2.2.A8), LM/NTLMv1,
SMB-Signierung, SMBv1, anonyme Zugriffe, LDAP-Signierung und Channel Binding und Kerberos-AES (A9), Gast-Konto (A16), Anmelderestriktionen für Domain-, Enterprise-
und Schema-Admins auf Mitgliedsservern (A17) und das Recht, Computer hinzuzufügen (A18). Der Bericht zeigt die Tabelle je System; `BenchmarkBsi.csv` hat eine Zeile je
System und Anforderung (`Requirement`, `Block`, `Level`, `Mode`, `Status`, `Checks`, `Pass`, `Fail`, `NotConfigured`, `Hint`). Die Anforderungsliste ist
`Benchmarks\BSI.requirements.json`, die Prüfungen sind `Benchmarks\BSI.catalog.json` (die `Reference` einer Prüfung ist ihre Anforderungs-ID).

## Systemzustand lesen

Die GPO-Sicht ist ein Modell. `-ReadSystemState` fragt zusätzlich jeden Computer, was er tatsächlich hat, aus Sicht des Systems selbst:

```powershell
# In einer erhöhten Sitzung; der Computer muss per PowerShell-Remoting erreichbar sein
Invoke-GPOSecurityBenchmark -Computer SRV01, DC01 -ReadSystemState

# Mit einem Admin-Konto für die entfernten Systeme
Invoke-GPOSecurityBenchmark -Computer SRV01 -ReadSystemState -Credential (Get-Credential)
```

Je Computer führt das Modul ein rein lesendes Skript aus (`Invoke-Command`; auf dem lokalen Computer direkt), das liest:

- `secedit /export` (Bereiche `SECURITYPOLICY` und `USER_RIGHTS`): Kennwort- und Sperrrichtlinie, Sicherheitsoptionen, Zuweisung von Benutzerrechten und auf Domain Controllern die Kerberos-Richtlinie;
- `auditpol /backup`: die erweiterte Überwachungsrichtlinie. Das Modul nutzt die GUID der Unterkategorie und den Zahlenwert, deshalb funktioniert es auf englischen, deutschen und allen anderen Windows-Sprachen gleich;
- die Registry-Werte und Dienste, die die bewerteten Prüfungen brauchen.

Die Dateien liegen kurz in einem temporären Ordner des Systems und werden danach gelöscht. Am System wird nichts geändert.

**Rechte.** `secedit` und `auditpol` brauchen beide **lokale Administratorrechte auf jedem gelesenen System** (ohne Erhöhung endet `secedit` mit 740, `auditpol` mit 1314).
Das Konto muss dort also lokaler Administrator sein (auf Domain Controllern: Domänen-Admin oder ein delegiertes Konto mit diesem Recht), und WinRM (TCP 5985/5986) muss erreichbar sein.
Ein System, das sich nicht lesen lässt, bekommt `SystemStatus` = `NotRead` mit dem Grund in `SystemActual`; die anderen Systeme werden trotzdem bewertet und eine Warnung nennt das fehlgeschlagene.

Jede Prüfung wird ein zweites Mal gegen den Wert des Systems bewertet. Die Spalte `Consistency` vergleicht beide Sichten:

| `Consistency` | GPO-Sicht | System-Sicht | Bedeutung |
| --- | --- | --- | --- |
| `Confirmed` | erfüllt | erfüllt | Die GPO greift |
| `Drift` | erfüllt | nicht erfüllt | Die GPO sagt ja, das System nicht: die GPO greift nicht (noch nicht angewendet, lokal überschrieben, Replikation, falscher Geltungsbereich) |
| `SystemBetter` | nicht erfüllt | erfüllt | Keine GPO setzt es, aber Standard oder lokale Einstellung sind in Ordnung |
| `Gap` | nicht erfüllt | nicht erfüllt | Echte Lücke |

Neue Spalten: `BenchmarkResults.csv` bekommt `SystemStatus`, `SystemActual` und `Consistency`; `BenchmarkScores.csv` bekommt `SystemScore`, `SystemGrade` und `Drift` (Anzahl der `Drift`-Prüfungen).
Der Bericht ergänzt die Spalte „Am System“, eine Legendenzeile und eine zweite Score-Zeile; die Konsolenübersicht zeigt `System-Ist` (System-Score) und `Drift`.
Dokumentierte Abweichungen machen eine fehlgeschlagene System-Prüfung ebenfalls zu `Accepted`.

Grenzen: Der Wert ist eine Momentaufnahme des Systems zum Zeitpunkt des Laufs. Ein Member Server hat in `secedit` nur seine lokale Kontorichtlinie; die Domänen-Kontorichtlinie kommt vom Domain Controller.
`-ReadSystemState` funktioniert nur mit Computern (`-Computer` oder `-Recurse`), nicht mit `-RunPath` (ein vorhandener Lauf enthält keine Systemdaten) und ist noch nicht Teil von `New-GPODocumentation -Benchmark` oder des Batch-Betriebs.
Es ist eine technische Vorprüfung und kein zertifiziertes Audit.

## Mehrere Domänen und Batch-Betrieb

`New-GPODocumentation -Forest -Benchmark` bewertet jede Domäne des Forests (die Domain-Controller-OU jeder Domäne, solange keine Ziele benannt sind).
`Invoke-GPODocumentationBatch` reicht die Benchmark-Einstellungen aus der JSON-Datei durch (`benchmark`, `benchmarkProfile`, `benchmarkComputer`, `benchmarkTargetOu`,
`baselinePath`, `baselineName`, `deviationFile`, `evaluateWmiFilter`, `benchmarkLanguage`), siehe [Batch-Betrieb](batch.de.md).

## Sprache des Berichts

Der Benchmark-Bericht `SecurityBenchmark.html` ist standardmäßig deutsch. Mit `-Language en` entsteht er komplett auf Englisch: Oberfläche, Legende, Statusnamen, Methodik und die BSI-Anforderungen (Titel, Hinweise, Bausteine). Die Prüfungstitel der Kataloge sind ohnehin englisch. Die CSV-Dateien behalten Spaltennamen und Werte; nur `Title` und `Hint` in `BenchmarkBsi.csv` folgen der Sprache.

- `Invoke-GPOSecurityBenchmark -Language en`
- `New-GPODocumentation -Benchmark -Language en`: ein Parameter für alles, der Benchmark-Bericht folgt ihm. `-BenchmarkLanguage` ändert nur den Bericht, wenn er abweichen soll.
- Batch-Betrieb: `"language": "en"` (und optional `"benchmarkLanguage"`)

```powershell
Invoke-GPOSecurityBenchmark -RunPath .\GPODocumentation\corp.local\20261209-080000 -Profile MS-Baseline, BSI -Language en
```

## Offline-Lauf oder Live-Abfrage

`Invoke-GPOSecurityBenchmark` hat zwei Parametersätze, `Get-Help Invoke-GPOSecurityBenchmark` zeigt daher beide Syntaxformen:

| Satz | Parameter nur in diesem Satz | Verwendung |
| --- | --- | --- |
| `Run` | `-RunPath` | Einen vorhandenen Dokumentationslauf offline bewerten (nur OUs) |
| `Live` (Standard) | `-Computer`, `-Domain`, `-Server`, `-Credential`, `-EvaluateWmiFilter`, `-ReadSystemState` | Die Domäne abfragen und Computer einzeln bewerten |

Der Rest (`-TargetOu`, `-Recurse`, `-Role`, `-Profile`, `-BaselinePath`, `-BaselineName`, `-CatalogPath`, `-DeviationFile`, `-OutputPath`, `-CustomerName`, `-Language`,
`-Quiet`) gilt in beiden. Wer die Sätze mischt, zum Beispiel `-RunPath` mit `-Computer`, bekommt „Parameter set cannot be resolved“.

## Eigene Kataloge

`-CatalogPath` lädt eigene JSON-Dateien statt des eingebauten Katalogs. Das Format entspricht
[Benchmarks/WindowsServer.catalog.json](../Benchmarks/WindowsServer.catalog.json):

```json
{
    "Name": "Meine Härtung",
    "Rules": [
        {
            "Id": "MY-001", "Title": "SMB-Signierung erforderlich", "Category": "SMB", "Severity": "High",
            "Roles": ["DomainController", "MemberServer"],
            "Match": { "Type": "Registry", "Key": "System\\CurrentControlSet\\Services\\LanmanServer\\Parameters", "ValueName": "RequireSecuritySignature" },
            "Expect": [ { "Profiles": ["Corp"], "Operator": "Equals", "Value": 1 } ]
        }
    ]
}
```

`Match.Type`: `Registry` (`Key`, `ValueName`, optional `Hive`), `Account` (`Name`, zum Beispiel `MinimumPasswordLength`), `SysAccess`
(`Name`), `Right` (`Name`, zum Beispiel `SeDebugPrivilege`), `Audit` (`Guid` der Unterkategorie) oder `Service` (`Name`).
`Operator`: `Equals`, `NotEquals`, `AtLeast` (`AllowZero`), `AtMost` (`NotZero`), `Between` (`Min`, `Max`), `OneOf` (`Values`), `NotEmpty`,
`Empty`, `Contains` (`Values`), `MembersEmpty`, `MembersOnly` (`Allowed`), `MembersInclude` (`Required`), `MembersExclude` (`Forbidden`), `MembersExact` (`Allowed`) und
`AuditFlags` (`Success`, `Failure` oder `SuccessAndFailure`). SID-Einträge dürfen mit `*` beginnen (`*-512` = Domain Admins jeder Domäne).
Ein Fehler in einem Katalog nennt die Regel.

## Grenzen

- Der kuratierte Katalog ist ein Startersatz; die Werte folgen den öffentlichen Empfehlungen, sind aber keine Kopie eines Benchmarks. Die Tags
  `CIS-L1` und `STIG` wurden mit der öffentlichen CIS-Windows-Server-2022-v5.1.1-L1-DC-Audit-Liste und der DISA Windows Server 2022 STIG V2R11
  abgeglichen; die `MS-Baseline`-Tags ließen sich aus öffentlichen Quellen nicht prüfen, für einen maßgeblichen Microsoft-Vergleich also
  `-BaselinePath` verwenden. Den Katalog bitte gegen die Version des Benchmarks prüfen, gegenüber der Sie nachweisen müssen. IDs von CIS- oder
  STIG-Regeln sind bewusst nicht enthalten.
- Die BSI-Prüfungen sind die eigene Lesart des Moduls, was eine Anforderung als Gruppenrichtlinien-Einstellung bedeutet (Anforderungs-IDs und Stufen wurden
  am IT-Grundschutz-Kompendium geprüft). Die meisten BSI-Anforderungen sind Prozess- und Konzeptanforderungen und bleiben manuell (siehe unten); die BSI-Sicht ist
  eine Nachweisliste, keine IT-Grundschutz-Prüfung und keine Zertifizierung.
- Site-Links werden nicht modelliert. Ohne `-ReadSystemState` ist das Ergebnis ein Modell aus dem Active Directory und keine Messung des Clients (siehe
  [Wirksame Richtlinie](effective-policy.de.md)).
