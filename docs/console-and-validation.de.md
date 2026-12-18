# Konsolenausgabe und Eingabeprüfung

[English](console-and-validation.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Konsole und Eingabeprüfung

Was die Befehle in der Konsole ausgeben, wie man das abschaltet und welche Parameterwerte abgelehnt werden, bevor etwas
läuft.

## Konsolenausgabe

Jeder Befehl, der ein Ergebnis erzeugt, gibt zusätzlich eine kompakte, farbige Zusammenfassung in der Konsole aus und
liefert weiterhin seine Objekte: `New-GPODocumentation` (Banner mit Forest, Domäne, DC und Konto, sechs
Fortschrittsschritte, Zusammenfassung der Hinweise), `Compare-GPODocumentation` (Änderungen je Bereich mit den
Markern `[ADD ]` / `[DEL ]` / `[CHG ]`), `Compare-GPO` und `Compare-GroupPolicySettings` (Einstellungstabelle). Die
Ausgabe ist reines ASCII (Rahmen, Tabellen und Marker) und sieht daher in Windows PowerShell 5.1 und PowerShell 7 in
jeder Konsolenschrift und Codepage gleich aus. Die Texte der Konsole sind englisch. Die HTML-Berichte sind standardmäßig deutsch und mit `-Language en` englisch (siehe [Ausgabe](output.de.md#sprache-der-erzeugten-seiten)).

Das von `New-GPODocumentation` zurückgegebene Objekt zeigt nur die wichtigsten Eigenschaften (Domäne, Pfade, Anzahlen,
Dauer). Die Findings stehen in `$result.Findings` (`GpoName`, `Code`, `Finding` als Klartext), z. B.
`$result.Findings | Format-Table GpoName, Code, Finding -Wrap`; `$result | Format-List *` zeigt alles.

Beispiel einer Konsolenausgabe (die Texte der Konsole sind englisch):

```text
+------------------------------------------------------------------+
| GPODocumentation 1.3.0 - Summary                                 |
+------------------------------------------------------------------+
| Domain: customer.local                                           |
| Run:    20261207-153000 (2026-12-07 15:30)                       |
+------------------------------------------------------------------+

-- Overview ---------------------------------------------------------
[INFO] 6 GPOs, 2 domain/OU/site link target(s) with links, 4 links
[WARN] 1 linked GPO(s) without any setting (no effect)
[WARN] 2 GPO(s) not linked anywhere
```

- `-Quiet` unterdrückt die Konsolenausgabe (die Objekte werden trotzdem zurückgegeben), nützlich in Skripten und
  geplanten Aufgaben.
- Die Umgebungsvariable `NO_COLOR` schaltet die Farben ab.
- Die Ausgabe geht nur an den Host und nie in die Objekt-Pipeline; `$r = New-GPODocumentation` oder `| Export-Csv`
  bleiben unberührt.
- `Show-GPODocumentationSummary -RunPath <Lauf-Ordner>` zeigt die Zusammenfassung eines vorhandenen Laufs offline an
  (liest die CSV-Dateien des Laufs); `Show-GPORunComparison` und `Show-GPOSettingComparison` stellen gespeicherte
  Vergleichsergebnisse dar.

## Eingabeprüfung

Parameter werden geprüft, bevor etwas ausgeführt wird, mit klarer Meldung:

- `-Domain`, `-Server`, `-DomainName`: nur DNS- oder NetBIOS-Namen. DN (`DC=corp,DC=local`), URL, `DOMAIN\name`,
  Leerzeichen oder Platzhalter werden abgelehnt. Ist `-Domain` in Wahrheit der Name eines Domain Controllers, weist
  der Fehler auf `-Server` hin.
- `-ServerName`: Hostname, FQDN oder `domain\computer`.
- `-Credential`: braucht `DOMAIN\user` oder `user@domain` (ein einfacher Benutzername wäre ein lokales Konto) und ein
  Kennwort.
- Pfade: `-OutputPath` darf keine vorhandene Datei sein, `-OutputFilePath` kein vorhandener Ordner, Lauf-Ordner
  müssen existieren; relative Pfade werden gegen den aktuellen PowerShell-Pfad aufgelöst.
- Etwas mit sich selbst zu vergleichen (dieselbe GPO, derselbe Server, derselbe Lauf-Ordner) wird abgelehnt.

## Siehe auch

- [Cross-Forest](cross-forest.de.md): die erlaubten Werte von `-Domain`, `-Server` und `-Credential` im Zusammenhang
- [Automatisierung, Integrität und Aufräumen](automation.de.md): `-Quiet` in geplanten Aufgaben
- [Referenz](reference.de.md): alle Befehle, auch die `Show-*`-Befehle
