<#
.SYNOPSIS
    Writes the CHANGELOG section of one version as Markdown, for the notes of a GitHub release.
.DESCRIPTION
    Reads CHANGELOG.md, returns the text between the heading of the version ("## [1.18.0] - date") and the next version heading.
    With -Tag the relative links of the section (docs/..., Examples/...) become absolute links to that tag in the repository, because
    relative links do not work in the text of a release.
.PARAMETER Version
    Version without the leading v, for example 1.18.0.
.PARAMETER Tag
    Git tag of the release, for example v1.18.0. Makes the relative links absolute.
.PARAMETER Repository
    owner/name of the repository for the absolute links (default: $env:GITHUB_REPOSITORY or BetaHydri/GPODocumentation).
.PARAMETER ChangelogPath
    Path of the changelog (default: CHANGELOG.md of the repository).
.EXAMPLE
    .\tools\Get-ChangelogSection.ps1 -Version 1.18.0 -Tag v1.18.0
#>
[CmdletBinding()]
[OutputType([string])]
param(
    [string]$Version,
    [string]$Tag,
    [string]$Repository = $(if ($env:GITHUB_REPOSITORY) { $env:GITHUB_REPOSITORY } else { 'BetaHydri/GPODocumentation' }),
    [string]$ChangelogPath = (Join-Path $PSScriptRoot '..\CHANGELOG.md')
)

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Version '$Version' is not a version like 1.18.0." }
if (-not (Test-Path -LiteralPath $ChangelogPath)) { throw "The changelog '$ChangelogPath' does not exist." }
$line = @(Get-Content -LiteralPath $ChangelogPath -Encoding UTF8)
$start = -1
for ($index = 0; $index -lt $line.Count; $index++) {
    if ($line[$index] -match ('^## \[{0}\]' -f [regex]::Escape($Version))) { $start = $index + 1; break }
}
if ($start -lt 0) { throw "Version $Version is not in the changelog." }
$end = $line.Count
for ($index = $start; $index -lt $line.Count; $index++) {
    if ($line[$index] -match '^## \[') { $end = $index; break }
}
$text = (@($line[$start..($end - 1)]) -join "`n").Trim()
if ($Tag) {
    $base = 'https://github.com/{0}/blob/{1}/' -f $Repository, $Tag
    $text = [regex]::Replace($text, '\]\((?!https?://|#|mailto:)([^)\s]+)\)', [System.Text.RegularExpressions.MatchEvaluator]{ param($m) '](' + $base + $m.Groups[1].Value + ')' })
}
$text
