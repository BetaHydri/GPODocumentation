# Automation, integrity and housekeeping

English | [Deutsch](automation.de.md)

[Documentation index](README.md) > Automation

What a scheduled task or a CI job needs: machine readable results, a tamper check, clean-up of old runs and exit codes.

## Automation, integrity and housekeeping

| Feature | Description |
| --- | --- |
| `Summary.json` | Machine readable result of every run (counts, findings by code, findings) |
| `Manifest.sha256` | SHA256 of every file of the run (`sha256sum -c` compatible). `Test-GPODocumentationIntegrity -RunPath ...` reports Modified, Missing and Added files (revision proof) |
| `-KeepRuns <n>` / `Remove-GPOOldRun` | Keep only the newest n runs (minimum 2); ChangeLog, metadata and State are never deleted; `-WhatIf` supported |
| `-FailOnFinding <codes>` | Documentation is written first, then a terminating error is raised if one of the codes occurs (non-zero exit code for scheduled tasks and CI) |
| `-CustomerName` | Shown in the reports, the console banner and `Summary.json` |
| Filter box | The index has a client-side filter for the GPO, findings and conflict tables (works offline) |

```powershell
New-GPODocumentation -OutputPath D:\Docs -CustomerName 'Contoso' -KeepRuns 12 `
    -StaleAfterDays 730 -FailOnFinding CpasswordFound, NoAuthenticatedUsersRead -Quiet
Test-GPODocumentationIntegrity -RunPath D:\Docs\corp.local\20261207-153000 | Where-Object Status -ne OK
```

## See also

- [Output](output.md): where `Summary.json` and `Manifest.sha256` are written
- [Batch operation](batch.md): `-FailOnError`, `failOnFinding` and `keepRuns` for many targets
- [Notifications](notifications.md): a scheduled task that reports to Teams or a ticket system
- [Performance](performance.md): `Timings` in `Summary.json`
