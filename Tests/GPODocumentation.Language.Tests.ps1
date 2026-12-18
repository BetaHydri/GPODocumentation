BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $script:Root = Split-Path -Path $PSScriptRoot -Parent
    $script:Module = Import-GPODocumentationForTest -Root $script:Root
    $script:SetLanguage = { param($language) & $script:Module { param($value) $script:ReportLanguage = $value } $language }

    $script:Gpo = [pscustomobject]@{
        Id = '11111111-2222-3333-4444-555555555555'; DisplayName = 'Edge'; Description = ''
        Status = 'ComputerSettingsDisabled'; CreationTime = Get-Date; ModificationTime = Get-Date; Owner = 'F\Admins'
        WmiFilterName = $null; ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 0; UserVersionSysvol = 0
        SecurityFiltering = @('Authenticated Users')
    }
    $script:Info = [pscustomobject]@{
        Error = $null; ComputerEnabled = $true; UserEnabled = $false; IsEmpty = $false
        Settings = @(
            [pscustomobject]@{ Scope = 'Computer'; Category = 'Sicherheitseinstellungen'; Setting = 'MinimumPasswordLength'; Value = '14'; Comment = '' }
            [pscustomobject]@{ Scope = 'Computer'; Category = 'Registry-Werte'; Setting = 'k'; Value = 'v'; Comment = ''; RegHive = 'HKLM'; RegKey = 'Software\X'; RegValueName = 'a'; RegType = 'REG_DWORD'; RegData = '1' }
        )
    }
}

AfterAll {
    & $script:SetLanguage 'de'
    Remove-GPODocumentationTestFunction
}

Describe 'Report texts' {
    It 'has the same keys in German and English and nothing is missing for the keys the code reads' {
        $text = & $script:Module { $script:GpoText }
        @($text.en.Keys | Where-Object { $_ -notin $text.de.Keys }) | Should -BeNullOrEmpty
        @($text.de.Keys | Where-Object { $_ -notin $text.en.Keys }) | Should -BeNullOrEmpty
        foreach ($nested in 'ChangeType', 'GpoStatus', 'Category', 'Action') {
            @($text.en[$nested].Keys | Sort-Object) | Should -Be @($text.de[$nested].Keys | Sort-Object)
        }
        $source = Get-Content -LiteralPath (Join-Path $script:Root 'GPODocumentation.psm1') -Raw
        $used = @([regex]::Matches($source, '\$gt\.(\w+)|\(Get-GPOText\)\.(\w+)') | ForEach-Object { if ($_.Groups[1].Success) { $_.Groups[1].Value } else { $_.Groups[2].Value } } | Sort-Object -Unique)
        $used.Count | Should -BeGreaterThan 100
        @($used | Where-Object { $_ -notin $text.de.Keys }) | Should -BeNullOrEmpty -Because 'every text key that the code reads must exist'
        @($text.de.Keys | Where-Object { $_ -notin $used -and $_ -notin 'HtmlLang' }) | Should -BeNullOrEmpty -Because 'every text key must be used'
    }

    It 'translates every text (apart from words that are the same in both languages)' {
        $text = & $script:Module { $script:GpoText }
        $same = @($text.de.Keys | Where-Object { $text.de[$_] -is [string] -and $text.de[$_] -ceq $text.en[$_] })
        @($same | Where-Object { $_ -notin 'LblStatus', 'ColStatus', 'LblGpoId', 'RunInfoForest', 'RunInfoDc', 'ColCode', 'ColGpo', 'CardGpos', 'H2Gpos', 'ColHive', 'ColLinks', 'ColOwner', 'ColFilter', 'ScopeComputerShort', 'ColDetails', 'ColComment', 'LblTester', 'FilterLabel' }) | Should -BeNullOrEmpty
    }
}

Describe 'Pages in English' {
    BeforeAll { & $script:SetLanguage 'en' }
    AfterAll { & $script:SetLanguage 'de' }

    It 'renders the GPO page in English, including the category names' {
        $html = New-GPODocumentPage -Gpo $script:Gpo -DomainName 'f.local' -ReportInfo $script:Info -LinkRow @() -Metadata $null
        $html | Should -Match '<html lang="en">'
        foreach ($text in 'GPO documentation: Edge', 'General information', 'Purpose of the policy', 'Test and approval', 'Recovery / rollback', 'Security settings', 'Registry values',
            'Enabled \(computer configuration disabled\)', 'not maintained \(GPOMetadata.csv: Zweck\)', 'no comment maintained', 'Not linked\.', 'hits', 'Disable the GPO completely') {
            $html | Should -Match $text
        }
        foreach ($text in 'Allgemeine Informationen', 'Konfiguration', 'Zweck der Richtlinie', 'Sicherheitseinstellungen', 'Registry-Werte', 'nicht gepflegt', 'Treffer', 'komplett deaktivieren') {
            $html | Should -Not -Match $text
        }
    }

    It 'renders the index, the conflicts and the delegations in English' {
        $gpo = [pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Status = 'AllSettingsEnabled'; WmiFilterName = $null; Owner = 'F\Admins'; ModificationTime = Get-Date }
        $container = @([pscustomobject]@{
                Scope = 'OU'; Name = 'Clients'; DistinguishedName = 'OU=Clients,DC=f,DC=local'; ParentDistinguishedName = 'DC=f,DC=local'; BlockInheritance = $true
                Links = @([pscustomobject]@{ GpoId = 'g1'; GpoName = 'Edge'; Order = 1; Enabled = $true; Enforced = $false }); ReadError = $null
            })
        $conflict = @(
            [pscustomobject]@{ GpoPair = 'A <> B'; Scope = 'Computer'; Category = 'X'; Setting = 's1'; WinnerGpo = 'A'; WinnerValue = '1'; OverriddenGpo = 'B'; OverriddenValue = '2'; TargetCount = 1; Targets = 'OU=1' }
            [pscustomobject]@{ GpoPair = 'A <> B'; Scope = 'Computer'; Category = 'X'; Setting = 's2'; WinnerGpo = 'A'; WinnerValue = '1'; OverriddenGpo = 'B'; OverriddenValue = '2'; TargetCount = 1; Targets = 'OU=1' }
        )
        $delegation = @([pscustomobject]@{ Identity = 'ADMIN\Ops'; Origin = 'OtherDomain'; Sid = 'S-1-5-21-1-2-3-4'; GpoCount = 3; GpoTotal = 4; Widespread = $true; Gpos = 'A; B; C' })
        $change = @(Compare-GPOSnapshot -Previous $null -Current ([pscustomobject]@{ Gpos = @($gpo) }))
        $html = New-GPOIndexPage -DomainName 'f.local' -Inventory @($gpo) -Container $container -EffectiveOrder @(Get-GPOEffectiveOrder -Container $container) `
            -ChangeLog $change -PageById @{ g1 = 'GPOs/Edge_g1.html' } -FindingCountById @{ g1 = 0 } -Conflict $conflict -Delegation $delegation
        $html | Should -Match '<html lang="en">'
        foreach ($text in 'GPO inventory', 'Inheritance blocked', 'Effective order \(1 = wins\)', 'Documentation created', 'Setting conflicts \(2\)', 'Which GPOs conflict\?', 'other domain', '3 of 4', 'Delegated edit permissions \(1\)', 'Links and order per domain') {
            $html | Should -Match $text
        }
        foreach ($text in 'Welche GPOs', 'Vererbung blockiert', 'Erstellt am', 'Delegierte', 'andere Dom') { $html | Should -Not -Match $text }
    }

    It 'writes the findings in English' {
        $codes = @{
            Unlinked = 'not linked to any domain'
        }
        $finding = @(Get-GPOFinding -Gpo $script:Gpo -LinkRow @() -ReportInfo $null -RequireComment)
        ($finding | Where-Object Code -eq 'Unlinked').Text | Should -Match $codes.Unlinked
        ($finding | Where-Object Code -eq 'NoComment').Text | Should -Match 'No comment is maintained'
        ($finding | Where-Object Code -eq 'NoComment').Text | Should -Not -Match 'Kommentar'
    }

    It 'renders the GPO comparison and the run comparison in English' {
        $rows = @([pscustomobject]@{ Status = 'Different'; Scope = 'Computer'; Category = 'X'; Setting = 's'; Source = ''; ReferenceValue = '1'; DifferenceValue = '2' })
        $html = New-GPOComparePage -ReferenceLabel 'A' -DifferenceLabel 'B' -Result $rows
        $html | Should -Match 'GPO comparison'
        $html | Should -Match '>Different<'
        $html | Should -Match 'Computer configuration - X'
        $run = [pscustomobject]@{ Domain = 'f.local'; Label = 'run1'; Time = [datetime]'2026-12-01 10:00' }
        $page = New-GPORunComparePage -Reference $run -Difference $run -Result @()
        $page | Should -Match 'Comparison of two GPO documentations'
        $page | Should -Match 'No changes between the two states\.'
        $page | Should -Match '2026-12-01 10:00'
    }

    It 'labels the change log and the run changes in English' {
        $change = [pscustomobject]@{ Date = '2026-12-01 10:00'; Type = 'LinkAdded'; GpoId = 'g'; GpoName = 'Edge'; Target = 'OU=X'; Detail = 'Order 1'; RecordedBy = 'me'; ChangedAt = ''; ChangedOnDc = ''; ChangedBy = '' }
        (Format-ChangeRow -Change $change)[1] | Should -Be 'Link added'
        $trustee = @(Get-GPOEditorTrustee -Permission @([pscustomobject]@{ Sid = 'S-1-5-21-1-2-3-1100'; Name = ''; Denied = $false; Permission = 'GpoEdit' }))
        $trustee[0].Identity | Should -Be 'S-1-5-21-1-2-3-1100 (unresolvable)'
    }
}

Describe 'Change detection between runs' {
    BeforeAll {
        $script:Root = Join-Path $TestDrive 'customer.local'
        foreach ($stamp in '20261201-100000', '20261208-100000') {
            $later = $stamp -eq '20261208-100000'
            $run = Join-Path $script:Root $stamp
            $null = New-Item -ItemType Directory -Path $run -Force
            Write-CsvFile -Path (Join-Path $run 'Inventory.csv') -InputObject @(
                [pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Description = ''; Status = $(if ($later) { 'AllSettingsDisabled' } else { 'AllSettingsEnabled' }); Owner = 'o'; WmiFilterName = $(if ($later) { 'Win11' } else { '' }); SecurityFiltering = 'Authenticated Users' }
                if ($later) { [pscustomobject]@{ Id = 'g2'; DisplayName = 'New'; Description = ''; Status = 'AllSettingsEnabled'; Owner = 'o'; WmiFilterName = ''; SecurityFiltering = 'Authenticated Users' } }
            )
            Write-CsvFile -Path (Join-Path $run 'Links.csv') -InputObject @([pscustomobject]@{ Scope = 'OU'; TargetName = 'A'; Target = 'OU=A,DC=f,DC=local'; InheritanceBlocked = 'False'; Order = $(if ($later) { '2' } else { '1' }); GpoId = 'g1'; GpoName = 'Edge'; Enabled = 'True'; Enforced = $(if ($later) { 'True' } else { 'False' }) })
            Write-CsvFile -Path (Join-Path $run 'Settings.csv') -InputObject @([pscustomobject]@{ GpoId = 'g1'; GpoName = 'Edge'; Scope = 'Computer'; Category = 'Administrative Vorlagen'; Extension = 'Registry'; Setting = 's'; Value = $(if ($later) { 'B' } else { 'A' }) })
        }
        # The summary of an added or removed GPO ("Status, n Einstellungen" / "Status, n settings") is display text; compare its status only.
        $script:Key = { param($row) '{0}|{1}|{2}|{3}|{4}|{5}' -f $row.Area, $row.Change, $row.GpoName, $row.Target, (($row.OldValue -replace ', \d+ .*$', '')), (($row.NewValue -replace ', \d+ .*$', '')) }
    }

    It 'finds the same changes whether the comparison is written in German or in English' {
        $de = @(Compare-GPODocumentation -DomainPath $script:Root -Quiet)
        $en = @(Compare-GPODocumentation -DomainPath $script:Root -Quiet -Language en)
        $de.Count | Should -BeGreaterThan 5
        $en.Count | Should -Be $de.Count
        @($en | ForEach-Object { & $script:Key $_ } | Sort-Object) | Should -Be @($de | ForEach-Object { & $script:Key $_ } | Sort-Object) -Because 'a run documented in one language must compare cleanly with a run of the other'
        @($de | Where-Object { $_.Area -eq 'Setting' }).Count | Should -Be 1
        @($de | Where-Object { $_.Area -eq 'GPO' -and $_.Change -eq 'Added' }).GpoName | Should -Be 'New'
    }

    It 'does not let the language change the snapshot comparison or the stored change records' {
        $old = [pscustomobject]@{
            Gpos = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Status = 'AllSettingsEnabled'; WmiFilter = ''; VersionAD = '1/1'; Hash = 'a' })
            Links = @(); Blocks = @()
        }
        $new = [pscustomobject]@{
            Gpos = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Status = 'AllSettingsDisabled'; WmiFilter = 'Win11'; VersionAD = '2/1'; Hash = 'b' })
            Links = @(); Blocks = @()
        }
        $date = [datetime]'2026-12-08 10:00'
        $texts = foreach ($language in 'de', 'en') {
            & $script:SetLanguage $language
            try { @(Compare-GPOSnapshot -Previous $old -Current $new -Date $date | ForEach-Object { '{0}|{1}|{2}' -f $_.Type, $_.Target, $_.Detail }) -join ';' } finally { & $script:SetLanguage 'de' }
        }
        $texts[0] | Should -Be $texts[1]
        $texts[0] | Should -Match 'StatusChanged\|\|AllSettingsEnabled -> AllSettingsDisabled'
    }

    It 'keeps the setting values of the run in one form, so a run in the other language does not show as changed' {
        $lines = @('Setting/State=Enabled', 'Item@action=U', 'Item@disabled=1')
        $forms = foreach ($language in 'de', 'en') {
            & $script:SetLanguage $language
            try { @(ConvertTo-GPOSettingDetail -Line $lines | ForEach-Object { '{0}={1}' -f $_.Key, $_.Value }) -join ';' } finally { & $script:SetLanguage 'de' }
        }
        $forms[0] | Should -Not -Be $forms[1] -Because 'this display text is only built while a page is written and never stored'
        $stored = & $script:Module {
            foreach ($name in 'Get-GPOSettingRow', 'Get-GPORegistrySettingRow', 'Get-GPOSettingCategory', 'New-GPOSnapshot', 'Compare-GPOSnapshot', 'Compare-GPOSettingRow', 'Get-GPOInventory', 'Get-GPOLinkRow', 'ConvertTo-GPOLinkRow') {
                $command = Get-Command $name -ErrorAction SilentlyContinue
                if ($command -and $command.ScriptBlock.ToString() -match 'Get-GPOText|ReportLanguage') { $name }
            }
        }
        @($stored) | Should -BeNullOrEmpty -Because 'the functions that build the stored data (Settings.csv, snapshot, links) have to stay language neutral'
    }
}

Describe 'Language parameters' {
    It 'offers -Language on the documentation and comparison commands' -ForEach @(
        @{ Name = 'New-GPODocumentation' }, @{ Name = 'Compare-GPODocumentation' }, @{ Name = 'Compare-GPO' }
        @{ Name = 'Compare-GPOReportFile' }, @{ Name = 'Compare-GroupPolicySettings' }, @{ Name = 'Invoke-GPOSecurityBenchmark' }
    ) {
        $parameter = (Get-Command $Name).Parameters['Language']
        $parameter | Should -Not -BeNullOrEmpty
        @($parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues }) | Should -Be @('de', 'en')
    }

    It 'keeps the language of the module after a comparison with -Language en' {
        $root = Join-Path $TestDrive 'runs'
        foreach ($stamp in '20261201-100000', '20261202-100000') {
            $run = Join-Path $root $stamp
            $null = New-Item -ItemType Directory -Path $run -Force
            Write-CsvFile -Path (Join-Path $run 'Inventory.csv') -InputObject @([pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Description = ''; Status = 'AllSettingsEnabled'; Owner = 'o'; WmiFilterName = ''; SecurityFiltering = 'Authenticated Users' })
            Write-CsvFile -Path (Join-Path $run 'Links.csv') -InputObject @([pscustomobject]@{ Scope = 'OU'; TargetName = 'A'; Target = 'OU=A,DC=f,DC=local'; InheritanceBlocked = 'False'; Order = '1'; GpoId = 'g1'; GpoName = 'Edge'; Enabled = 'True'; Enforced = 'False' })
            Write-CsvFile -Path (Join-Path $run 'Settings.csv') -InputObject @([pscustomobject]@{ GpoId = 'g1'; GpoName = 'Edge'; Scope = 'Computer'; Category = 'Administrative Vorlagen'; Extension = 'Registry'; Setting = 's'; Value = $(if ($stamp -eq '20261202-100000') { '2' } else { '1' }) })
        }
        $out = Join-Path $TestDrive 'cmp'
        $result = @(Compare-GPODocumentation -DomainPath $root -OutputPath $out -Language en -Quiet)
        $result.Count | Should -BeGreaterThan 0
        $html = Get-Content -LiteralPath (Get-ChildItem -LiteralPath $out -Filter '*.html').FullName -Raw
        $html | Should -Match '<html lang="en">'
        $html | Should -Match 'Comparison of two GPO documentations'
        $html | Should -Not -Match 'Vergleich'
        (& $script:Module { $script:ReportLanguage }) | Should -Be 'de'
    }
}
