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

# Gegen die offizielle Microsoft-Baseline der Betriebssystemversion testen (Security Compliance Toolkit), hier Windows Server 2025
Invoke-GPOSecurityBenchmark -Computer DC01 -BaselinePath D:\Baselines\WS2025 -BaselineName MS-WS2025

# Baseline oder DISA-STIG einmal in eine Katalogdatei umwandeln, die Sie behalten und wiederverwenden (siehe "Benchmarks aktuell halten")
New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs
Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath D:\Catalogs\STIG-WS2025.catalog.json -Profile STIG-WS2025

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

## `-RunPath` oder live: was wann?

`-RunPath` bewertet einen vorhandenen Dokumentationslauf (seine CSV-Dateien) und braucht daher keinen Domänenzugriff. Ohne `-RunPath` wird die Domäne live abgefragt.

| | `-RunPath` (offline) | Live (Standard) |
| --- | --- | --- |
| Braucht | Nur den Lauf-Ordner. Kein RSAT, kein AD-Zugriff, keine Rechte auf den Servern | Leserechte auf AD und die GPOs (RSAT); für `-ReadSystemState` zusätzlich lokaler Admin und WinRM |
| Daten | Der Stand des Laufs, ein fester Zeitpunkt | Der Stand jetzt |
| Genauigkeit | Nur OUs: ein Lauf listet keine Computer, daher zählt eine GPO mit Gruppen- oder WMI-Filter als *bedingt* | Jeder Computer einzeln mit seiner Sicherheitsfilterung (`-Computer`, `-Recurse`); WMI-Filter mit `-EvaluateWmiFilter` |
| Echter Zustand des Systems | Nein | Mit `-ReadSystemState` |
| Andere Domäne | Der Lauf dieser Domäne | `-Domain`, `-Server`, `-Credential` |

`-RunPath` verwenden, wenn:

- Sie keinen Zugriff auf die Domäne des Kunden haben, nur die gelieferte Dokumentation (archivierte Läufe funktionieren ebenfalls),
- Sie **denselben Stand erneut** mit einem anderen Profil, einer importierten Baseline oder einem geänderten Abweichungsregister bewerten wollen, ohne die Domäne noch einmal zu lesen,
- Sie ein reproduzierbares Ergebnis für ein Datum brauchen (der Lauf ist der Nachweis; das Manifest belegt, dass er nicht verändert wurde, siehe [Automatisierung](automation.de.md)),
- eine OU als Ganzes bewertet werden soll, zum Beispiel jede OU unterhalb von `OU=Server`.

Live abfragen, wenn Sie das Ergebnis für einen **bestimmten Server** brauchen (Sicherheitsfilterung zählt), WMI-Filter, die auf dem Computer ausgewertet werden, oder den
tatsächlichen Zustand des Systems. `New-GPODocumentation -Benchmark` bewertet während der Dokumentation und nutzt die Daten, die es gerade gelesen hat, braucht also keinen zweiten Durchlauf.

```powershell
# Ohne Benchmark dokumentieren (geplant, zum Beispiel monatlich) ...
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso'

# ... und den neuesten Lauf später beliebig oft bewerten, mit anderen Profilen oder einem Abweichungsregister (offline, die Domäne wird nicht berührt)
$run = Get-ChildItem D:\Docs\corp.local -Directory | Where-Object Name -match '^\d{8}-\d{6}$' | Sort-Object Name | Select-Object -Last 1
Invoke-GPOSecurityBenchmark -RunPath $run.FullName -Profile MS-Baseline, CIS-L1 -DeviationFile D:\Docs\deviations.csv
Invoke-GPOSecurityBenchmark -RunPath $run.FullName -Profile BSI -Language en -OutputPath D:\Reports\Contoso-BSI

# Nur die gelieferte Kundendokumentation: die OU der Member Server und jede OU darunter
Invoke-GPOSecurityBenchmark -RunPath D:\Customers\Contoso\corp.local\20261209-080000 -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Profile CIS-L1

# Ein Server genau (live): seine Sicherheitsfilterung und der tatsächliche Zustand
Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline -ReadSystemState
```

Ein Lauf braucht `EffectivePolicy.csv` und `LinkTargets.csv`; Läufe alter Modulversionen ohne diese Dateien werden mit einer Meldung abgelehnt, dann einen neuen Lauf erzeugen.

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

## Gegen welche Daten der Benchmark prüft

Das Modul liefert **keine Originaldaten** von Microsoft, DISA oder CIS mit. Baselines und STIGs ändern sich mehrmals im Jahr (die DISA-STIGs jedes Quartal), eine Kopie im Modul wäre also bald veraltet, und die Nutzungsbedingungen mancher Quellen erlauben keine Weitergabe. Eingebaut ist der eigene, kleine Katalog des Moduls; für Ergebnisse nah am Original bringen Sie die aktuelle Version mit, und das Modul wandelt sie um.

| Profil | Daten im Modul | Wie genau | Stattdessen gegen das Original prüfen |
| --- | --- | --- | --- |
| `MS-Baseline` | Eigene Prüfungen nach den öffentlichen Empfehlungen von Microsoft (Startersatz) | Näherung; die Tags ließen sich aus öffentlicher Quelle nicht prüfen | Baseline Ihrer Windows-Server-Version laden, dann `-BaselinePath` oder `New-GPOBenchmarkCatalog -BaselinePath` |
| `CIS-L1`, `CIS-L2` | Eigene Formulierung der öffentlichen CIS-Empfehlungen, keine CIS-IDs; gegen die öffentliche Liste CIS Windows Server 2022 v5.1.1 L1 DC abgeglichen | Näherung | CIS Build Kit (SecureSuite-Mitglieder) als Baseline oder ein eigener Katalog; für verbindliche Nachweise CIS-CAT |
| `STIG` | Eigene Formulierung; Werte gegen die DISA Windows Server 2022 STIG V2R11 abgeglichen | Näherung | `New-GPOBenchmarkCatalog -StigPath` mit dem aktuellen, kostenlosen STIG-ZIP Ihrer Version. Etwa 60 bis 65 Prozent der Regeln der STIGs für Windows Server 2016, 2019, 2022 und 2025 werden umgewandelt; der Rest sind manuelle Prüfungen (in der `*.catalog.skipped.csv`, mit Semikolon getrennt wie die anderen CSV-Dateien) |
| `BSI` | Eigene Lesart, was eine Anforderung als Gruppenrichtlinien-Einstellung bedeutet | Eigene Lesart | Ein eigener Katalog |
| Name einer importierten Baseline oder eines eigenen Katalogs | Genau die Dateien, auf die Sie zeigen | Exakt für alles, was sich mit Gruppenrichtlinien prüfen lässt | |

Sie wählen also je Lauf: die eingebauten Profile für eine schnelle technische Vorprüfung oder einen Katalog, den Sie aus der aktuellen Baseline oder STIG der eingesetzten Windows-Server-Version erzeugt haben (`-CatalogPath` oder `-BaselinePath`). Beides lässt sich in einem Lauf und nebeneinander bewerten. Einzelheiten und der Ablauf, um einen Katalog zu erneuern: [Benchmarks aktuell halten](#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge).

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

## Benchmarks aktuell halten: Baselines, STIGs und eigene Kataloge

Die Bewertung selbst funktioniert für jede Windows-Server-Version gleich, **der Inhalt eines Benchmarks ist aber je Version verschieden**: Eine Baseline für Windows Server 2022 kennt Einstellungen nicht,
die erst mit 2025 neu sind, und verlangt Einstellungen, die 2025 geändert oder entfernt hat. Gegen 2025-Server bewertet, liefert sie falsche `Fail`- und `NotConfigured`-Ergebnisse.
Bewerten Sie deshalb jede Server-Generation mit der Baseline der eigenen Version und aktualisieren Sie sie, wenn der Hersteller eine neue veröffentlicht. Der eingebaute Katalog ist ein
versionsunabhängiger Startersatz (gegen die Listen für Windows Server 2022 abgeglichen); er ersetzt nicht die Baseline Ihrer Version.

### Was herunterzuladen ist

| Quelle | Was Sie brauchen | Wo | Verwendung |
| --- | --- | --- | --- |
| Microsoft Security Baseline | Das ZIP „Windows Server *Version* Security Baseline“, entpackt. Es enthält die GPO-Backups (das Modul findet sie an ihrer `gpreport.xml`, normalerweise in einem Ordner `GPOs`) | Microsoft Security Compliance Toolkit (Microsoft Download Center, kostenlos). Auf der Seite die Baseline Ihrer Windows-Server-Version suchen | `-BaselinePath` oder `New-GPOBenchmarkCatalog -BaselinePath` |
| DISA STIG | Das ZIP „Microsoft Windows Server *Version* STIG“. Es enthält die XCCDF-Datei (`*_Manual-xccdf.xml`); das ZIP kann unverändert verwendet werden | public.cyber.mil/stigs/downloads (kostenlos, öffentlich). Eine neue Windows-Version bekommt ihre STIG oft erst einige Zeit nach dem Release | `New-GPOBenchmarkCatalog -StigPath` |
| CIS Benchmark | Das Benchmark-Dokument Ihrer Version (PDF), nach Registrierung kostenlos für nicht kommerzielle Nutzung; es gelten die Nutzungsbedingungen von CIS. Mitglieder von CIS SecureSuite erhalten außerdem die **Build Kits** mit GPO-Backups | cisecurity.org | Die eingebauten `CIS-L1` / `CIS-L2` sind die eigene Formulierung der öffentlichen Empfehlungen durch das Modul, nicht die Daten von CIS. Ein Build Kit (GPO-Backups) lässt sich wie eine Microsoft-Baseline verwenden (`-BaselinePath`, `New-GPOBenchmarkCatalog -BaselinePath`, ein Ordner je Stufe); mit einem echten Build Kit wurde das nicht getestet. Das PDF lässt sich nicht umwandeln: Werte in einen [eigenen Katalog](#eigene-kataloge) übernehmen; für verbindliche Nachweise CIS-CAT |
| BSI IT-Grundschutz | Das Kompendium | bsi.bund.de | Das Profil `BSI` ist die eigene Lesart des Moduls; Änderungen in einem eigenen Katalog |

### `-BaselinePath` direkt oder Katalog?

| | `-BaselinePath` mit `-BaselineName` | `-CatalogPath` mit einer Datei aus `New-GPOBenchmarkCatalog` |
| --- | --- | --- |
| Am besten für | Einen schnellen Blick, eine einmalige Bewertung, die entpackte Baseline liegt bereit | Routine- und geplante Läufe, Teams, Kunden, alles, was nachvollziehbar sein muss |
| Was Sie aufbewahren | Den heruntergeladenen Ordner (die Baseline wird bei jedem Lauf neu umgewandelt) | Eine kleine JSON-Datei, die Sie prüfen, versionieren und ohne das ZIP weitergeben können |
| Quellen | Nur GPO-Backups der Microsoft-Baseline | Microsoft-Baseline **und DISA-STIG** (eine XCCDF-Datei ist kein GPO-Backup, braucht also immer die Umwandlung) |
| Anpassen | Nein | Ja: Schweregrad ändern, nicht passende Einstellungen entfernen, eigene Prüfungen ergänzen, mehrere Dateien kombinieren |
| Pflege | Keine; das Profil ist genau der Ordner, auf den Sie zeigen | Sie entscheiden, wann eine neue Version umgewandelt wird (siehe unten) |
| Wo es funktioniert | `Invoke-GPOSecurityBenchmark`, `New-GPODocumentation -Benchmark`, Batch (`baselinePath`) | Genauso: `-CatalogPath` / Batch `catalogPath` |

`-BaselineName` benennt nur das Profil einer `-BaselinePath`-Baseline (Standard: der Ordnername). Ein Katalog hat seinen Profilnamen aus `-Name` von `New-GPOBenchmarkCatalog`; diesen Namen bei `-Profile` verwenden.

### Katalog erzeugen

```powershell
# Microsoft-Baseline von Windows Server 2025 -> D:\Catalogs\MS-WS2025.catalog.json
New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs

# DISA-STIG von Windows Server 2025 (das heruntergeladene ZIP unverändert) -> STIG-WS2025.catalog.json plus STIG-WS2025.catalog.skipped.csv
New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs

# Verwenden: offline gegen einen Dokumentationslauf oder live
$run = 'D:\Docs\corp.local\20261209-080000'
Invoke-GPOSecurityBenchmark -RunPath $run -CatalogPath D:\Catalogs\MS-WS2025.catalog.json, D:\Catalogs\STIG-WS2025.catalog.json -Profile MS-WS2025, STIG-WS2025

# Die eingebauten Profile (CIS-L1, BSI, ...) neben den eigenen behalten: die eingebauten Kataloge sind der Ordner Benchmarks des Moduls
$builtIn = Join-Path (Get-Module GPODocumentation).ModuleBase 'Benchmarks'
Invoke-GPOSecurityBenchmark -Computer SRV01 -CatalogPath $builtIn, D:\Catalogs\MS-WS2025.catalog.json -Profile CIS-L1, MS-WS2025
```

#### Durchgespieltes Beispiel: Windows Server 2025, STIG und Microsoft-Baseline

1. **STIG laden.** Aus der DISA-STIG-Bibliothek (cyber.mil/stigs/downloads) das ZIP „Microsoft Windows Server 2025 STIG“, zum Beispiel `U_MS_Windows_Server_2025_V1R4_STIG.zip`. Unverändert lassen.
2. **Microsoft-Baseline laden.** Aus dem Microsoft Security Compliance Toolkit die Baseline Ihrer Windows-Server-Version, das ZIP entpacken, zum Beispiel nach `D:\Baselines\WS2025`. Die GPO-Backups (Ordner mit einer `gpreport.xml`) liegen darunter, normalerweise in `GPOs`.
3. **Beide umwandeln** (einmal, und nach jedem neuen Release erneut):

   ```powershell
   New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_V1R4_STIG.zip -Name STIG-WS2025-V1R4 -OutputPath D:\Catalogs
   New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs
   ```

   ```text
   Name        : STIG-WS2025-V1R4
   Path        : D:\Catalogs\STIG-WS2025-V1R4.catalog.json
   Source      : Stig
   Rules       : 174
   Skipped     : 117
   SkippedPath : D:\Catalogs\STIG-WS2025-V1R4.catalog.skipped.csv
   ```

   Die Zahlen sind die der STIG V1R4 zum Zeitpunkt der Erstellung; sie ändern sich mit jedem Release. Die nicht umgewandelten Regeln sind manuelle Prüfungen. So sehen Sie, welche das sind:

   ```powershell
   Import-Csv D:\Catalogs\STIG-WS2025-V1R4.catalog.skipped.csv -Delimiter ';' | Group-Object Reason | Sort-Object Count -Descending | Format-Table Count, Name -AutoSize
   ```

4. **Verwenden.** Einen Dokumentationslauf offline gegen beide bewerten und Scores und fehlgeschlagene Prüfungen ansehen:

   ```powershell
   $run = 'D:\Docs\corp.local\20261209-080000'
   $result = Invoke-GPOSecurityBenchmark -RunPath $run -CatalogPath D:\Catalogs\STIG-WS2025-V1R4.catalog.json, D:\Catalogs\MS-WS2025.catalog.json -Profile STIG-WS2025-V1R4, MS-WS2025 -OutputPath D:\Reports\WS2025
   $result.Score | Format-Table Target, Role, Profile, Score, Grade, Pass, Fail, NotConfigured
   $result.Result | Where-Object { $_.Status -eq 'Fail' -and $_.Severity -eq 'High' } | Format-Table Profile, RuleId, Title
   ```

   Der Bericht `D:\Reports\WS2025\SecurityBenchmark.html` zeigt einen Score je System und Profil, mit der STIG-ID (`WN25-...`) als Id jeder Prüfung.
5. **Zur Routine machen.** Katalogpfade und Profilnamen in die Batch-Datei (`catalogPath`, `benchmarkProfile`) oder in `New-GPODocumentation -Benchmark -CatalogPath ... -BenchmarkProfile ...` eintragen.

Dieselben Schritte als Skript mit Parametern, einschließlich der Offline-Bewertung eines Laufs: [Examples/New-BenchmarkCatalogs.sample.ps1](../Examples/New-BenchmarkCatalogs.sample.ps1).

```powershell
.\Examples\New-BenchmarkCatalogs.sample.ps1 -StigZip D:\Downloads\U_MS_Windows_Server_2025_V1R4_STIG.zip -StigName STIG-WS2025-V1R4 `
    -BaselineFolder D:\Baselines\WS2025 -CatalogFolder D:\Catalogs -RunPath D:\Docs\corp.local\20261209-080000
```

`-CatalogPath` **ersetzt** den eingebauten Katalog: das Profil des eigenen Katalogs also mit `-Profile` nennen (das Standardprofil `MS-Baseline` gibt es nur im eingebauten) und den Ordner `Benchmarks`
wie oben hinzufügen, wenn zusätzlich CIS-L1, CIS-L2, STIG oder BSI gewünscht sind. Im Dokumentationslauf `New-GPODocumentation -Benchmark -CatalogPath ... -BenchmarkProfile MS-WS2025`;
in der Batch-Datei `"catalogPath": [ "D:\\Catalogs\\MS-WS2025.catalog.json" ]` zusammen mit `"benchmarkProfile": [ "MS-WS2025" ]` (siehe [Batch-Betrieb](batch.de.md)).

Was die Umwandlung macht:

- **Baseline:** Jede prüfbare Computereinstellung (Registry-Werte, Kontorichtlinie, Benutzerrechte, Überwachungsrichtlinie, Dienste) wird zu einer Prüfung, die genau den Wert der Baseline erwartet. Der GPO-Name bestimmt die Rolle („Domain Controller“, „Member Server“, „Domain Security“; alle anderen gelten für beide). Das Ergebnis ist dasselbe wie bei `-BaselinePath`, nur gespeichert.
- **STIG:** Registry-Werte (`HKLM`), erweiterte Überwachungsrichtlinie (Unterkategorie und Success/Failure), Benutzerrechte („nur die folgenden Gruppen“ und „niemand“) und Grenzwerte der Kontorichtlinie (Kennwortlänge, Chronik, Alter, Sperre) werden zu Prüfungen. CAT I, II und III werden zu High, Medium und Low. Die Rolle folgt dem Regeltitel (Domain Controller / Member Server; eine Regel ohne Angabe gilt für beide). Die Id ist die STIG-ID (zum Beispiel `WN25-SO-000010`), die Referenz enthält die V- und SV-Nummer, die Abhilfe den ersten Teil des Korrekturtexts der DISA.
- **Nicht umgewandelt:** alles, was Gruppenrichtlinien nicht prüfen können (Dateiberechtigungen, installierte Features, lokale Konten, manuelle Prüfungen, Benutzereinstellungen). Die `*.catalog.skipped.csv` listet jede mit STIG-ID, Schweregrad, Titel und Grund auf, damit klar ist, was manuell bleibt. Eine STIG umfasst mehr als Gruppenrichtlinien: Ein Teil der Regeln steht in dieser Liste.
- Die Umwandlung ersetzt nie eine Datei ohne `-Force`, schreibt nichts, wenn keine Prüfung entstanden ist, und unterstützt `-WhatIf`. Die STIG wird ohne Auflösung externer Entitäten gelesen; ein ZIP wird in einen temporären Ordner entpackt, der danach wieder gelöscht wird.

Die Kataloge sind einfaches JSON; das Format steht unter [Eigene Kataloge](#eigene-kataloge). Eine STIG- oder Baseline-Prüfung ist eine technische Vorprüfung, abgeleitet aus dem veröffentlichten Text. Für verbindliche Nachweise die Werkzeuge des Herausgebers verwenden (SCAP, `Evaluate-STIG`, CIS-CAT).

### Neue Baseline- oder STIG-Version einspielen

1. Neues Release laden (Security Compliance Toolkit oder public.cyber.mil) und die Baseline entpacken.
2. In einen Katalog umwandeln, dessen Name die Version trägt, zum Beispiel `-Name MS-WS2025-v2`. Die alte Datei behalten.
3. Denselben Dokumentationslauf gegen alt und neu bewerten, um vor dem Umstieg zu sehen, was die neue Version ändert (offline, die Domäne wird nicht berührt):

   ```powershell
   Invoke-GPOSecurityBenchmark -RunPath $run -Profile MS-WS2025-v1, MS-WS2025-v2 `
       -CatalogPath D:\Catalogs\MS-WS2025-v1.catalog.json, D:\Catalogs\MS-WS2025-v2.catalog.json
   ```

4. Geplante Läufe oder Batch-Datei auf den neuen Katalog und das neue Profil umstellen und beide Dateien in der Versionsverwaltung halten.
5. Abweichungsregister: Einträge verweisen auf die Id der Prüfung. Ids eines Baseline-Katalogs enthalten den Profilnamen (`MS-WS2025-v2:...`); ein Eintrag für `MS-WS2025-v1` passt also nicht zum neuen Profil. Sollen die Abweichungen ohne Änderung weiter gelten, die neue Version mit **demselben** `-Name` und `-Force` umwandeln (der Vergleich nebeneinander entfällt); STIG-Ids (`WN25-...`) bleiben zwischen Releases bei Regeln, die bestehen bleiben, in der Regel gleich.

Eine erzeugte Datei nicht bearbeiten: Die nächste Umwandlung mit `-Force` ersetzt sie. Ausnahmen gehören ins [Abweichungsregister](#abweichungsregister), eigene Ergänzungen in eine separate Katalogdatei, die Sie zusammen mit der erzeugten übergeben.

### Kunden-Baseline aus der wirksamen Richtlinie Ihrer GPOs

Ein Kunde wendet auf seine Server meist mehrere GPOs an: zuerst eine Microsoft-Baseline, danach eigene GPOs, die einzelne Einstellungen verbessern oder überschreiben. Entscheidend ist das Ergebnis **nach der Rangfolge**.
`New-GPOBenchmarkCatalog -RunPath` macht genau dieses Ergebnis zu einem Katalog, der eigenen Baseline des Kunden, gegen die sich die Systeme live testen lassen.

**Was Sie brauchen:** einen Dokumentationslauf der Domäne (`New-GPODocumentation`, `-SkipBackup` genügt). Er enthält die GPOs, ihre Verknüpfungen und Einstellungen; heruntergeladen wird nichts.

```powershell
# 1. Die Domäne dokumentieren (einmal; erneut, wenn der Kunde GPOs geändert hat)
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso' -SkipBackup
$run = 'D:\Docs\corp.local\20261209-080000'

# 2. Wirksame Richtlinie der Domain-Controller-OU -> Kunden-Baseline (Member Server: -TargetOu 'OU=Server,DC=corp,DC=local')
New-GPOBenchmarkCatalog -RunPath $run -Name CUST-DC -OutputPath D:\Catalogs
```

```text
Name        : CUST-DC
Path        : D:\Catalogs\CUST-DC.catalog.json
Source      : Effective
Rules       : 312
Skipped     : 0
SkippedPath :
Conditional : 4
```

*(Beispielwerte.)* `Rules` ist die Zahl der Prüfungen, `Conditional` wie viele davon aus einer GPO mit Sicherheitsfilterung oder WMI-Filter stammen (siehe unten).

```powershell
# 3. Die Domain Controller live gegen die Kunden-Baseline testen, einschließlich des tatsächlichen Zustands jedes Systems
Invoke-GPOSecurityBenchmark -Computer DC01, DC02 -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC -ReadSystemState

# 4. Später: einen neueren Lauf offline gegen dieselbe Baseline bewerten; jede geänderte Einstellung ist eine Abweichung (Drift der Richtlinie)
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20270105-080000 -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC
```

So arbeitet die Umwandlung:

- Die GPOs der OU werden wie im Benchmark selbst in **Rangfolge** aufgelöst (Verknüpfungen, Enforced, Block Inheritance, deaktivierte Computerkonfiguration). Für jede prüfbare Computereinstellung (Registry-Werte, Kontorichtlinie, Sicherheitsoptionen, Benutzerrechte, Überwachungsrichtlinie, Dienste) wird der gewinnende Wert zu einer Prüfung, die genau diesen Wert erwartet; bei Benutzerrechten genau diese Mitglieder.
- Die **Referenz** einer Prüfung nennt die gewinnende GPO und die GPOs, die sie überschreibt, zum Beispiel `GPO "Customer Hardening"; overrides: MS Baseline DC`. So sehen Sie, was der Kunde gegenüber der Baseline darunter bewusst geändert hat. Das Beispielskript listet diese Überschreibungen auf.
- Eine Einstellung, die nur aus einer GPO mit Sicherheitsfilterung oder WMI-Filter kommt, ist **bedingt**: Das OU-Modell kann nicht wissen, welche Computer sie bekommen. Sie bleibt im Katalog und ist in der Referenz markiert. Mit `-ExcludeConditional` werden solche Einstellungen weggelassen.
- Bei einem **Domain Controller** zählt die Kontorichtlinie (Kennwort, Sperre, Kerberos) nur aus GPOs, die an die Domäne verknüpft sind, wie im übrigen Benchmark. Die Rolle ergibt sich aus der OU (Domain-Controller-OU: Domain Controller, sonst Member Server) oder aus `-Role`.
- Verwendet wird nur die **Computerkonfiguration**. Das Ergebnis ist ein Modell aus den Verknüpfungen der OU, nicht das RSoP eines einzelnen Computers: lokale Richtlinien und Einstellungen ohne prüfbaren Wert gehören nicht dazu. Für einen bestimmten Computer eine OU umwandeln, die nur vergleichbare Computer enthält, oder live mit `-ReadSystemState` testen: Das liest, was das System wirklich hat.
- Der Katalog wird nicht von Hand bearbeitet: Ändert der Kunde GPOs, erneut dokumentieren und mit neuem Namen umwandeln (zum Beispiel `CUST-DC-2027Q1`). Ein neuerer Lauf gegen die ältere Baseline bewertet zeigt, was sich geändert hat.

Ein Lauf, der gegen seine eigene Kunden-Baseline bewertet wird, besteht jede Prüfung (an echten Läufen getestet). Abweichungen erscheinen erst, wenn Systeme oder eine spätere Richtlinie abweichen. Dieselben Schritte als Skript, einschließlich der Liste der Überschreibungen und des Live-Tests: [Examples/New-CustomerBaselineCatalog.sample.ps1](../Examples/New-CustomerBaselineCatalog.sample.ps1).

```powershell
.\Examples\New-CustomerBaselineCatalog.sample.ps1 -RunPath $run -Name CUST-DC -CatalogFolder D:\Catalogs -Computer DC01, DC02 -ReadSystemState
```

#### Durchlauf in einer Testumgebung: GPOs der Domain Controller exportieren, dann den Ist-Zustand dagegen testen

In einer PowerShell mit erhöhten Rechten auf einem Domain Controller oder Verwaltungsserver mit RSAT ausführen, als Domain Admin (das Konto muss lokaler Administrator auf den gelesenen Systemen sein, WinRM muss erreichbar sein).

```powershell
Import-Module GPODocumentation

# 1. Export: die GPOs dokumentieren (Einstellungen, Verknüpfungen, Rangfolge). In der Domäne wird nichts geändert.
New-GPODocumentation -OutputPath C:\GPODoc -CustomerName 'Lab' -SkipBackup
$run = (Get-ChildItem C:\GPODoc\*\* -Directory | Sort-Object Name | Select-Object -Last 1).FullName

# 2. Katalog: das Ergebnis aller GPOs der Domain-Controller-OU nach Rangfolge wird die Lab-Baseline
$catalog = New-GPOBenchmarkCatalog -RunPath $run -Name LAB-DC -OutputPath C:\Catalogs
$catalog | Format-List Name, Rules, Conditional, Path

# 3. Ist-Zustand testen: beide Sichten jedes Domain Controllers werden mit dem Katalog verglichen
$result = Invoke-GPOSecurityBenchmark -Computer DC01, DC02 -CatalogPath $catalog.Path -Profile LAB-DC -ReadSystemState -OutputPath C:\Benchmark\before
```

Das Ergebnis steht in `C:\Benchmark\before\SecurityBenchmark.html` oder in `BenchmarkResults.csv` (Spalten `Status`, `SystemStatus`, `Consistency`). In einem gesunden Lab ist fast alles `Confirmed`: Die GPOs setzen den Wert und das System hat ihn. Weil der Katalog aus denselben GPOs entsteht, ist die GPO-Seite zwangsläufig erfüllt; getestet wird hier der **tatsächliche Zustand**.

Um den Test in Aktion zu sehen, eine Einstellung auf einem Domain Controller absichtlich ändern und Schritt 3 erneut in einen anderen Ordner ausführen:

```powershell
# Beispiel: das System vom GPO abweichen lassen (danach zurücksetzen oder per gpupdate /force wiederherstellen)
Invoke-Command -ComputerName DC01 -ScriptBlock {
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name LmCompatibilityLevel -Value 1
}
Invoke-GPOSecurityBenchmark -Computer DC01 -CatalogPath $catalog.Path -Profile LAB-DC -ReadSystemState -OutputPath C:\Benchmark\after
```

Die Prüfung zu diesem Wert zeigt jetzt `Consistency` = `Drift` (GPO erfüllt, System nicht); `Drift`-Anzahl und Systemscore ändern sich in der Konsolenübersicht. Die `Drift`-Zeilen sind die Befunde: GPO noch nicht angewendet, lokal überschrieben oder nicht repliziert.

Hat der Kunde oder haben Sie GPOs geändert, Schritte 1 und 2 mit neuem Namen (`LAB-DC-2`) wiederholen und den neuen Lauf offline gegen den alten Katalog bewerten, um zu sehen, welche Einstellungen der Richtlinie sich geändert haben (siehe Schritt 4 oben).

#### Anwendungsfälle: Änderungen im Zeitverlauf und eine Domäne gegen eine andere

**Änderungen im Zeitverlauf.** Den Katalog des vereinbarten Zustands (zum Beispiel `CUST-DC-2026Q4`) in der Versionsverwaltung halten. Jedes Quartal oder nach einer Änderung des Kunden die Domäne neu dokumentieren und den neuen Lauf dagegen bewerten:

```powershell
Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20270105-080000 -CatalogPath D:\Catalogs\CUST-DC-2026Q4.catalog.json -Profile CUST-DC-2026Q4
```

Jedes `Fail` ist eine Einstellung, deren wirksamer Wert sich seit der Baseline geändert hat, `NotConfigured` eine Einstellung, die keine GPO mehr setzt. Die Prüfung zeigt Soll- und Istwert und nennt die GPO, die den Sollwert gesetzt hat. War die Änderung gewollt, einen neuen Katalog mit neuem Namen erzeugen; der alte bleibt als Nachweis.

**Eine Domäne gegen eine andere** (zum Beispiel Produktion gegen Test oder zwei Standorte eines Kunden, die gleich gehärtet sein sollen). Den Katalog aus Domäne A erzeugen und Domäne B dagegen bewerten; das geht offline aus einem Lauf und live:

```powershell
New-GPOBenchmarkCatalog -RunPath $runA -Name CORP-A -OutputPath D:\Catalogs

# Offline, aus einem Dokumentationslauf der Domäne B
Invoke-GPOSecurityBenchmark -RunPath $runB -CatalogPath D:\Catalogs\CORP-A.catalog.json -Profile CORP-A

# Live, auf Wunsch mit dem tatsächlichen Zustand der Domain Controller der Domäne B
Invoke-GPOSecurityBenchmark -Domain b.corp.local -Server dc1.b.corp.local -Credential (Get-Credential) -CatalogPath D:\Catalogs\CORP-A.catalog.json -Profile CORP-A
```

Das Ergebnis listet jede Einstellung von A, die B anders (`Fail`) oder gar nicht setzt (`NotConfigured`). Der Vergleich gilt in eine Richtung: Einstellungen, die nur B hat, erscheinen nicht; dafür einen Katalog aus B erzeugen und A dagegen bewerten. Eingebaute Domänengruppen bei Benutzerrechten (Domain Admins, Enterprise Admins usw.) werden über ihre RID verglichen und gelten daher in beiden Domänen als gleich. Eine Gruppe des Kunden, etwa `Tier0-Admins`, hat eine domänenspezifische SID und erscheint deshalb als Unterschied.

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

In einem Dokumentationslauf landen die Dateien im Lauf-Ordner, `index.html` verlinkt den Bericht und `Summary.json` hat einen Abschnitt `Benchmark`. Am Ende des Laufs (ohne `-Quiet`) zeigt die Konsole die Tabelle "Security benchmark" mit Score und Note je System und Profil. Ein fehlgeschlagener Benchmark bricht die Dokumentation nie ab: Die Konsole zeigt dann `[WARN] The benchmark was requested but not produced` mit dem Grund, `Summary.json` hat statt `Benchmark` den Eintrag `BenchmarkError`, und das Ergebnisobjekt hat `BenchmarkError` (leer, wenn der Benchmark lief).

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
`baselinePath`, `baselineName`, `deviationFile`, `evaluateWmiFilter`, `language`), siehe [Batch-Betrieb](batch.de.md).

## Sprache des Berichts

Der Benchmark-Bericht `SecurityBenchmark.html` ist standardmäßig deutsch. Mit `-Language en` entsteht er komplett auf Englisch: Oberfläche, Legende, Statusnamen, Methodik und die BSI-Anforderungen (Titel, Hinweise, Bausteine). Die Prüfungstitel der Kataloge sind ohnehin englisch. Die CSV-Dateien behalten Spaltennamen und Werte; nur `Title` und `Hint` in `BenchmarkBsi.csv` folgen der Sprache.

- `Invoke-GPOSecurityBenchmark -Language en`
- `New-GPODocumentation -Benchmark -Language en`: ein Parameter für alles, der Benchmark-Bericht folgt ihm
- Batch-Betrieb: `"language": "en"`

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

`-CatalogPath` lädt eigene JSON-Dateien statt des eingebauten Katalogs. `New-GPOBenchmarkCatalog` schreibt dieses Format aus einer Baseline oder einer DISA-STIG
(siehe [Benchmarks aktuell halten](#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge)); eine Datei lässt sich auch von Hand schreiben. Das Format entspricht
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
- Der eingebaute Katalog ist nicht an eine Windows-Server-Version gebunden und wurde nur gegen die Listen für 2022 abgeglichen. Für eine neuere (oder ältere) Version die Baseline oder
  STIG dieser Version verwenden, siehe [Benchmarks aktuell halten](#benchmarks-aktuell-halten-baselines-stigs-und-eigene-kataloge).
- Ein Katalog aus einer STIG enthält nur, was Gruppenrichtlinien prüfen können (Registry-Werte, Überwachungsrichtlinie, Benutzerrechte, Kontorichtlinie); der Rest steht in der `*.catalog.skipped.csv`
  und bleibt eine manuelle Prüfung. CIS Benchmarks lassen sich nicht importieren.
- Die BSI-Prüfungen sind die eigene Lesart des Moduls, was eine Anforderung als Gruppenrichtlinien-Einstellung bedeutet (Anforderungs-IDs und Stufen wurden
  am IT-Grundschutz-Kompendium geprüft). Die meisten BSI-Anforderungen sind Prozess- und Konzeptanforderungen und bleiben manuell (siehe unten); die BSI-Sicht ist
  eine Nachweisliste, keine IT-Grundschutz-Prüfung und keine Zertifizierung.
- Site-Links werden nicht modelliert. Ohne `-ReadSystemState` ist das Ergebnis ein Modell aus dem Active Directory und keine Messung des Clients (siehe
  [Wirksame Richtlinie](effective-policy.de.md)).
