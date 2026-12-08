# Manually maintained fields (`GPOMetadata.csv`)

English | [Deutsch](metadata.de.md)

[Documentation index](README.md) > Manual fields

Owner, purpose, test and approval of a GPO: facts that AD cannot know and that you record yourself.

## Manually maintained fields (`GPOMetadata.csv`)

AD cannot know why a GPO exists or who approved it. These fields are kept in `<OutputPath>\<domain>\GPOMetadata.csv`
(next to the run folders, so it survives all runs and `-KeepRuns`):

| Column | Shown on the GPO page in |
| --- | --- |
| `Verantwortlicher` | General information |
| `Zweck`, `BetroffeneSysteme` | Purpose of the policy |
| `BetroffeneBenutzergruppen`, `BetroffeneComputer`, `Nebenwirkungen`, `Abhaengigkeiten` | Impact |
| `Testumgebung`, `Testdatum`, `Tester`, `FreigabeDurch` | Test and approval |
| `RollbackHinweis` | Rollback |

1. Run the tool once: it adds a row with empty fields for every new GPO (matched by `GpoId`).
2. Fill in the columns (Excel or any editor, save as UTF-8 with `;` as separator) and run the tool again.
3. The values appear on the GPO pages; fields that are still empty show an orange placeholder with the column name.

Existing entries are never overwritten, only `GpoName` is refreshed. If `Zweck` is empty, the GPMC comment is shown
as the purpose (marked "aus AD-Beschreibung"). The affected link targets (active links) are filled in automatically.
The fields are not part of the CSV exports, findings or comparisons.

## See also

- [Output](output.md): where `GPOMetadata.csv` lives and what a GPO page contains
- [Registry values and comments](settings.md): the GPMC comment that is used as the purpose
- [Reference](reference.md): the notes on owner and "Created by"
