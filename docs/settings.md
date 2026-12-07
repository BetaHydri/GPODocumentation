# Registry values and comments

English | [Deutsch](settings.de.md)

[Documentation index](README.md) > Settings

How registry key and value name of administrative templates are documented, and how GPO and setting comments are shown.

## Registry values (key, value name, type, data)

The native GPO report does not contain the registry key and value name of an administrative template. The tool reads
`registry.pol` (`Machine` and `User`) of every GPO from SYSVOL and documents the result in the category
**Registry-Werte** of the GPO page, in `Settings.csv` (`Extension` = `registry.pol`) and in `RegistryValues.csv`
(`Hive`, `Key`, `ValueName`, `Type`, `Data`). With these values a setting can be looked up in tools such as
<https://gpsearch.azurewebsites.net/> (search by registry key or value name). Delete markers (`**del.`,
`**DeleteValues`, `**DeleteKeys`) are shown as such, a GPO folder that cannot be read raises a warning. The values take
part in `Compare-GPO`, `Compare-GroupPolicySettings`, the run comparison and the conflict detection. Skip with
`-SkipRegistryPol`; `Get-GPORegistryPolicy -Path <registry.pol>` reads a single file. On PowerShell 7+ the files of
20 or more GPOs are read in parallel (`-ThrottleLimit`, default 8, also with `-Credential`); Windows PowerShell 5.1 reads
sequentially.

## Comments

The GPO comment (GPMC: *Properties > Comment*) is read and shown as **Kommentar (GPMC)** on the GPO page, as a
column in the index, in `Inventory.csv` (`Description`) and in the comparison (`Compare-GPODocumentation`). Comments
of individual administrative-template settings are read from the GPO report into the `Comment` column of
`Settings.csv` and shown next to the setting; a changed comment counts as a difference in `Compare-GPO`.

## See also

- [Comparing](compare.md): how the values take part in the comparisons
- [Security and hygiene checks](findings.md): setting conflicts use the registry values
- [Performance](performance.md): cost of reading `registry.pol`
- [Manually maintained fields](metadata.md): the GPMC comment as fallback for the purpose
