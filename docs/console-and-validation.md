# Console output and input validation

English | [Deutsch](console-and-validation.de.md)

[Documentation index](README.md) > Console and validation

What the commands print to the console, how to silence it, and which parameter values are rejected before anything runs.

## Console output

Every command that produces a result prints a compact, colored summary to the console, and still returns its
objects: `New-GPODocumentation` (banner with forest, domain, DC and account, six progress steps, summary of
findings), `Compare-GPODocumentation` (changes per area with `[ADD ]` / `[DEL ]` / `[CHG ]` markers),
`Compare-GPO` and `Compare-GroupPolicySettings` (settings table). The output is plain ASCII (boxes, tables and
markers), so it looks the same in Windows PowerShell 5.1 and PowerShell 7 in any console font or code page.
The console texts are English. The HTML reports are German by default and English with `-Language en` (see [Output](output.md#language-of-the-generated-pages)).

The object returned by `New-GPODocumentation` shows only the key properties (domain, paths, counts, duration). The
findings are in `$result.Findings` (`GpoName`, `Code`, `Finding` as plain text), for example
`$result.Findings | Format-Table GpoName, Code, Finding -Wrap`; `$result | Format-List *` shows everything.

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

- `-Quiet` suppresses the console output (the objects are still returned), useful in scripts and scheduled tasks.
- The `NO_COLOR` environment variable disables colors.
- The output goes to the host only and never into the object pipeline, so `$r = New-GPODocumentation` or
  `| Export-Csv` are not affected.
- `Show-GPODocumentationSummary -RunPath <run folder>` shows the summary of an existing run offline (it reads the
  run's CSV files); `Show-GPORunComparison` and `Show-GPOSettingComparison` render stored comparison results.

## Input validation

Parameters are checked before anything is executed, with a clear message:

- `-Domain`, `-Server`, `-DomainName`: DNS or NetBIOS name only. A DN (`DC=corp,DC=local`), URL, `DOMAIN\name`,
  blanks or wildcards are rejected. If `-Domain` is actually a domain controller name, the error tells you to use
  `-Server`.
- `-ServerName`: host name, FQDN or `domain\computer`.
- `-Credential`: needs `DOMAIN\user` or `user@domain` (a plain user name would be a local account) and a password.
- Paths: `-OutputPath` must not be an existing file, `-OutputFilePath` not an existing folder, run folders must
  exist; relative paths are resolved against the current PowerShell location.
- Comparing something with itself (same GPO, same server, same run folder) is refused.

## See also

- [Cross-forest](cross-forest.md): the accepted values of `-Domain`, `-Server` and `-Credential` in context
- [Automation, integrity and housekeeping](automation.md): `-Quiet` in scheduled tasks
- [Reference](reference.md): all commands, including the `Show-*` commands
