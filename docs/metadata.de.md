# Manuell gepflegte Felder (`GPOMetadata.csv`)

[English](metadata.md) | Deutsch

[Dokumentationsübersicht](README.de.md) > Manuelle Felder

Verantwortlicher, Zweck, Test und Freigabe einer GPO: Angaben, die AD nicht kennen kann und die man selbst pflegt.

## Manuell gepflegte Felder (`GPOMetadata.csv`)

AD weiß nicht, warum eine GPO existiert oder wer sie freigegeben hat. Diese Felder stehen in
`<OutputPath>\<Domäne>\GPOMetadata.csv` (neben den Lauf-Ordnern, daher bleibt die Datei über alle Läufe und
`-KeepRuns` hinweg erhalten):

| Spalte | Angezeigt auf der GPO-Seite unter |
| --- | --- |
| `Verantwortlicher` | Allgemeine Informationen |
| `Zweck`, `BetroffeneSysteme` | Zweck der Richtlinie |
| `BetroffeneBenutzergruppen`, `BetroffeneComputer`, `Nebenwirkungen`, `Abhaengigkeiten` | Auswirkungen |
| `Testumgebung`, `Testdatum`, `Tester`, `FreigabeDurch` | Test und Freigabe |
| `RollbackHinweis` | Wiederherstellung / Rollback |

1. Das Tool einmal ausführen: Es legt für jede neue GPO (Zuordnung über `GpoId`) eine Zeile mit leeren Feldern an.
2. Die Spalten ausfüllen (Excel oder beliebiger Editor, als UTF-8 mit `;` als Trennzeichen speichern) und das Tool
   erneut ausführen.
3. Die Werte erscheinen auf den GPO-Seiten; noch leere Felder zeigen einen orangen Platzhalter mit dem Spaltennamen.

Vorhandene Einträge werden nie überschrieben, nur `GpoName` wird aktualisiert. Ist `Zweck` leer, wird der
GPMC-Kommentar als Zweck angezeigt (Hinweis „aus AD-Beschreibung“). Die betroffenen Verknüpfungsziele (aktive Links) werden
automatisch eingetragen. Die Felder sind nicht Teil der CSV-Exporte, Findings oder Vergleiche.

## Siehe auch

- [Ausgabe](output.de.md): wo `GPOMetadata.csv` liegt und was eine GPO-Seite enthält
- [Registry-Werte und Kommentare](settings.de.md): der GPMC-Kommentar, der als Zweck verwendet wird
- [Referenz](reference.de.md): die Hinweise zu Verantwortlichem und „Erstellt von“
