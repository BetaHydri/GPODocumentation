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

Describe 'Get-GPOFinding (empty GPOs)' {
    BeforeAll {
        $script:Gpo = [pscustomobject]@{
            Id = 'g1'; DisplayName = 'X'; Status = 'AllSettingsEnabled'
            ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 1; UserVersionSysvol = 1
            SecurityFiltering = @('Authenticated Users')
        }
        $script:Active = @([pscustomobject]@{ Enabled = $true })
        $script:Disabled = @([pscustomobject]@{ Enabled = $false })
        $script:EmptyInfo = [pscustomobject]@{ IsEmpty = $true; Settings = @(); Error = $null }
        $script:FilledInfo = [pscustomobject]@{ IsEmpty = $false; Settings = @([pscustomobject]@{ Scope = 'Computer' }); Error = $null }
    }

    It 'flags a linked empty GPO as EmptyLinked' {
        @(Get-GPOFinding -Gpo $script:Gpo -LinkRow $script:Active -ReportInfo $script:EmptyInfo).Code |
            Should -Contain 'EmptyLinked'
    }

    It 'flags an unlinked or only disabled-linked empty GPO as Empty, not EmptyLinked' {
        $codes = @(Get-GPOFinding -Gpo $script:Gpo -LinkRow $script:Disabled -ReportInfo $script:EmptyInfo).Code
        $codes | Should -Contain 'Empty'
        $codes | Should -Not -Contain 'EmptyLinked'
        @(Get-GPOFinding -Gpo $script:Gpo -LinkRow @() -ReportInfo $script:EmptyInfo).Code | Should -Contain 'Empty'
    }

    It 'treats an extension without any parsed setting as empty' {
        $info = [pscustomobject]@{ IsEmpty = $false; Settings = @(); Error = $null }
        @(Get-GPOFinding -Gpo $script:Gpo -LinkRow $script:Active -ReportInfo $info).Code | Should -Contain 'EmptyLinked'
    }

    It 'reports nothing for a filled GPO and never calls an unreadable report empty' {
        @(Get-GPOFinding -Gpo $script:Gpo -LinkRow $script:Active -ReportInfo $script:FilledInfo).Count | Should -Be 0
        $failed = [pscustomobject]@{ IsEmpty = $null; Settings = @(); Error = 'boom' }
        $codes = @(Get-GPOFinding -Gpo $script:Gpo -LinkRow $script:Active -ReportInfo $failed).Code
        $codes | Should -Contain 'ReportFailed'
        $codes | Should -Not -Contain 'EmptyLinked'
    }
}

Describe 'Get-AppliedGroupPolicies' {
    BeforeAll {
        # Stub with the real parameter set (no -Domain), so a call with an invalid parameter fails like in production.
        function global:Get-GPResultantSetOfPolicy {
            param([string]$Computer, [string]$User, [Parameter(Mandatory)][string]$ReportType, [Parameter(Mandatory)][string]$Path)
        }
        Mock -ModuleName GPODocumentation Import-Module { }
        Mock -ModuleName GPODocumentation Get-GPResultantSetOfPolicy {
            $xml = '<Rsop><ComputerResults>' +
            '<GPO><Name>Allowed</Name><Path><Identifier>{AAAAAAAA-0000-0000-0000-000000000001}</Identifier></Path><FilterAllowed>true</FilterAllowed><AccessDenied>false</AccessDenied></GPO>' +
            '<GPO><Name>Denied</Name><Path><Identifier>{BBBBBBBB-0000-0000-0000-000000000002}</Identifier></Path><FilterAllowed>false</FilterAllowed><AccessDenied>false</AccessDenied></GPO>' +
            '</ComputerResults></Rsop>'
            Set-Content -LiteralPath $Path -Value $xml -Encoding Unicode
        }
    }

    It 'qualifies a host name with the domain and returns only GPOs that really apply' {
        $result = @(Get-AppliedGroupPolicies -ServerName 'SRV01' -DomainName 'forest2.net')
        $result.Count | Should -Be 1
        $result[0].GPOName | Should -Be 'Allowed'
        $result[0].GPOID | Should -Be 'aaaaaaaa-0000-0000-0000-000000000001'
        Should -Invoke -ModuleName GPODocumentation Get-GPResultantSetOfPolicy -ParameterFilter { $Computer -eq 'forest2.net\SRV01' }
    }

    It 'passes an FQDN unchanged and works without a domain name' {
        $null = Get-AppliedGroupPolicies -ServerName 'srv01.forest2.net' -DomainName 'forest2.net'
        $null = Get-AppliedGroupPolicies -ServerName 'SRV02'
        Should -Invoke -ModuleName GPODocumentation Get-GPResultantSetOfPolicy -ParameterFilter { $Computer -eq 'srv01.forest2.net' }
        Should -Invoke -ModuleName GPODocumentation Get-GPResultantSetOfPolicy -ParameterFilter { $Computer -eq 'SRV02' }
    }

    It 'stops with a clear error when RSoP fails instead of continuing' {
        Mock -ModuleName GPODocumentation Get-GPResultantSetOfPolicy { throw 'RPC server unavailable' }
        { Get-AppliedGroupPolicies -ServerName 'SRV01' } | Should -Throw '*could not be read*RPC server unavailable*'
    }
}

Describe 'Get-EmptyGPO' {
    BeforeAll {
        # The GroupPolicy module is not installed on build machines, so a global stub makes the command mockable.
        function global:Get-GPOReport { param($Guid, $ReportType, $Domain, $Server, $ErrorAction) }
        Mock -ModuleName GPODocumentation Get-GPOInventory {
            foreach ($row in @(@('e1', 'Empty linked'), @('e2', 'Empty unlinked'), @('f1', 'Filled linked'), @('b1', 'Broken linked'))) {
                [pscustomobject]@{ Id = $row[0]; DisplayName = $row[1]; Status = 'AllSettingsEnabled'; ModificationTime = Get-Date }
            }
        }
        Mock -ModuleName GPODocumentation Get-GPOContainerInventory {
            [pscustomobject]@{
                Scope = 'OU'; Name = 'Clients'; DistinguishedName = 'OU=Clients,DC=f,DC=local'
                ParentDistinguishedName = 'DC=f,DC=local'; BlockInheritance = $false; ReadError = $null
                Links = @(
                    [pscustomobject]@{ Order = 1; GpoId = 'e1'; GpoName = 'Empty linked'; Enabled = $true; Enforced = $false }
                    [pscustomobject]@{ Order = 2; GpoId = 'f1'; GpoName = 'Filled linked'; Enabled = $true; Enforced = $false }
                    [pscustomobject]@{ Order = 3; GpoId = 'b1'; GpoName = 'Broken linked'; Enabled = $true; Enforced = $false }
                )
            }
        }
        Mock -ModuleName GPODocumentation Get-GPOSiteContainerInventory { }
        Mock -ModuleName GPODocumentation Get-GPOReport {
            $ns = 'xmlns="http://www.microsoft.com/GroupPolicy/Settings"'
            switch ($Guid) {
                'b1' { throw 'access denied' }
                'f1' {
                    "<GPO $ns><Computer><Enabled>true</Enabled><ExtensionData><Extension xmlns:q1=""http://www.microsoft.com/GroupPolicy/Settings/Registry""><q1:Policy><q1:Name>P</q1:Name><q1:State>Enabled</q1:State></q1:Policy></Extension><Name>Registry</Name></ExtensionData></Computer><User><Enabled>true</Enabled></User></GPO>"
                }
                default { "<GPO $ns><Computer><Enabled>true</Enabled></Computer><User><Enabled>true</Enabled></User></GPO>" }
            }
        }
    }

    It 'returns empty and unreadable GPOs, but not GPOs with settings' {
        $result = @(InModuleScope GPODocumentation { Invoke-EmptyGPOCore -Domain 'f.local' -Server 'dc1' -WarningAction SilentlyContinue })
        $result.GpoName | Should -Contain 'Empty linked'
        $result.GpoName | Should -Contain 'Empty unlinked'
        $result.GpoName | Should -Contain 'Broken linked'
        $result.GpoName | Should -Not -Contain 'Filled linked'
        ($result | Where-Object GpoName -eq 'Empty linked').ActivelyLinked | Should -BeTrue
        ($result | Where-Object GpoName -eq 'Empty linked').LinkedTo | Should -Be 'OU=Clients,DC=f,DC=local'
        ($result | Where-Object GpoName -eq 'Empty unlinked').ActivelyLinked | Should -BeFalse
    }

    It 'never reports an unreadable GPO as empty' {
        $result = @(InModuleScope GPODocumentation { Invoke-EmptyGPOCore -Domain 'f.local' -Server 'dc1' -WarningAction SilentlyContinue })
        $broken = $result | Where-Object GpoName -eq 'Broken linked'
        $broken.IsEmpty | Should -BeNullOrEmpty
        $broken.ReadError | Should -Match 'access denied'
    }

    It 'returns only actively linked GPOs with -LinkedOnly' {
        $result = @(InModuleScope GPODocumentation { Invoke-EmptyGPOCore -Domain 'f.local' -Server 'dc1' -LinkedOnly -WarningAction SilentlyContinue })
        $result.GpoName | Should -Contain 'Empty linked'
        $result.GpoName | Should -Not -Contain 'Empty unlinked'
    }
}

Describe 'Compare-GPODocumentation' {
    BeforeAll {
        function Write-TestRun {
            param($Root, $Name, $Inventory, $Links, $Settings, $Containers)
            $dir = Join-Path $Root $Name
            $null = New-Item -ItemType Directory -Path $dir -Force
            $csv = @{ Delimiter = ';'; NoTypeInformation = $true; Encoding = 'UTF8' }
            $Inventory | Export-Csv -LiteralPath (Join-Path $dir 'Inventory.csv') @csv
            # Export-Csv of an empty list writes nothing, which mirrors the module behavior
            $Links | Export-Csv -LiteralPath (Join-Path $dir 'Links.csv') @csv
            $Settings | Export-Csv -LiteralPath (Join-Path $dir 'Settings.csv') @csv
            if ($Containers) { $Containers | Export-Csv -LiteralPath (Join-Path $dir 'Containers.csv') @csv }
            $dir
        }
        function New-InvRow($Id, $Name, $Status = 'AllSettingsEnabled', $Wmi = '') {
            [pscustomobject]@{ Id = $Id; DisplayName = $Name; Description = ''; Status = $Status; Owner = 'F\Admins'
                WmiFilterName = $Wmi; SecurityFiltering = 'Authenticated Users' }
        }
        function New-LinkRow($Id, $Name, $Target, $Order, $Enforced = 'False', $Enabled = 'True', $Blocked = 'False') {
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'x'; Target = $Target; InheritanceBlocked = $Blocked
                Order = $Order; GpoId = $Id; GpoName = $Name; Enabled = $Enabled; Enforced = $Enforced }
        }
        function New-SetRow($Name, $Setting, $Value, $Id = $null) {
            $row = [ordered]@{ GpoName = $Name; Scope = 'Computer'; Category = 'Administrative Vorlagen'
                Extension = 'Registry'; Setting = $Setting; Value = $Value }
            if ($Id) { $row = [ordered]@{ GpoId = $Id } + $row }
            [pscustomobject]$row
        }

        $script:Root = Join-Path $TestDrive 'customer.local'
        $a = 'aaaaaaaa-0000-0000-0000-000000000001'
        $b = 'bbbbbbbb-0000-0000-0000-000000000002'
        $c = 'cccccccc-0000-0000-0000-000000000003'
        $d = 'dddddddd-0000-0000-0000-000000000004'
        $ou = 'OU=Clients,DC=f,DC=local'

        # Old run in the format of version 1.0.0: no GpoId in Settings.csv, no Containers.csv
        $null = Write-TestRun -Root $script:Root -Name '20261001-090000' `
            -Inventory @((New-InvRow $a 'Baseline'), (New-InvRow $b 'Edge'), (New-InvRow $c 'Old Policy')) `
            -Links @((New-LinkRow $a 'Baseline' $ou 1), (New-LinkRow $b 'Edge' $ou 2)) `
            -Settings @((New-SetRow 'Baseline' 'Setting1' 'Enabled'), (New-SetRow 'Baseline' 'Setting2' 'A'),
            (New-SetRow 'Baseline' 'Gone' 'x'))

        $null = Write-TestRun -Root $script:Root -Name '20261207-153000' `
            -Inventory @((New-InvRow $a 'Baseline v2' 'AllSettingsEnabled' 'Win11'), (New-InvRow $b 'Edge'), (New-InvRow $d 'New Policy')) `
            -Links @((New-LinkRow $a 'Baseline v2' $ou 2), (New-LinkRow $b 'Edge' $ou 1 'True' 'True' 'True')) `
            -Settings @((New-SetRow 'Baseline v2' 'Setting1' 'Enabled' $a), (New-SetRow 'Baseline v2' 'Setting2' 'B' $a),
            (New-SetRow 'Baseline v2' 'Added' 'y' $a)) `
            -Containers @([pscustomobject]@{ Scope = 'OU'; Name = 'Clients'; DistinguishedName = $ou; BlockInheritance = 'True'; LinkCount = 2 })

        $script:Result = @(Compare-GPODocumentation -DomainPath $script:Root)
        $script:Find = { param($area, $change, $item) @($script:Result | Where-Object { $_.Area -eq $area -and $_.Change -eq $change -and $_.Item -eq $item }) }
    }

    It 'reports added, removed and renamed GPOs by id' {
        (& $script:Find 'GPO' 'Added' 'GPO').GpoName | Should -Be 'New Policy'
        (& $script:Find 'GPO' 'Removed' 'GPO').GpoName | Should -Be 'Old Policy'
        $rename = & $script:Find 'GPO' 'Changed' 'Name'
        $rename.OldValue | Should -Be 'Baseline'
        $rename.NewValue | Should -Be 'Baseline v2'
    }

    It 'reports WMI filter and link changes' {
        (& $script:Find 'GPO' 'Changed' 'WMI-Filter').NewValue | Should -Be 'Win11'
        $order = @($script:Result | Where-Object { $_.Area -eq 'Link' -and $_.Item -eq 'Link-Order' })
        $order.Count | Should -Be 2
        (& $script:Find 'Link' 'Changed' 'Durchgesetzt').GpoName | Should -Be 'Edge'
    }

    It 'reports setting changes using the GPO name mapping of an old run' {
        (& $script:Find 'Setting' 'Changed' 'Setting2').NewValue | Should -Match 'B'
        (& $script:Find 'Setting' 'Added' 'Added').Count | Should -Be 1
        (& $script:Find 'Setting' 'Removed' 'Gone').Count | Should -Be 1
        (& $script:Find 'Setting' 'Changed' 'Setting1').Count | Should -Be 0
    }

    It 'reports a Block Inheritance change even if only one run has Containers.csv' {
        $block = & $script:Find 'Inheritance' 'Changed' 'Block Inheritance'
        $block.Target | Should -Be 'OU=Clients,DC=f,DC=local'
        $block.NewValue | Should -Be 'True'
    }

    It 'compares explicit run folders, writes html and csv, and returns nothing for identical runs' {
        $out = Join-Path $TestDrive 'out'
        $copy = Join-Path $TestDrive 'copy\20261207-153000'
        $null = New-Item -ItemType Directory -Path (Split-Path $copy -Parent) -Force
        Copy-Item -LiteralPath (Join-Path $script:Root '20261207-153000') -Destination $copy -Recurse
        $same = @(Compare-GPODocumentation -ReferencePath (Join-Path $script:Root '20261207-153000') `
                -DifferencePath $copy -OutputPath $out)
        $same.Count | Should -Be 0
        $null = Compare-GPODocumentation -ReferencePath (Join-Path $script:Root '20261001-090000') `
            -DifferencePath (Join-Path $script:Root '20261207-153000') -OutputPath $out
        $html = Get-Content -LiteralPath (Join-Path $out 'GPORunCompare_20261001-090000_vs_20261207-153000.html') -Raw
        $html | Should -Match 'Baseline v2'
        $html | Should -Match 'Entfernt'
        Test-Path (Join-Path $out 'GPORunCompare_20261001-090000_vs_20261207-153000.csv') | Should -BeTrue
    }

    It 'fails clearly when fewer than two runs exist or the folder is not a run' {
        $single = Join-Path $TestDrive 'single'
        $null = New-Item -ItemType Directory -Path (Join-Path $single '20261001-090000') -Force
        { Compare-GPODocumentation -DomainPath $single } | Should -Throw '*Fewer than two*'
        { Import-GPORun -Path $TestDrive } | Should -Throw '*not a GPODocumentation run folder*'
    }
}

Describe 'Console output (plain ASCII, no pipeline output)' {
    BeforeAll {
        function Get-HostText {
            param([scriptblock]$Script)
            (@(& $Script 6>&1) | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        }
        $script:Changes = @(
            [pscustomobject]@{ Area = 'GPO'; Change = 'Added'; GpoName = 'New Policy'; Target = ''; Scope = ''; Category = ''; Item = 'GPO'; OldValue = ''; NewValue = 'AllSettingsEnabled, 12 settings' }
            [pscustomobject]@{ Area = 'GPO'; Change = 'Removed'; GpoName = 'Old Policy'; Target = ''; Scope = ''; Category = ''; Item = 'GPO'; OldValue = 'AllSettingsEnabled'; NewValue = '' }
            [pscustomobject]@{ Area = 'Link'; Change = 'Changed'; GpoName = 'Edge'; Target = 'OU=Clients,DC=f,DC=local'; Scope = ''; Category = ''; Item = 'Link-Order'; OldValue = '2'; NewValue = '1' }
            [pscustomobject]@{ Area = 'Setting'; Change = 'Changed'; GpoName = 'Baseline'; Target = ''; Scope = 'Computer'; Category = 'Admin'; Item = 'Turn off X'; OldValue = 'A'; NewValue = 'B' }
        )
        $script:OneSetting = @([pscustomobject]@{ Status = 'Different'; Scope = 'Computer'; Category = 'Admin'; Setting = 'Only one row'; Source = ''; ReferenceValue = '1'; DifferenceValue = '2' })

        $script:Run = Join-Path $TestDrive 'console\customer.local\20261207-153000'
        $null = New-Item -ItemType Directory -Path $script:Run -Force
        $csv = @{ Delimiter = ';'; Encoding = 'UTF8' }
        if ($PSVersionTable.PSVersion.Major -lt 6) { $csv.NoTypeInformation = $true }
        $ids = 1..3 | ForEach-Object { '{0:d8}-0000-0000-0000-000000000000' -f $_ }
        @(
            [pscustomobject]@{ Id = $ids[0]; DisplayName = 'Linked'; Status = 'AllSettingsEnabled' }
            [pscustomobject]@{ Id = $ids[1]; DisplayName = 'Empty linked'; Status = 'AllSettingsEnabled' }
            [pscustomobject]@{ Id = $ids[2]; DisplayName = 'Unlinked'; Status = 'AllSettingsDisabled' }
        ) | Export-Csv -LiteralPath (Join-Path $script:Run 'Inventory.csv') @csv
        @(
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'C'; Target = 'OU=C,DC=f,DC=local'; InheritanceBlocked = 'False'; Order = 1; GpoId = $ids[0]; GpoName = 'Linked'; Enabled = 'True'; Enforced = 'False' }
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'C'; Target = 'OU=C,DC=f,DC=local'; InheritanceBlocked = 'False'; Order = 2; GpoId = $ids[1]; GpoName = 'Empty linked'; Enabled = 'True'; Enforced = 'False' }
        ) | Export-Csv -LiteralPath (Join-Path $script:Run 'Links.csv') @csv
        @([pscustomobject]@{ GpoId = $ids[0]; GpoName = 'Linked'; Scope = 'Computer'; Category = 'c'; Extension = 'e'; Setting = 's'; Value = 'v' }) |
            Export-Csv -LiteralPath (Join-Path $script:Run 'Settings.csv') @csv
        @([pscustomobject]@{ GpoId = $ids[1]; GpoName = 'Empty linked'; Code = 'EmptyLinked'; Finding = 'Linked but empty.' }) |
            Export-Csv -LiteralPath (Join-Path $script:Run 'Findings.csv') @csv
    }

    It 'prints only ASCII characters, fixed-width markers and stays within the console width' {
        $text = Get-HostText { Show-GPORunComparison -Result $script:Changes -ReferenceLabel 'old' -DifferenceLabel 'new' }
        @($text.ToCharArray() | Where-Object { [int]$_ -gt 126 }).Count | Should -Be 0
        $text | Should -Match '\[ADD \] New Policy'
        $text | Should -Match '\[DEL \] Old Policy'
        $text | Should -Match '\[CHG \] Edge'
        $text | Should -Match '2 -> 1'
        (($text -split "`n") | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum | Should -BeLessOrEqual 140
    }

    It 'never writes objects to the pipeline' {
        $output = @(Show-GPORunComparison -Result $script:Changes 6>$null)
        $output.Count | Should -Be 0
        @(Show-GPODocumentationSummary -RunPath $script:Run 6>$null).Count | Should -Be 0
        @(Show-GPOSettingComparison -Result $script:OneSetting 6>$null).Count | Should -Be 0
    }

    It 'renders a table with a single row (no array unrolling)' {
        $text = Get-HostText { Show-GPOSettingComparison -Result $script:OneSetting -ReferenceLabel 'A' -DifferenceLabel 'B' }
        $text | Should -Match 'Only one row'
        $text | Should -Match 'differs'
    }

    It 'says so when there is nothing to report' {
        (Get-HostText { Show-GPORunComparison -Result @() }) | Should -Match 'No changes'
        (Get-HostText { Show-GPOSettingComparison -Result @() }) | Should -Match 'No differences'
    }

    It 'summarizes a run from its CSV files, linked-but-empty first' {
        $text = Get-HostText { Show-GPODocumentationSummary -RunPath $script:Run -Heading 'Run as: x' }
        $text | Should -Match '3 GPOs'
        $text | Should -Match '1 linked GPO\(s\) without any setting'
        $text | Should -Match '1 GPO\(s\) not linked anywhere'
        $text | Should -Match 'EmptyLinked'
        $text | Should -Match 'Run as: x'
    }

    It 'also works for runs without Findings.csv' {
        $copy = Join-Path $TestDrive 'console\other.local\20261207-160000'
        $null = New-Item -ItemType Directory -Path $copy -Force
        Get-ChildItem -LiteralPath $script:Run -Filter *.csv | Where-Object Name -ne 'Findings.csv' | Copy-Item -Destination $copy
        $text = Get-HostText { Show-GPODocumentationSummary -RunPath $copy }
        $text | Should -Match '3 GPOs'
        $text | Should -Not -Match 'Findings \('
    }

    It 'truncates long cells and keeps wide tables inside the console width' {
        $long = 'x' * 300
        $text = Get-HostText {
            InModuleScope GPODocumentation -Parameters @{ Long = $long } {
                Write-ConsoleTable -Column 'A', 'B', 'C' -Row @(, @('short', $Long, $Long)) -RowColor 'Red'
            }
        }
        $text | Should -Match '\.\.\.'
        (($text -split "`n") | ForEach-Object { $_.Length } | Measure-Object -Maximum).Maximum | Should -BeLessOrEqual 140
    }

    It 'does not fail when NO_COLOR is set' {
        $old = $env:NO_COLOR
        $env:NO_COLOR = '1'
        try {
            { Show-GPORunComparison -Result $script:Changes 6>$null } | Should -Not -Throw
        } finally {
            if ($null -eq $old) { Remove-Item Env:\NO_COLOR -ErrorAction SilentlyContinue } else { $env:NO_COLOR = $old }
        }
    }

    It 'shortens text with an ellipsis' {
        InModuleScope GPODocumentation {
            Limit-Text -Text ('a' * 20) -Length 10 | Should -Be 'aaaaaaa...'
            Limit-Text -Text 'short' -Length 10 | Should -Be 'short'
            Limit-Text -Text $null -Length 10 | Should -Be ''
            Limit-Text -Text "a`r`nb`tc" -Length 10 | Should -Be 'a b c'
        }
    }
}
