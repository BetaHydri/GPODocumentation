BeforeAll {
    Import-Module (Join-Path $PSScriptRoot 'GPODocumentation.psd1') -Force

    $script:SampleXml = @'
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>Test GPO</Name>
  <ReadTime>2026-12-07T10:00:00</ReadTime>
  <Computer>
    <Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q1="http://www.microsoft.com/GroupPolicy/Settings/Registry" xsi:type="q1:RegistrySettings">
        <q1:Policy>
          <q1:Name>Turn off X</q1:Name>
          <q1:State>Enabled</q1:State>
          <q1:Explain>long text that must not be part of the value</q1:Explain>
          <q1:Category>Windows Components/Foo</q1:Category>
          <q1:EditText><q1:Name>Path</q1:Name><q1:State>Enabled</q1:State><q1:Value>C:\Temp</q1:Value></q1:EditText>
        </q1:Policy>
      </Extension>
      <Name>Registry</Name>
    </ExtensionData>
    <ExtensionData>
      <Extension xmlns:q2="http://www.microsoft.com/GroupPolicy/Settings/Security" xsi:type="q2:SecuritySettings">
        <q2:Account><q2:Name>MinimumPasswordLength</q2:Name><q2:SettingNumber>14</q2:SettingNumber></q2:Account>
      </Extension>
      <Name>Security</Name>
    </ExtensionData>
  </Computer>
  <User>
    <Enabled>false</Enabled>
    <ExtensionData>
      <Extension xmlns:q3="http://www.microsoft.com/GroupPolicy/Settings/Scripts" xsi:type="q3:Scripts">
        <q3:Script><q3:Command>logon.cmd</q3:Command><q3:Type>Logon</q3:Type></q3:Script>
      </Extension>
      <Name>Scripts</Name>
    </ExtensionData>
  </User>
  <LinksTo><SOMName>Clients</SOMName><SOMPath>f.local/Clients</SOMPath><Enabled>true</Enabled><NoOverride>true</NoOverride></LinksTo>
</GPO>
'@

    function New-TestContainer {
        param($Scope, $Name, $Dn, $Parent, [bool]$Block = $false, $Links = @())
        [pscustomobject]@{
            Scope = $Scope; Name = $Name; DistinguishedName = $Dn; ParentDistinguishedName = $Parent
            BlockInheritance = $Block; Links = @($Links); ReadError = $null
        }
    }
    function New-TestLink {
        param($Id, $Name, $Order, [bool]$Enforced = $false, [bool]$Enabled = $true)
        [pscustomobject]@{ GpoId = $Id; GpoName = $Name; Order = $Order; Enabled = $Enabled; Enforced = $Enforced }
    }
}

Describe 'ConvertFrom-GPLink' {
    It 'numbers links so that the last entry is Link Order 1 and decodes the option bits' {
        $value = '[LDAP://cn={AAAAAAAA-0000-0000-0000-000000000001},cn=policies,cn=system,DC=f,DC=local;0]' +
        '[LDAP://cn={AAAAAAAA-0000-0000-0000-000000000002},cn=policies,cn=system,DC=f,DC=local;3]'
        $links = @(ConvertFrom-GPLink -GPLink $value)
        $links.Count | Should -Be 2
        $links[0].Order | Should -Be 2
        $links[1].Order | Should -Be 1
        $links[1].Enabled | Should -BeFalse
        $links[1].Enforced | Should -BeTrue
        $links[0].GpoId | Should -Be 'aaaaaaaa-0000-0000-0000-000000000001'
    }

    It 'returns nothing for an empty attribute' {
        @(ConvertFrom-GPLink -GPLink '').Count | Should -Be 0
    }
}

Describe 'ConvertFrom-GPOReportXml' {
    It 'extracts extensions, enabled flags and links' {
        $info = ConvertFrom-GPOReportXml -XmlText $script:SampleXml
        $info.ComputerEnabled | Should -BeTrue
        $info.UserEnabled | Should -BeFalse
        $info.ComputerExtensions | Should -Contain 'Security'
        $info.UserExtensions | Should -Contain 'Scripts'
        $info.IsEmpty | Should -BeFalse
        $info.Links[0].Enforced | Should -BeTrue
    }

    It 'keeps the hash stable when only ReadTime and links change' {
        $a = ConvertFrom-GPOReportXml -XmlText $script:SampleXml
        $changed = $script:SampleXml -replace '2026-12-07T10:00:00', '2027-01-01T00:00:00' -replace 'Clients', 'Other'
        $b = ConvertFrom-GPOReportXml -XmlText $changed
        $b.Hash | Should -Be $a.Hash
    }

    It 'changes the hash when a setting changes' {
        $a = ConvertFrom-GPOReportXml -XmlText $script:SampleXml
        $b = ConvertFrom-GPOReportXml -XmlText ($script:SampleXml -replace '<q2:SettingNumber>14', '<q2:SettingNumber>12')
        $b.Hash | Should -Not -Be $a.Hash
    }
}

Describe 'Invoke-AsCredential' {
    BeforeAll {
        $secure = ConvertTo-SecureString 'not-a-real-password' -AsPlainText -Force
        $script:FakeCredential = [pscredential]::new('admin@adminforest.invalid', $secure)
    }

    It 'runs the script block unchanged without a credential' {
        Invoke-AsCredential -ScriptBlock { param($a) "ran $a" } -ArgumentList 'x' | Should -Be 'ran x'
    }

    It 'returns output, passes arguments and keeps the local identity (netonly logon)' {
        $before = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $result = Invoke-AsCredential -Credential $script:FakeCredential -ArgumentList 'y' -ScriptBlock {
            param($a)
            [pscustomobject]@{
                Arg      = $a
                Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
            }
        }
        $result.Arg | Should -Be 'y'
        $result.Identity | Should -Be $before
        [System.Security.Principal.WindowsIdentity]::GetCurrent().Name | Should -Be $before
    }

    It 'reverts the impersonation when the script block throws' {
        $before = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        { Invoke-AsCredential -Credential $script:FakeCredential -ScriptBlock { throw 'boom' } } | Should -Throw 'boom'
        [System.Security.Principal.WindowsIdentity]::GetCurrent().Name | Should -Be $before
    }
}

Describe 'Resolve-GPOTarget' {
    BeforeAll {
        Mock -ModuleName GPODocumentation Get-CimInstance {
            [pscustomobject]@{ PartOfDomain = $true; Domain = 'computer.local'; Name = 'SRV01' }
        }
        Mock -ModuleName GPODocumentation Get-ADDomainController { [pscustomobject]@{ HostName = 'dc1.computer.local' } }
        Mock -ModuleName GPODocumentation Get-ADDomain {
            [pscustomobject]@{
                DNSRoot = 'computer.local'; NetBIOSName = 'COMPUTER'; Forest = 'computer.local'
                DomainSID = [pscustomobject]@{ Value = 'S-1-5-21-1' }
            }
        }
    }

    It 'uses the domain of the computer, not of the logged-on account' {
        $env:USERDNSDOMAIN = 'adminforest.local'
        $target = Resolve-GPOTarget
        $target.Domain | Should -Be 'computer.local'
        $target.Source | Should -Be 'Local computer domain'
        Should -Invoke -ModuleName GPODocumentation Get-ADDomainController -ParameterFilter { $DomainName -eq 'computer.local' }
    }

    It 'validates and uses the supplied credential' {
        $cred = [pscredential]::new('admin@adminforest.local', (ConvertTo-SecureString 'x' -AsPlainText -Force))
        $null = Resolve-GPOTarget -Credential $cred
        Should -Invoke -ModuleName GPODocumentation Get-ADDomain -ParameterFilter { $Credential.UserName -eq 'admin@adminforest.local' }
    }

    It 'throws when the server belongs to another domain than requested' {
        { Resolve-GPOTarget -Domain 'other.local' -Server 'dc1.computer.local' } | Should -Throw '*not to*'
    }

    It 'throws a clear error when the computer is not domain joined' {
        Mock -ModuleName GPODocumentation Get-CimInstance { [pscustomobject]@{ PartOfDomain = $false; Domain = 'WORKGROUP'; Name = 'PC' } }
        { Resolve-GPOTarget } | Should -Throw '*not domain joined*'
    }
}

Describe 'Get-GPOSettingRow' {
    BeforeAll { $script:Rows = @(Get-GPOSettingRow -XmlText $script:SampleXml -Source 'Test GPO') }

    It 'maps settings to the template categories' {
        ($script:Rows | Where-Object { $_.Category -eq 'Administrative Vorlagen' }).Setting |
            Should -Be 'Windows Components/Foo\Turn off X'
        ($script:Rows | Where-Object { $_.Category -eq 'Sicherheitseinstellungen' }).Setting |
            Should -Be 'MinimumPasswordLength'
        ($script:Rows | Where-Object { $_.Scope -eq 'User' }).Category | Should -Be 'Skripts'
    }

    It 'flattens values without the explanation text' {
        $policy = $script:Rows | Where-Object { $_.Category -eq 'Administrative Vorlagen' }
        $policy.Value | Should -Match 'State=Enabled'
        $policy.Value | Should -Match 'C:\\Temp'
        $policy.Value | Should -Not -Match 'long text'
    }
}

Describe 'Compare-GPOSettingRow' {
    It 'reports only-in, different and equal rows' {
        $a = @(
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'same'; Value = '1'; Source = '' }
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'diff'; Value = '1'; Source = '' }
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'onlyA'; Value = '1'; Source = '' }
        )
        $b = @(
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'same'; Value = '1'; Source = '' }
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'diff'; Value = '2'; Source = '' }
            [pscustomobject]@{ Scope = 'Computer'; Category = 'X'; Setting = 'onlyB'; Value = '1'; Source = '' }
        )
        $result = @(Compare-GPOSettingRow -ReferenceRow $a -DifferenceRow $b)
        $result.Count | Should -Be 3
        ($result | Where-Object Setting -eq 'diff').Status | Should -Be 'Different'
        ($result | Where-Object Setting -eq 'onlyA').Status | Should -Be 'OnlyInReference'
        ($result | Where-Object Setting -eq 'onlyB').Status | Should -Be 'OnlyInDifference'
        @(Compare-GPOSettingRow -ReferenceRow $a -DifferenceRow $b -IncludeEqual).Count | Should -Be 4
    }
}

Describe 'Get-GPOEffectiveOrder' {
    BeforeAll {
        $domainDn = 'DC=f,DC=local'
        $ouDn = 'OU=Clients,DC=f,DC=local'
        $subDn = 'OU=Laptops,OU=Clients,DC=f,DC=local'
        $containers = @(
            New-TestContainer Domain 'f.local' $domainDn $null -Links @(
                New-TestLink 'dom1' 'Default Domain Policy' 1
                New-TestLink 'dom2' 'Domain Enforced' 2 -Enforced $true
            )
            New-TestContainer OU Clients $ouDn $domainDn -Links @(
                New-TestLink 'ou1' 'Edge' 1
                New-TestLink 'ou2' 'BitLocker' 2
                New-TestLink 'ou3' 'Disabled' 3 -Enabled $false
            )
            New-TestContainer OU Laptops $subDn $ouDn -Block $true -Links @(New-TestLink 'sub1' 'Power' 1)
        )
        $script:Effective = @(Get-GPOEffectiveOrder -Container $containers)
    }

    It 'orders enforced first, then closest container and Link Order' {
        $rows = @($script:Effective | Where-Object Target -eq 'OU=Clients,DC=f,DC=local' | Sort-Object Precedence)
        $rows.GpoName | Should -Be @('Domain Enforced', 'Edge', 'BitLocker', 'Default Domain Policy')
    }

    It 'lets Block Inheritance stop non-enforced parents but not enforced ones' {
        $rows = @($script:Effective | Where-Object Target -eq 'OU=Laptops,OU=Clients,DC=f,DC=local' | Sort-Object Precedence)
        $rows.GpoName | Should -Be @('Domain Enforced', 'Power')
    }

    It 'ignores disabled links' {
        $script:Effective.GpoName | Should -Not -Contain 'Disabled'
    }
}

Describe 'Compare-GPOSnapshot' {
    BeforeAll {
        $script:Old = [pscustomobject]@{
            Gpos   = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'A'; Status = 'AllSettingsEnabled'; WmiFilter = $null; VersionAD = '1/1'; Hash = 'h1' })
            Links  = @([pscustomobject]@{ GpoId = 'g1'; GpoName = 'A'; Target = 'OU=X'; Order = 1; Enabled = $true; Enforced = $false })
            Blocks = @([pscustomobject]@{ Target = 'OU=X'; Blocked = $false })
        }
    }

    It 'returns an Initial record without a previous snapshot' {
        $changes = @(Compare-GPOSnapshot -Previous $null -Current $script:Old)
        $changes.Type | Should -Be 'Initial'
    }

    It 'detects settings, link and inheritance changes' {
        $new = [pscustomobject]@{
            Gpos   = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'A'; Status = 'AllSettingsEnabled'; WmiFilter = $null; VersionAD = '2/1'; Hash = 'h2' })
            Links  = @([pscustomobject]@{ GpoId = 'g1'; GpoName = 'A'; Target = 'OU=X'; Order = 2; Enabled = $true; Enforced = $true })
            Blocks = @([pscustomobject]@{ Target = 'OU=X'; Blocked = $true })
        }
        $types = @(Compare-GPOSnapshot -Previous $script:Old -Current $new).Type
        $types | Should -Contain 'SettingsChanged'
        $types | Should -Contain 'LinkChanged'
        $types | Should -Contain 'InheritanceChanged'
    }

    It 'detects added and removed GPOs' {
        $new = [pscustomobject]@{
            Gpos   = @([pscustomobject]@{ Id = 'g2'; DisplayName = 'B'; Status = 'AllSettingsEnabled'; WmiFilter = $null; VersionAD = '1/1'; Hash = 'h' })
            Links  = @()
            Blocks = @()
        }
        $types = @(Compare-GPOSnapshot -Previous $script:Old -Current $new).Type
        $types | Should -Contain 'GpoAdded'
        $types | Should -Contain 'GpoRemoved'
        $types | Should -Contain 'LinkRemoved'
    }
}

Describe 'HTML rendering' {
    It 'renders the documentation template sections and escapes values' {
        $gpo = [pscustomobject]@{
            Id = '11111111-2222-3333-4444-555555555555'; DisplayName = 'Evil <b>GPO</b>'; Description = 'desc'
            Status = 'AllSettingsEnabled'; CreationTime = Get-Date; ModificationTime = Get-Date; Owner = 'F\Admins'
            WmiFilterName = $null; ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 0; UserVersionSysvol = 0
            SecurityFiltering = @('Authenticated Users')
        }
        $info = ConvertFrom-GPOReportXml -XmlText $script:SampleXml
        $info | Add-Member -NotePropertyName Settings -NotePropertyValue @(Get-GPOSettingRow -XmlText $script:SampleXml) -Force
        $info | Add-Member -NotePropertyName Error -NotePropertyValue $null -Force

        $html = New-GPODocumentPage -Gpo $gpo -DomainName 'f.local' -ReportInfo $info -LinkRow @() -Metadata $null
        foreach ($heading in 'Allgemeine Informationen', 'Konfiguration', 'Zweck der Richtlinie', 'Test und Freigabe',
            'Wiederherstellung / Rollback', 'Sicherheitseinstellungen', 'Ordnerumleitung', 'Softwareinstallation') {
            $html | Should -Match ([regex]::Escape($heading))
        }
        $html | Should -Not -Match '<b>GPO</b>'
        $html | Should -Match 'Evil &lt;b&gt;GPO&lt;/b&gt;'
    }

    It 'renders the comparison page' {
        $rows = @([pscustomobject]@{ Status = 'Different'; Scope = 'Computer'; Category = 'X'; Setting = 's'; Source = ''; ReferenceValue = '1'; DifferenceValue = '2' })
        New-GPOComparePage -ReferenceLabel 'A' -DifferenceLabel 'B' -Result $rows | Should -Match 'Unterschiedlich'
    }

    It 'renders the index with inventory, link order and change log' {
        $gpo = [pscustomobject]@{
            Id = 'g1'; DisplayName = 'Edge'; Status = 'AllSettingsEnabled'; WmiFilterName = $null
            Owner = 'F\Admins'; ModificationTime = Get-Date
        }
        $container = @(
            New-TestContainer Domain 'f.local' 'DC=f,DC=local' $null
            New-TestContainer OU Clients 'OU=Clients,DC=f,DC=local' 'DC=f,DC=local' -Block $true -Links @(New-TestLink 'g1' 'Edge' 1)
        )
        $effective = @(Get-GPOEffectiveOrder -Container $container)
        $change = @(Compare-GPOSnapshot -Previous $null -Current ([pscustomobject]@{ Gpos = @($gpo) }))
        $html = New-GPOIndexPage -DomainName 'f.local' -Inventory @($gpo) -Container $container -EffectiveOrder $effective `
            -ChangeLog $change -PageById @{ g1 = 'GPOs/Edge_g1.html' } -FindingCountById @{ g1 = 0 }
        $html | Should -Match 'GPOs/Edge_g1.html'
        $html | Should -Match 'Vererbung blockiert'
        $html | Should -Match 'Effektive Reihenfolge'
        $html | Should -Match 'Dokumentation erstellt'
        $html.IndexOf('Domain: f.local') | Should -BeGreaterOrEqual 0
        $html.IndexOf('OU: Clients') | Should -BeGreaterThan $html.IndexOf('Domain: f.local')
    }
}
