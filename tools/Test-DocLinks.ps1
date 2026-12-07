#Requires -Version 5.1
<#
.SYNOPSIS
    Checks the Markdown documentation: relative links resolve, every English document has a German twin.
.DESCRIPTION
    Looks at README.md, README.de.md and docs\*.md. Links to http(s) and pure #anchors are ignored. Ends the process
    with exit code 1 when a problem is found (used by the GitHub Actions workflow).
.EXAMPLE
    pwsh -NoProfile -File .\tools\Test-DocLinks.ps1
#>
[CmdletBinding()]
param()

$repository = Split-Path -Path $PSScriptRoot -Parent
$problems = [System.Collections.Generic.List[string]]::new()

$files = @(Get-Item -LiteralPath (Join-Path $repository 'README.md'), (Join-Path $repository 'README.de.md')) +
@(Get-ChildItem -LiteralPath (Join-Path $repository 'docs') -Filter '*.md')
foreach ($file in $files) {
    $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
    foreach ($match in [regex]::Matches($text, '\]\((?!https?:|#|mailto:)([^)#\s]+)')) {
        $target = $match.Groups[1].Value
        $path = Join-Path $file.DirectoryName ($target -replace '/', [System.IO.Path]::DirectorySeparatorChar)
        if (-not (Test-Path -LiteralPath $path)) { $problems.Add("$($file.Name): broken link '$target'") }
    }
}

foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $repository 'docs') -Filter '*.md')) {
    $isGerman = $file.Name -like '*.de.md'
    $twin = if ($isGerman) { $file.Name -replace '\.de\.md$', '.md' } else { $file.Name -replace '\.md$', '.de.md' }
    if (-not (Test-Path -LiteralPath (Join-Path $file.DirectoryName $twin))) { $problems.Add("$($file.Name): the twin '$twin' is missing") }
}

if ($problems.Count -gt 0) {
    $problems | ForEach-Object { Write-Host "PROBLEM: $_" }
    exit 1
}
'Documentation OK: {0} files, all relative links resolve, every document has its German/English twin.' -f $files.Count
