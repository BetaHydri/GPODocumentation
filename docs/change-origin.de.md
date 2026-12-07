# Wer hat eine GPO geändert? (Änderungsherkunft)

[English](change-origin.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Änderungsherkunft

Wann, wo und von wem eine GPO geändert wurde, in zwei günstigen Stufen. Verwandte Themen: [Ausgabe](output.de.md)
(`ChangeLog.csv`), [Performance](performance.de.md), [Benachrichtigungen](notifications.de.md).

## Wer hat eine GPO geändert? (Änderungsherkunft)

Der Change Log beantwortet, *was* sich seit dem letzten Lauf geändert hat. *Wann*, *wo* und *von wem* kommen aus AD, in
zwei günstigen Stufen (nie eine Abfrage aller Domänencontroller):

| Stufe | Schalter | Ergebnis | Kosten |
| --- | --- | --- | --- |
| 1 Replikationsmetadaten | standardmäßig an, `-SkipChangeOrigin` schaltet ab | `ChangedAt` und `ChangedOnDc`: Zeitpunkt und Domänencontroller der letzten Änderung der GPO (bzw. des Link-/Vererbungsattributs der OU) | eine `Get-ADReplicationAttributeMetadata`-Abfrage je geändertem Objekt gegen den verwendeten DC |
| 2 Konto | `-ResolveChangedBy` | `ChangedBy` (`DOMAIN\user`) aus Ereignis 5136 im Security-Log **genau dieses einen** Ursprungs-DCs, gesucht in einem Zeitfenster von zwei Minuten um die Änderung | eine Ereignisprotokoll-Abfrage je geändertem Objekt auf einem DC |

```mermaid
flowchart TD
    RUN["New-GPODocumentation vergleicht den Lauf mit dem letzten"] --> Q0{"Änderung gefunden?"}
    Q0 -->|"nein, oder erster Lauf"| NONE["Es wird nichts nachgeschlagen"]
    Q0 -->|"ja"| S1["Stufe 1: Replikationsmetadaten<br/>standardmäßig an, -SkipChangeOrigin schaltet ab<br/>eine Abfrage je geändertem Objekt gegen den verwendeten DC"]
    S1 --> R1["ChangedAt und ChangedOnDc<br/>Zeitpunkt und Ursprungs-Domänencontroller"]
    R1 --> Q1{"-ResolveChangedBy gesetzt?"}
    Q1 -->|"nein"| E1["Eintrag zeigt Zeit und DC"]
    Q1 -->|"ja"| S2["Stufe 2: Ereignis 5136 im Security-Log<br/>nur dieses einen Ursprungs-DCs<br/>Zeitfenster von zwei Minuten um die Änderung"]
    S2 --> Q2{"Ereignis gefunden?"}
    Q2 -->|"ja"| R2["ChangedBy DOMAIN user<br/>Spalte Geändert laut AD zeigt Zeit, DC, Konto"]
    Q2 -->|"nein"| R3["nicht ermittelbar (Grund)<br/>eine Warnung nennt den Grund<br/>die Dokumentation läuft weiter"]
```

Hinweise: Nachgeschlagen werden nur Änderungen seit dem letzten Lauf (im ersten Lauf oder ohne Änderungen passiert
nichts). Die Überwachungsrichtlinie muss bereits aktiv sein, wenn die Änderung gemacht wird; Ereignisse entstehen nicht
rückwirkend. Wurde ein Attribut zwischen zwei Läufen mehrfach geändert, ist nur die letzte Änderung sichtbar. Stufe 2
braucht die Überwachungsrichtlinie „Verzeichnisdienständerungen überwachen“ auf den DCs (mit Überwachungseintrag auf den
GPO-Objekten) und Leserechte auf das Security-Log des DCs; wird das Ereignis nicht gefunden, steht `nicht ermittelbar`
im Eintrag und eine Warnung nennt den Grund. Fehler stoppen die Dokumentation nie. `RecordedBy` („Erstellt von“) bleibt
das Konto, das die Dokumentation ausgeführt hat; die AD-Fakten stehen in der Spalte „Geändert (laut AD)“ als
`Zeit / DC / Konto`.

## Siehe auch

- [Batch-Betrieb](batch.de.md): die Einstellungen `resolveChangedBy` und `skipChangeOrigin` je Ziel
- [Cross-Forest](cross-forest.de.md): entfernter Zugriff auf das Ereignisprotokoll des DCs
- [Benachrichtigungen](notifications.de.md): `changedAt`, `changedOnDc` und `changedBy` in der Nachricht
