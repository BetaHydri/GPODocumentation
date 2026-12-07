# Registry-Werte und Kommentare

[English](settings.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Einstellungen

Wie Registry-Schlüssel und Wertname Administrativer Vorlagen dokumentiert werden und wie GPO- und
Einstellungskommentare angezeigt werden.

## Registry-Werte (Schlüssel, Wertname, Typ, Daten)

Der native GPO-Report enthält weder Registry-Schlüssel noch Wertname einer Administrativen Vorlage. Das Tool liest
`registry.pol` (`Machine` und `User`) jeder GPO aus SYSVOL und dokumentiert das Ergebnis in der Kategorie
**Registry-Werte** der GPO-Seite, in `Settings.csv` (`Extension` = `registry.pol`) und in `RegistryValues.csv`
(`Hive`, `Key`, `ValueName`, `Type`, `Data`). Mit diesen Werten lässt sich eine Einstellung in Tools wie
<https://gpsearch.azurewebsites.net/> nachschlagen (Suche nach Registry-Schlüssel oder Wertname). Löschmarker
(`**del.`, `**DeleteValues`, `**DeleteKeys`) werden als solche angezeigt, ein nicht lesbarer GPO-Ordner erzeugt eine
Warnung. Die Werte fließen in `Compare-GPO`, `Compare-GroupPolicySettings`, den Lauf-Vergleich und die
Konflikterkennung ein. Abschaltbar mit `-SkipRegistryPol`; `Get-GPORegistryPolicy -Path <registry.pol>` liest eine
einzelne Datei. Unter PowerShell 7+ werden die Dateien ab 20 GPOs parallel gelesen (`-ThrottleLimit`, Standard 8,
auch mit `-Credential`); Windows PowerShell 5.1 liest sequenziell.

## Kommentare

Der GPO-Kommentar (GPMC: *Eigenschaften > Kommentar*) wird als **Kommentar (GPMC)** auf der GPO-Seite, als Spalte im
Index, in `Inventory.csv` (`Description`) und im Vergleich (`Compare-GPODocumentation`) ausgegeben. Kommentare an
einzelnen Einstellungen der Administrativen Vorlagen werden aus dem GPO-Report in die Spalte `Comment` der
`Settings.csv` gelesen und neben der Einstellung angezeigt; ein geänderter Kommentar zählt in `Compare-GPO` als
Unterschied.

## Siehe auch

- [Vergleichen](compare.de.md): wie die Werte in die Vergleiche einfließen
- [Sicherheits- und Hygiene-Prüfungen](findings.de.md): Einstellungskonflikte nutzen die Registry-Werte
- [Performance](performance.de.md): Kosten des Lesens von `registry.pol`
- [Manuell gepflegte Felder](metadata.de.md): der GPMC-Kommentar als Ersatz für den Zweck
