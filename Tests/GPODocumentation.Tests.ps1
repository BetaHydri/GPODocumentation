BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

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
        # Stubs with the real parameters for machines without RSAT, so the commands can be mocked.
        $script:TargetStubs = [System.Collections.Generic.List[string]]::new()
        if (-not (Get-Command Get-ADDomainController -ErrorAction SilentlyContinue)) {
            function global:Get-ADDomainController { [CmdletBinding()] param($Identity, $DomainName, $Service, $SiteName, $Server, $Credential, [switch]$Discover, [switch]$ForceDiscover, [switch]$NextClosestSite) }
            $script:TargetStubs.Add('Get-ADDomainController')
        }
        if (-not (Get-Command Get-ADDomain -ErrorAction SilentlyContinue)) {
            function global:Get-ADDomain { [CmdletBinding()] param($Identity, $Server, $Credential, [switch]$Current) }
            $script:TargetStubs.Add('Get-ADDomain')
        }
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

    AfterAll {
        foreach ($name in $script:TargetStubs) { Remove-Item -Path "Function:\$name" -ErrorAction SilentlyContinue }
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

    Context 'a domain controller that cannot be reached' {
        BeforeEach {
            Mock -ModuleName GPODocumentation Get-ADDomainController { [pscustomobject]@{ HostName = 'dead.computer.local' } }
            Mock -ModuleName GPODocumentation Get-ADDomain {
                if ($Server -like 'dead*') { throw 'Unable to contact the server. This may be because this server does not exist.' }
                [pscustomobject]@{ DNSRoot = 'computer.local'; NetBIOSName = 'COMPUTER'; Forest = 'computer.local'; DomainSID = [pscustomobject]@{ Value = 'S-1-5-21-1' } }
            }
            Mock -ModuleName GPODocumentation Get-GPODomainControllerCandidate { 'silent.computer.local', 'good.computer.local' }
            Mock -ModuleName GPODocumentation Test-GPOAdwsPort { $HostName -notlike 'silent*' }
        }

        It 'falls back to another domain controller of the domain and says which one it uses' {
            $target = Resolve-GPOTarget -Domain 'computer.local' -WarningVariable warn -WarningAction SilentlyContinue
            $target.Server | Should -Be 'good.computer.local'
            "$warn" | Should -Match "'dead.computer.local'.*cannot be reached; using 'good.computer.local'"
            Should -Invoke -ModuleName GPODocumentation Get-ADDomain -Times 0 -Exactly -ParameterFilter { $Server -eq 'silent.computer.local' } -Because 'a host without ADWS port is not tried'
        }

        It 'lists every tried domain controller and the usual causes when none answers' {
            Mock -ModuleName GPODocumentation Test-GPOAdwsPort { $false }
            $message = try { Resolve-GPOTarget -Domain 'computer.local' -WarningAction SilentlyContinue; '' } catch { $_.Exception.Message }
            $message | Should -Match "Cannot query domain 'computer.local' as"
            $message | Should -Match 'dead\.computer\.local \(Unable to contact'
            $message | Should -Match 'silent\.computer\.local \(no answer on TCP 9389\)'
            $message | Should -Match 'TCP 9389.*Active Directory Web Services'
        }

        It 'does not look for other domain controllers when -Server was given or the credentials are wrong' {
            { Resolve-GPOTarget -Domain 'computer.local' -Server 'dead.computer.local' } | Should -Throw '*Cannot query domain*'
            Should -Invoke -ModuleName GPODocumentation Get-GPODomainControllerCandidate -Times 0 -Exactly
            Mock -ModuleName GPODocumentation Get-ADDomain { throw 'The user name or password is incorrect.' }
            $message = try { Resolve-GPOTarget -Domain 'computer.local' -WarningAction SilentlyContinue; '' } catch { $_.Exception.Message }
            $message | Should -Match 'Check the account and password'
            Should -Invoke -ModuleName GPODocumentation Get-GPODomainControllerCandidate -Times 0 -Exactly
        }
    }
}

Describe 'Get-GPODomainControllerCandidate' {
    BeforeAll {
        # Stub with the real parameters for machines without RSAT (build agents), so the command can be mocked.
        $script:CandidateStub = $false
        $script:DnsStub = $false
        if (-not (Get-Command Get-ADDomainController -ErrorAction SilentlyContinue)) {
            function global:Get-ADDomainController { [CmdletBinding()] param($Identity, $DomainName, $Service, $SiteName, $Server, $Credential, [switch]$Discover, [switch]$ForceDiscover, [switch]$NextClosestSite) }
            $script:CandidateStub = $true
        }
        if (-not (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue)) {
            function global:Resolve-DnsName { [CmdletBinding()] param($Name, $Type) }
            $script:DnsStub = $true
        }
    }
    AfterAll {
        if ($script:CandidateStub) { Remove-Item -Path 'Function:\Get-ADDomainController' -ErrorAction SilentlyContinue }
        if ($script:DnsStub) { Remove-Item -Path 'Function:\Resolve-DnsName' -ErrorAction SilentlyContinue }
    }
    It 'combines the forced locator result with the SRV records, without duplicates and tried hosts' {
        Mock -ModuleName GPODocumentation Get-ADDomainController { [pscustomobject]@{ HostName = 'DC2.f.local' } }
        Mock -ModuleName GPODocumentation Resolve-DnsName {
            [pscustomobject]@{ NameTarget = 'dc1.f.local.' }, [pscustomobject]@{ NameTarget = 'dc2.f.local.' }, [pscustomobject]@{ NameTarget = 'dc3.f.local.' }
        }
        @(Get-GPODomainControllerCandidate -Domain 'f.local' -Exclude 'dc1.f.local') | Should -Be @('DC2.f.local', 'dc3.f.local')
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

Describe 'Settings without a name of their own' {
    BeforeAll {
        function New-AuditXml($Items) {
            $body = ($Items | ForEach-Object {
                    '<q3:AuditSetting><q3:PolicyTarget>System</q3:PolicyTarget><q3:SubcategoryName>{0}</q3:SubcategoryName><q3:SettingValue>{1}</q3:SettingValue></q3:AuditSetting>' -f $_.N, $_.V
                }) -join ''
            @"
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>Audit</Name>
  <Computer>
    <Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q3="http://www.microsoft.com/GroupPolicy/Settings/Auditing" xsi:type="q3:AuditSettings">$body</Extension>
      <Name>Advanced Audit Configuration</Name>
    </ExtensionData>
  </Computer>
</GPO>
"@
        }
        # GPO A configures Logon and Logoff, GPO B only Process Creation: no setting is configured in both.
        $script:RowsA = @(Get-GPOSettingRow -XmlText (New-AuditXml @(@{ N = 'Logon'; V = 3 }, @{ N = 'Logoff'; V = 1 })) -Source 'A')
        $script:RowsB = @(Get-GPOSettingRow -XmlText (New-AuditXml @(@{ N = 'Process Creation'; V = 2 })) -Source 'B')
    }

    It 'names an item after the leaf that identifies it, not after its position' {
        $script:RowsA.Setting | Should -Contain 'AuditSetting: System/Logon'
        $script:RowsA.Setting | Should -Contain 'AuditSetting: System/Logoff'
        $script:RowsB.Setting | Should -Be 'AuditSetting: System/Process Creation'
        ($script:RowsA.Setting -join '|') | Should -Not -Match '#\d'
    }

    It 'does not report a conflict when two GPOs configure different items of the same kind' {
        $effective = @(
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 1; GpoId = 'a'; GpoName = 'A' }
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 2; GpoId = 'b'; GpoName = 'B' }
        )
        $category = @($script:RowsA.Category + $script:RowsB.Category | Select-Object -Unique)
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $script:RowsA; b = $script:RowsB } -Category $category).Count | Should -Be 0
    }

    It 'still reports a real conflict for the same item with different values' {
        $same = @(Get-GPOSettingRow -XmlText (New-AuditXml @(@{ N = 'Logon'; V = 0 })) -Source 'B')
        $effective = @(
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 1; GpoId = 'a'; GpoName = 'A' }
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 2; GpoId = 'b'; GpoName = 'B' }
        )
        $category = @($script:RowsA.Category | Select-Object -Unique)
        $conflict = @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $script:RowsA; b = $same } -Category $category)
        $conflict.Count | Should -Be 1
        $conflict[0].Setting | Should -Be 'AuditSetting: System/Logon'
    }

    It 'does not report "Not configured" as a conflict or as a difference' {
        $effective = @(
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 1; GpoId = 'a'; GpoName = 'A' }
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 2; GpoId = 'b'; GpoName = 'B' }
        )
        $row = { param($value) [pscustomobject]@{ Scope = 'Computer'; Category = 'Administrative Vorlagen'; Setting = 'Cat\Policy'; Value = $value; Source = '' } }
        $notConfigured = @(& $row 'State=NotConfigured')
        $enabled = @(& $row 'State=Enabled')
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $notConfigured; b = $enabled }).Count | Should -Be 0
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $enabled; b = $notConfigured }).Count | Should -Be 0
        @(Compare-GPOSettingRow -ReferenceRow $notConfigured -DifferenceRow @()).Count | Should -Be 0
        @(Compare-GPOSettingRow -ReferenceRow $notConfigured -DifferenceRow $enabled)[0].Status | Should -Be 'OnlyInDifference'
        $disabled = @(& $row 'State=Disabled')
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $enabled; b = $disabled }).Count | Should -Be 1
    }

    It 'reads a Group Policy Preferences collection (clsid) as one row per item, not as a settings conflict' {
        $xml = @"
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>Pref</Name>
  <Computer>
    <Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q4="http://www.microsoft.com/GroupPolicy/Settings/Registry" xsi:type="q4:RegistrySettings">
        <q4:RegistrySettings clsid="{A3CCFC41-DFDB-43a5-8D26-0FE8B954DA51}">
          <q4:Registry clsid="{9CD4B2F4-923D-47f5-A062-E897DD1DAD50}" name="AppOwner"><q4:Properties action="U" /></q4:Registry>
          <q4:Registry clsid="{9CD4B2F4-923D-47f5-A062-E897DD1DAD50}" name="Environment"><q4:Properties action="U" /></q4:Registry>
        </q4:RegistrySettings>
      </Extension>
      <Name>Unrecognised extension name</Name>
    </ExtensionData>
  </Computer>
</GPO>
"@
        $rows = @(Get-GPOSettingRow -XmlText $xml -Source 'Pref')
        $rows.Count | Should -Be 2
        ($rows.Category | Select-Object -Unique) | Should -Be 'Einstellungen (Preferences)'
        $rows[0].Setting | Should -Match 'AppOwner'
        $effective = @(
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 1; GpoId = 'a'; GpoName = 'A' }
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 2; GpoId = 'b'; GpoName = 'B' }
        )
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $rows; b = @($rows | Select-Object -First 1) }).Count | Should -Be 0
    }

    It 'leaves running-number names (no identifying leaf) out of the conflict check' {
        $effective = @(
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 1; GpoId = 'a'; GpoName = 'A' }
            [pscustomobject]@{ Target = 'OU=A'; Precedence = 2; GpoId = 'b'; GpoName = 'B' }
        )
        $a = @([pscustomobject]@{ Scope = 'Computer'; Category = 'Windows-Einstellungen'; Setting = 'Thing #2'; Value = '1' })
        $b = @([pscustomobject]@{ Scope = 'Computer'; Category = 'Windows-Einstellungen'; Setting = 'Thing #2'; Value = '2' })
        @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId @{ a = $a; b = $b }).Count | Should -Be 0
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

Describe 'Add-GPOChangeLog' {
    It 'appends to the change log and names file, account and causes when the file cannot be written' {
        $path = Join-Path $TestDrive 'ChangeLog.csv'
        $change = [pscustomobject]@{ Date = '2026-12-10'; Type = 'Added'; GpoId = 'g1'; GpoName = 'A'; Target = ''; Detail = 'x'; RecordedBy = 'me'; ChangedAt = ''; ChangedOnDc = ''; ChangedBy = '' }
        @(Add-GPOChangeLog -Path $path -Change $change).Count | Should -Be 1
        Set-ItemProperty -LiteralPath $path -Name IsReadOnly -Value $true
        try {
            { Add-GPOChangeLog -Path $path -Change $change } | Should -Throw '*ChangeLog.csv*cannot be written as*write access*'
        } finally {
            Set-ItemProperty -LiteralPath $path -Name IsReadOnly -Value $false
        }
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

    It 'explains a changed report with an unchanged GPO version instead of showing identical versions' {
        $new = [pscustomobject]@{
            Gpos   = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'A'; Status = 'AllSettingsEnabled'; WmiFilter = $null; VersionAD = '1/1'; Hash = 'h2' })
            Links  = $script:Old.Links
            Blocks = $script:Old.Blocks
        }
        $change = @(Compare-GPOSnapshot -Previous $script:Old -Current $new)
        $change.Count | Should -Be 1
        $change[0].Detail | Should -Match 'GPO version unchanged \(1/1\)'
        $versionChange = [pscustomobject]@{
            Gpos   = @([pscustomobject]@{ Id = 'g1'; DisplayName = 'A'; Status = 'AllSettingsEnabled'; WmiFilter = $null; VersionAD = '2/1'; Hash = 'h2' })
            Links  = $script:Old.Links
            Blocks = $script:Old.Blocks
        }
        @(Compare-GPOSnapshot -Previous $script:Old -Current $versionChange)[0].Detail | Should -Be 'Version (Computer/User) 1/1 -> 2/1'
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

    It 'reports a GPO that disappeared but is still linked as not visible instead of removed (read-only account)' {
        $new = [pscustomobject]@{
            Gpos   = @()
            Links  = $script:Old.Links
            Blocks = $script:Old.Blocks
        }
        $changes = @(Compare-GPOSnapshot -Previous $script:Old -Current $new)
        $changes.Count | Should -Be 1
        $changes[0].Type | Should -Be 'GpoNotVisible'
        $changes[0].Detail | Should -Match 'no read permission'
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
    It 'renders conflicts grouped by GPO pair and the delegation table' {
        $gpo = [pscustomobject]@{ Id = 'g1'; DisplayName = 'Edge'; Status = 'AllSettingsEnabled'; WmiFilterName = $null; Owner = 'F\Admins'; ModificationTime = Get-Date }
        $conflict = @(
            [pscustomobject]@{ GpoPair = 'A <> B'; Scope = 'Computer'; Category = 'X'; Setting = 's1'; WinnerGpo = 'A'; WinnerValue = '1'; OverriddenGpo = 'B'; OverriddenValue = '2'; TargetCount = 1; Targets = 'OU=1' }
            [pscustomobject]@{ GpoPair = 'A <> B'; Scope = 'Computer'; Category = 'X'; Setting = 's2'; WinnerGpo = 'A'; WinnerValue = '1'; OverriddenGpo = 'B'; OverriddenValue = '2'; TargetCount = 1; Targets = 'OU=1' }
        )
        $delegation = @([pscustomobject]@{ Identity = 'ADMIN\Ops'; Origin = 'OtherDomain'; Sid = 'S-1-5-21-1-2-3-4'; GpoCount = 3; GpoTotal = 4; Widespread = $true; Gpos = 'A; B; C' })
        $html = New-GPOIndexPage -DomainName 'f.local' -Inventory @($gpo) -Container @() -PageById @{} -FindingCountById @{ g1 = 0 } `
            -Conflict $conflict -Delegation $delegation
        $html | Should -Match 'Welche GPOs stehen im Konflikt'
        ([regex]::Matches($html, '<details><summary>A &lt;&gt; B \(2\)</summary>')).Count | Should -Be 1
        $html | Should -Match 'class="compact"'
        $html | Should -Not -Match '<th>Wert</th>'
        $html | Should -Match 'ADMIN\\Ops'
        $html | Should -Match 'andere Dom&auml;ne'
        $html | Should -Match 'badge warn">3 von 4'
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

    It 'reports a GPO with a third-party extension but no visible setting as SettingsNotShown, not as empty' {
        $gpo = [pscustomobject]@{
            Id = 'g1'; DisplayName = 'Citrix Policy'; Status = 'AllSettingsEnabled'
            ComputerVersionAD = 3; ComputerVersionSysvol = 3; UserVersionAD = 0; UserVersionSysvol = 0
            SecurityFiltering = @('Authenticated Users'); ExtensionGuid = @('{11111111-2222-3333-4444-555555555555}')
        }
        $codes = @(Get-GPOFinding -Gpo $gpo -LinkRow $script:Active -ReportInfo $script:EmptyInfo).Code
        $codes | Should -Contain 'SettingsNotShown'
        $codes | Should -Not -Contain 'EmptyLinked'
        $codes | Should -Not -Contain 'Empty'
        $plain = $gpo.PSObject.Copy()
        $plain.ExtensionGuid = @()
        @(Get-GPOFinding -Gpo $plain -LinkRow $script:Active -ReportInfo $script:EmptyInfo).Code | Should -Contain 'EmptyLinked'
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
        function global:Get-GPOReport { param($Guid, $Name, $ReportType, $Path, $Domain, $Server, [switch]$All, $ErrorAction) }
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
            param($Root, $Name, $Inventory, $Links, $Settings, $Containers, $LinkTargets)
            $dir = Join-Path $Root $Name
            $null = New-Item -ItemType Directory -Path $dir -Force
            $csv = @{ Delimiter = ';'; NoTypeInformation = $true; Encoding = 'UTF8' }
            $Inventory | Export-Csv -LiteralPath (Join-Path $dir 'Inventory.csv') @csv
            # Export-Csv of an empty list writes nothing, which mirrors the module behavior
            $Links | Export-Csv -LiteralPath (Join-Path $dir 'Links.csv') @csv
            $Settings | Export-Csv -LiteralPath (Join-Path $dir 'Settings.csv') @csv
            # Containers.csv is the file name used before 1.12.0 and must still be read
            if ($Containers) { $Containers | Export-Csv -LiteralPath (Join-Path $dir 'Containers.csv') @csv }
            if ($LinkTargets) { $LinkTargets | Export-Csv -LiteralPath (Join-Path $dir 'LinkTargets.csv') @csv }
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
            -LinkTargets @([pscustomobject]@{ Scope = 'OU'; Name = 'Clients'; DistinguishedName = $ou; BlockInheritance = 'True'; LinkCount = 2 })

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
        @(& $script:Find 'Setting' 'Added' 'Added').Count | Should -Be 1
        @(& $script:Find 'Setting' 'Removed' 'Gone').Count | Should -Be 1
        @(& $script:Find 'Setting' 'Changed' 'Setting1').Count | Should -Be 0
    }

    It 'reports a Block Inheritance change even if only one run has LinkTargets.csv' {
        $block = & $script:Find 'Inheritance' 'Changed' 'Block Inheritance'
        $block.Target | Should -Be 'OU=Clients,DC=f,DC=local'
        $block.NewValue | Should -Be 'True'
    }

    It 'reports new and removed link targets and still reads the pre-1.12.0 file name Containers.csv' {
        $root = Join-Path $TestDrive 'legacy.local'
        $inv = @(New-InvRow 'aaaaaaaa-0000-0000-0000-000000000001' 'Baseline')
        $links = @(New-LinkRow 'aaaaaaaa-0000-0000-0000-000000000001' 'Baseline' 'OU=Old,DC=f,DC=local' 1)
        $old = @([pscustomobject]@{ Scope = 'OU'; Name = 'Old'; DistinguishedName = 'OU=Old,DC=f,DC=local'; BlockInheritance = 'False'; LinkCount = 1 })
        $new = @([pscustomobject]@{ Scope = 'OU'; Name = 'New'; DistinguishedName = 'OU=New,DC=f,DC=local'; BlockInheritance = 'False'; LinkCount = 1 })
        $null = Write-TestRun -Root $root -Name '20261001-090000' -Inventory $inv -Links $links -Settings @() -Containers $old
        $null = Write-TestRun -Root $root -Name '20261207-153000' -Inventory $inv -Links $links -Settings @() -LinkTargets $new
        $result = @(Compare-GPODocumentation -DomainPath $root)
        @($result | Where-Object { $_.Area -eq 'LinkTarget' -and $_.Change -eq 'Added' -and $_.Target -eq 'OU=New,DC=f,DC=local' }).Count | Should -Be 1
        @($result | Where-Object { $_.Area -eq 'LinkTarget' -and $_.Change -eq 'Removed' -and $_.Target -eq 'OU=Old,DC=f,DC=local' }).Count | Should -Be 1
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

Describe 'Security findings, comments and stale GPOs' {
    BeforeAll {
        function New-TestGpo {
            param([object[]]$Permissions, $Modified = (Get-Date), $Description = 'A comment')
            [pscustomobject]@{
                Id = 'g1'; DisplayName = 'X'; Status = 'AllSettingsEnabled'; Description = $Description; ModificationTime = $Modified
                ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 1; UserVersionSysvol = 1
                SecurityFiltering = @('Authenticated Users'); Permissions = $Permissions
            }
        }
        function New-TestAce($Name, $Sid, $Permission, [bool]$Denied = $false) {
            [pscustomobject]@{ Name = $Name; Sid = $Sid; TrusteeType = 'Group'; Permission = $Permission; Denied = $Denied; Inherited = $false }
        }
        $script:Domain = 'S-1-5-21-111-222-333'
        $script:StandardAcl = @(
            (New-TestAce 'Authenticated Users' 'S-1-5-11' 'GpoRead')
            (New-TestAce 'Domain Admins' "$script:Domain-512" 'GpoEditDeleteModifySecurity')
            (New-TestAce 'Enterprise Admins' 'S-1-5-21-999-888-777-519' 'GpoEditDeleteModifySecurity')
            (New-TestAce 'SYSTEM' 'S-1-5-18' 'GpoEditDeleteModifySecurity')
            (New-TestAce 'ENTERPRISE DOMAIN CONTROLLERS' 'S-1-5-9' 'GpoRead')
        )
        $script:Linked = @([pscustomobject]@{ Enabled = $true })
        $script:Codes = { param($gpo, $extra) @(Get-GPOFinding -Gpo $gpo -LinkRow $script:Linked -ReportInfo $null @extra).Code }
    }

    It 'reports nothing for a standard delegation' {
        (& $script:Codes (New-TestGpo $script:StandardAcl) @{}) | Should -BeNullOrEmpty
    }

    It 'flags a GPO that neither Authenticated Users nor Domain Computers can read (MS16-072)' {
        $acl = @((New-TestAce 'Marketing' "$script:Domain-1105" 'GpoApply'), (New-TestAce 'Domain Admins' "$script:Domain-512" 'GpoEditDeleteModifySecurity'))
        (& $script:Codes (New-TestGpo $acl) @{}) | Should -Contain 'NoAuthenticatedUsersRead'
    }

    It 'accepts Domain Computers or a localized Authenticated Users name because it checks SIDs' {
        $acl = @((New-TestAce 'Domaenencomputer' "$script:Domain-515" 'GpoRead'))
        (& $script:Codes (New-TestGpo $acl) @{}) | Should -Not -Contain 'NoAuthenticatedUsersRead'
        $acl = @((New-TestAce 'Authentifizierte Benutzer' 'S-1-5-11' 'GpoRead'))
        (& $script:Codes (New-TestGpo $acl) @{}) | Should -Not -Contain 'NoAuthenticatedUsersRead'
    }

    It 'ignores denied entries when looking for read permission' {
        $acl = @((New-TestAce 'Authenticated Users' 'S-1-5-11' 'GpoRead' $true))
        (& $script:Codes (New-TestGpo $acl) @{}) | Should -Contain 'NoAuthenticatedUsersRead'
    }

    It 'flags non-administrative editors but not admin groups, SYSTEM or Group Policy Creator Owners' {
        $acl = $script:StandardAcl + @((New-TestAce 'Helpdesk' "$script:Domain-1105" 'GpoEdit'), (New-TestAce 'GP Creator Owners' "$script:Domain-520" 'GpoEdit'))
        $codes = & $script:Codes (New-TestGpo $acl) @{}
        $codes | Should -Contain 'NonAdminEdit'
        $text = (Get-GPOFinding -Gpo (New-TestGpo $acl) -LinkRow $script:Linked -ReportInfo $null | Where-Object Code -eq 'NonAdminEdit').Text
        $text | Should -Match 'Helpdesk'
        $text | Should -Not -Match 'Creator'
        $text | Should -Not -Match 'Domain Admins'
    }

    It 'reports editors from another domain as ForeignDomainEdit (information), not as NonAdminEdit' {
        $foreignSid = 'S-1-5-21-999-111-222'
        $ace = (New-TestAce 'GPO-Editors' "$foreignSid-1500" 'GpoEdit')
        $ace | Add-Member -NotePropertyName Domain -NotePropertyValue 'ADMIN'
        $acl = $script:StandardAcl + @($ace, (New-TestAce 'Domain Admins' "$foreignSid-512" 'GpoEditDeleteModifySecurity'))
        $findings = @(Get-GPOFinding -Gpo (New-TestGpo $acl) -LinkRow $script:Linked -ReportInfo $null -DomainSid $script:Domain)
        $findings.Code | Should -Contain 'ForeignDomainEdit'
        $findings.Code | Should -Not -Contain 'NonAdminEdit'
        $text = ($findings | Where-Object Code -eq 'ForeignDomainEdit').Text
        $text | Should -Match 'ADMIN\\GPO-Editors'
        $text | Should -Match 'Domain Admins'
        $text | Should -Match 'beabsichtigt'
    }

    It 'names the domain of own non-admin editors and keeps both findings apart' {
        $local = (New-TestAce 'Helpdesk' "$script:Domain-1105" 'GpoEdit')
        $local | Add-Member -NotePropertyName Domain -NotePropertyValue 'CORP'
        $foreign = (New-TestAce 'Ops' 'S-1-5-21-999-111-222-1500' 'GpoEdit')
        $findings = @(Get-GPOFinding -Gpo (New-TestGpo ($script:StandardAcl + @($local, $foreign))) -LinkRow $script:Linked -ReportInfo $null -DomainSid $script:Domain)
        ($findings | Where-Object Code -eq 'NonAdminEdit').Text | Should -Match 'CORP\\Helpdesk'
        ($findings | Where-Object Code -eq 'NonAdminEdit').Text | Should -Not -Match 'Ops'
        ($findings | Where-Object Code -eq 'ForeignDomainEdit').Text | Should -Match 'Ops'
    }

    It 'marks an identity that may edit many GPOs as widespread in the delegation list' {
        $foreign = 'S-1-5-21-999-111-222-1500'
        $inventory = 1..4 | ForEach-Object {
            $name = "GPO$_"
            $acl = $script:StandardAcl + @((New-TestAce 'Ops' $foreign 'GpoEdit'))
            if ($_ -eq 4) { $acl = $script:StandardAcl + @((New-TestAce 'Helpdesk' "$script:Domain-1105" 'GpoEdit')) }
            $gpo = New-TestGpo $acl
            $gpo.DisplayName = $name
            $gpo
        }
        $rows = @(Get-GPODelegationRow -Inventory $inventory -DomainSid $script:Domain)
        $rows.Count | Should -Be 2
        $rows[0].Identity | Should -Be 'Ops'
        $rows[0].Origin | Should -Be 'OtherDomain'
        $rows[0].GpoCount | Should -Be 3
        $rows[0].Widespread | Should -BeTrue
        $rows[1].Origin | Should -Be 'OwnDomain'
        $rows[1].Widespread | Should -BeFalse
    }

    It 'shows the SID instead of an empty name for an editor whose name could not be resolved' {
        $unresolved = (New-TestAce '' "$script:Domain-4711" 'GpoEdit')
        $findings = @(Get-GPOFinding -Gpo (New-TestGpo ($script:StandardAcl + @($unresolved))) -LinkRow $script:Linked -ReportInfo $null -DomainSid $script:Domain)
        $text = ($findings | Where-Object Code -eq 'NonAdminEdit').Text
        $text | Should -Match ([regex]::Escape("$script:Domain-4711"))
        $text | Should -Not -Match ':\s*$'
    }

    It 'flags unresolved SIDs in the ACL and lists them as SID strings' {
        $acl = $script:StandardAcl + @((New-TestAce 'S-1-5-21-111-222-333-4001' 'S-1-5-21-111-222-333-4001' 'GpoRead'), (New-TestAce '' 'S-1-5-21-555-666-777-2002' 'GpoRead'))
        $findings = @(Get-GPOFinding -Gpo (New-TestGpo $acl) -LinkRow $script:Linked -ReportInfo $null)
        $findings.Code | Should -Contain 'UnknownTrustee'
        $text = ($findings | Where-Object Code -eq 'UnknownTrustee').Text
        $text | Should -Match 'S-1-5-21-111-222-333-4001'
        $text | Should -Match 'S-1-5-21-555-666-777-2002'
    }

    It 'flags unresolved SIDs in the ACL' {
        $acl = $script:StandardAcl + @((New-TestAce 'S-1-5-21-111-222-333-4001' 'S-1-5-21-111-222-333-4001' 'GpoRead'))
        (& $script:Codes (New-TestGpo $acl) @{}) | Should -Contain 'UnknownTrustee'
    }

    It 'skips delegation checks when permissions are unknown (not readable or old data)' {
        (& $script:Codes (New-TestGpo $null) @{}) | Should -BeNullOrEmpty
    }

    It 'reports a cpassword with the file name and stale GPOs only when enabled' {
        $gpo = New-TestGpo $script:StandardAcl (Get-Date).AddDays(-900)
        (& $script:Codes $gpo @{ CpasswordFile = 'Machine\Preferences\Groups\Groups.xml' }) | Should -Contain 'CpasswordFound'
        (& $script:Codes $gpo @{}) | Should -Not -Contain 'Stale'
        (& $script:Codes $gpo @{ StaleAfterDays = 365 }) | Should -Contain 'Stale'
        (& $script:Codes (New-TestGpo $script:StandardAcl) @{ StaleAfterDays = 365 }) | Should -Not -Contain 'Stale'
    }

    It 'reports a missing GPO comment only with -RequireComment' {
        (& $script:Codes (New-TestGpo $script:StandardAcl (Get-Date) '') @{}) | Should -Not -Contain 'NoComment'
        (& $script:Codes (New-TestGpo $script:StandardAcl (Get-Date) '') @{ RequireComment = $true }) | Should -Contain 'NoComment'
        (& $script:Codes (New-TestGpo $script:StandardAcl) @{ RequireComment = $true }) | Should -Not -Contain 'NoComment'
    }
}

Describe 'Get-GPOCpassword' {
    BeforeAll {
        $script:Policies = Join-Path $TestDrive 'SYSVOL\corp.local\Policies'
        function New-PolicyFile($id, $relative, $content) {
            $path = Join-Path $script:Policies ('{{{0}}}\{1}' -f $id, $relative)
            $null = New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force
            Set-Content -LiteralPath $path -Value $content
        }
        New-PolicyFile 'AAAAAAAA-0000-0000-0000-000000000001' 'Machine\Preferences\Groups\Groups.xml' '<Groups><User name="x"><Properties cpassword="SECRETVALUE123" userName="adm"/></User></Groups>'
        New-PolicyFile 'BBBBBBBB-0000-0000-0000-000000000002' 'Machine\Preferences\Groups\Groups.xml' '<Groups><User name="x"><Properties cpassword="" userName="adm"/></User></Groups>'
        New-PolicyFile 'CCCCCCCC-0000-0000-0000-000000000003' 'User\Preferences\Drives\Drives.xml' '<Drives><Drive><Properties path="\\s\x"/></Drive></Drives>'
        New-PolicyFile 'DDDDDDDD-0000-0000-0000-000000000004' 'User\Preferences\Printers\Printers.xml' '<Printers><SharedPrinter><Properties cpassword="PRINTERSECRET" /></SharedPrinter></Printers>'
    }

    It 'finds non-empty cpassword attributes, ignores empty ones and never returns the password' {
        $result = @(Get-GPOCpassword -PoliciesPath $script:Policies -GpoId @(
                'aaaaaaaa-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-000000000002',
                'cccccccc-0000-0000-0000-000000000003', 'dddddddd-0000-0000-0000-000000000004'))
        $hits = @($result | Where-Object { -not $_.ReadError })
        $hits.GpoId | Should -Be @('aaaaaaaa-0000-0000-0000-000000000001', 'dddddddd-0000-0000-0000-000000000004')
        $hits[0].File | Should -Be 'Machine\Preferences\Groups\Groups.xml'
        ($result | Out-String) | Should -Not -Match 'SECRETVALUE123|PRINTERSECRET'
    }

    It 'never treats an unreadable or missing GPO folder as clean' {
        $result = @(Get-GPOCpassword -PoliciesPath $script:Policies -GpoId 'eeeeeeee-0000-0000-0000-000000000005')
        $result.Count | Should -Be 1
        $result[0].ReadError | Should -Match 'Folder not found'
    }

    It 'builds the SYSVOL path from domain and server and needs both' {
        { Get-GPOCpassword -GpoId 'x' } | Should -Throw '*-Domain and -Server*'
        { Get-GPOCpassword -GpoId 'x' -Domain 'corp.local' -Server 'bad server' } | Should -Throw '*not a valid server name*'
    }
}

Describe 'Get-GPOSettingConflict' {
    BeforeAll {
        function New-Eff($target, $prec, $id, $name) { [pscustomobject]@{ Target = $target; Precedence = $prec; GpoId = $id; GpoName = $name } }
        function New-Set($setting, $value, $category = 'Administrative Vorlagen', $scope = 'Computer') {
            [pscustomobject]@{ Scope = $scope; Category = $category; Setting = $setting; Value = $value }
        }
        $script:Effective = @(
            (New-Eff 'OU=A' 1 'g1' 'High')
            (New-Eff 'OU=A' 2 'g2' 'Low')
            (New-Eff 'OU=B' 1 'g1' 'High')
            (New-Eff 'OU=B' 2 'g2' 'Low')
            (New-Eff 'OU=C' 1 'g3' 'Solo')
        )
        $script:Settings = @{
            g1 = @((New-Set 'Policy1' 'Enabled'), (New-Set 'Same' 'x'), (New-Set 'List' 'a' 'Skripts'))
            g2 = @((New-Set 'Policy1' 'Disabled'), (New-Set 'Same' 'x'), (New-Set 'List' 'b' 'Skripts'), (New-Set 'OnlyLow' '1'))
            g3 = @((New-Set 'Policy1' 'Enabled'))
        }
        $script:Conflict = @(Get-GPOSettingConflict -EffectiveOrder $script:Effective -SettingsByGpoId $script:Settings)
    }

    It 'reports the winner by precedence and the overridden GPO with both values' {
        $script:Conflict.Count | Should -Be 1
        $script:Conflict[0].Setting | Should -Be 'Policy1'
        $script:Conflict[0].WinnerGpo | Should -Be 'High'
        $script:Conflict[0].WinnerValue | Should -Be 'Enabled'
        $script:Conflict[0].OverriddenGpo | Should -Be 'Low'
        $script:Conflict[0].OverriddenValue | Should -Be 'Disabled'
    }

    It 'merges identical conflicts of several containers' {
        $script:Conflict[0].TargetCount | Should -Be 2
        $script:Conflict[0].Targets | Should -Match 'OU=A'
        $script:Conflict[0].Targets | Should -Match 'OU=B'
    }

    It 'ignores equal values, settings in one GPO only and list-like categories' {
        $script:Conflict.Setting | Should -Not -Contain 'Same'
        $script:Conflict.Setting | Should -Not -Contain 'OnlyLow'
        $script:Conflict.Setting | Should -Not -Contain 'List'
    }

    It 'returns nothing without effective GPOs' {
        @(Get-GPOSettingConflict -EffectiveOrder @() -SettingsByGpoId @{}).Count | Should -Be 0
    }

    It 'sorts by GPO pair: the pair with most conflicts first and every pair in one block' {
        $effective = @(
            (New-Eff 'OU=A' 1 'g1' 'Zulu'), (New-Eff 'OU=A' 2 'g2' 'Beta'), (New-Eff 'OU=A' 3 'g3' 'Alpha')
        )
        $settings = @{
            g1 = @((New-Set 'S1' '1'), (New-Set 'S2' '1'), (New-Set 'S3' '1'))
            g2 = @((New-Set 'S1' '2'), (New-Set 'S2' '2'))
            g3 = @((New-Set 'S3' '2'))
        }
        $rows = @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId $settings)
        $rows.Count | Should -Be 3
        ($rows.GpoPair -join '|') | Should -Be 'Beta <> Zulu|Beta <> Zulu|Alpha <> Zulu'
        $rows[0].PairConflictCount | Should -Be 2
        $rows[2].PairConflictCount | Should -Be 1
    }
}

Describe 'Run manifest, integrity and retention' {
    BeforeAll {
        function New-FakeRun($root, $name) {
            $dir = Join-Path $root $name
            $null = New-Item -ItemType Directory -Path (Join-Path $dir 'GPOs') -Force
            Set-Content -LiteralPath (Join-Path $dir 'Inventory.csv') -Value 'x'
            Set-Content -LiteralPath (Join-Path $dir 'GPOs\a b.html') -Value '<html>a</html>'
            $dir
        }
        $script:Root = Join-Path $TestDrive 'integrity'
        $script:RunDir = New-FakeRun $script:Root '20261201-100000'
        $script:Manifest = Write-GPORunManifest -RunPath $script:RunDir
    }

    It 'writes a sha256sum compatible manifest with relative paths' {
        $lines = Get-Content -LiteralPath $script:Manifest
        $lines.Count | Should -Be 2
        $lines | Should -Contain ('{0} *Inventory.csv' -f (Get-FileHash -LiteralPath (Join-Path $script:RunDir 'Inventory.csv') -Algorithm SHA256).Hash.ToLowerInvariant())
        ($lines -join "`n") | Should -Match '\*GPOs/a b\.html'
    }

    It 'verifies an untouched run and detects modified, missing and added files' {
        Test-GPODocumentationIntegrity -RunPath $script:RunDir -Quiet | Should -BeTrue
        Add-Content -LiteralPath (Join-Path $script:RunDir 'Inventory.csv') -Value 'tampered'
        Remove-Item -LiteralPath (Join-Path $script:RunDir 'GPOs\a b.html')
        Set-Content -LiteralPath (Join-Path $script:RunDir 'new.txt') -Value 'x'
        $result = @(Test-GPODocumentationIntegrity -RunPath $script:RunDir)
        ($result | Where-Object Path -eq 'Inventory.csv').Status | Should -Be 'Modified'
        ($result | Where-Object Path -eq 'GPOs/a b.html').Status | Should -Be 'Missing'
        ($result | Where-Object Path -eq 'new.txt').Status | Should -Be 'Added'
        Test-GPODocumentationIntegrity -RunPath $script:RunDir -Quiet | Should -BeFalse
    }

    It 'fails clearly without a manifest' {
        $plain = Join-Path $TestDrive 'plain'
        $null = New-Item -ItemType Directory -Path $plain
        { Test-GPODocumentationIntegrity -RunPath $plain } | Should -Throw '*No Manifest.sha256*'
    }

    It 'keeps the newest runs, touches nothing else, and honors -WhatIf' {
        $domain = Join-Path $TestDrive 'retention'
        foreach ($name in '20261201-100000', '20261202-100000', '20261203-100000', '20261204-100000') { $null = New-FakeRun $domain $name }
        $null = New-Item -ItemType Directory -Path (Join-Path $domain 'State') -Force
        Set-Content -LiteralPath (Join-Path $domain 'ChangeLog.csv') -Value 'x'
        Remove-GPOOldRun -DomainPath $domain -Keep 2 -WhatIf | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $domain -Directory -Filter '2026*').Count | Should -Be 4
        $removed = @(Remove-GPOOldRun -DomainPath $domain -Keep 2 -Confirm:$false)
        $removed.Count | Should -Be 2
        (Get-ChildItem -LiteralPath $domain -Directory -Filter '2026*').Name | Should -Be @('20261203-100000', '20261204-100000')
        Test-Path (Join-Path $domain 'State') | Should -BeTrue
        Test-Path (Join-Path $domain 'ChangeLog.csv') | Should -BeTrue
    }

    It 'refuses to keep fewer than two runs' {
        { Remove-GPOOldRun -DomainPath $TestDrive -Keep 1 } | Should -Throw
    }
}

Describe 'GPO and setting comments' {
    BeforeAll {
        $script:CommentXml = @'
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>C</Name>
  <Computer><Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q1="http://www.microsoft.com/GroupPolicy/Settings/Registry">
        <q1:Policy>
          <q1:Name>Turn off X</q1:Name><q1:State>Enabled</q1:State><q1:Category>Windows Components/Foo</q1:Category>
          <q1:Comment>Needed because of audit finding 42</q1:Comment>
        </q1:Policy>
        <q1:Policy>
          <q1:Name>Turn off Y</q1:Name><q1:State>Disabled</q1:State><q1:Category>Windows Components/Foo</q1:Category>
        </q1:Policy>
      </Extension>
      <Name>Registry</Name>
    </ExtensionData>
  </Computer>
  <User><Enabled>true</Enabled></User>
</GPO>
'@
        $script:Rows = @(Get-GPOSettingRow -XmlText $script:CommentXml)
    }

    It 'reads the per-setting comment into its own property and keeps it out of the value' {
        $x = $script:Rows | Where-Object Setting -like '*Turn off X'
        $x.Comment | Should -Be 'Needed because of audit finding 42'
        $x.Value | Should -Not -Match 'audit finding'
        ($script:Rows | Where-Object Setting -like '*Turn off Y').Comment | Should -Be ''
    }

    It 'treats a changed setting comment as a difference' {
        $changed = @($script:Rows | ForEach-Object {
                [pscustomobject]@{ Scope = $_.Scope; Category = $_.Category; Setting = $_.Setting; Value = $_.Value; Source = ''; Comment = "new $($_.Comment)" }
            })
        $diff = @(Compare-GPOSettingRow -ReferenceRow $script:Rows -DifferenceRow $changed)
        $diff.Count | Should -Be 2
        $diff[0].Status | Should -Be 'Different'
        ($diff.ReferenceValue + $diff.DifferenceValue) -join ' ' | Should -Match 'Comment:'
    }

    It 'shows the GPO comment (multi-line, escaped) and the setting comments on the GPO page' {
        $info = ConvertFrom-GPOReportXml -XmlText $script:CommentXml
        $info | Add-Member -NotePropertyName Settings -NotePropertyValue $script:Rows -Force
        $info | Add-Member -NotePropertyName Error -NotePropertyValue $null -Force
        $gpo = [pscustomobject]@{
            Id = '11111111-2222-3333-4444-555555555555'; DisplayName = 'C'; Description = "Line one`r`nLine <two>"
            Status = 'AllSettingsEnabled'; CreationTime = Get-Date; ModificationTime = Get-Date; Owner = 'F\Admins'
            WmiFilterName = $null; ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 0; UserVersionSysvol = 0
            SecurityFiltering = @('Authenticated Users')
        }
        $html = New-GPODocumentPage -Gpo $gpo -DomainName 'f.local' -ReportInfo $info -LinkRow @() -Metadata $null -CustomerName 'Contoso <AG>'
        $html | Should -Match 'Kommentar \(GPMC\)'
        $html | Should -Match 'Line one<br>Line &lt;two&gt;'
        $html | Should -Match 'Needed because of audit finding 42'
        $html | Should -Match '<th>Kommentar</th>'
        $html | Should -Match 'Contoso &lt;AG&gt;'
        $gpo.Description = ''
        (New-GPODocumentPage -Gpo $gpo -DomainName 'f.local' -ReportInfo $info -LinkRow @() -Metadata $null) | Should -Match 'kein Kommentar gepflegt'
    }
}

Describe 'Readable preference settings' {
    BeforeAll {
        # Structure of a real GPP "Folders" item as returned by Get-GPOReport.
        $script:FolderXml = @'
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>Prefs</Name>
  <Computer><Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q1="http://www.microsoft.com/GroupPolicy/Settings/Folders">
        <q1:Folders clsid="{77CC39E7-3D16-4f8f-AF86-ECOBBEE2C861}">
          <q1:Folder clsid="{07DA02F5-F9CD-4397-A550-4AE21B6B4BD3}" name="Install" status="Install" image="2" changed="2026-12-07 17:05:42" uid="{4E799FF5-D17A-4A05-A4AC-F745638A3D54}" desc="Folder Update" bypassErrors="1">
            <q1:GPOSettingOrder>1</q1:GPOSettingOrder>
            <q1:Properties action="U" path="C:\Install" readOnly="0" archive="1" hidden="0" deleteFolder="0"/>
          </q1:Folder>
          <q1:Folder clsid="{07DA02F5-F9CD-4397-A550-4AE21B6B4BD3}" name="Tools" status="Tools" image="0" changed="2026-12-07 17:06:00" uid="{AAAAAAAA-D17A-4A05-A4AC-F745638A3D54}">
            <q1:GPOSettingOrder>2</q1:GPOSettingOrder>
            <q1:Properties action="C" path="C:\Tools"/>
          </q1:Folder>
        </q1:Folders>
      </Extension>
      <Name>Folders</Name>
    </ExtensionData>
  </Computer>
  <User><Enabled>true</Enabled></User>
</GPO>
'@
        $script:PrefRows = @(Get-GPOSettingRow -XmlText $script:FolderXml)
    }

    It 'creates one named row per preference item instead of one blob per collection' {
        $script:PrefRows.Count | Should -Be 2
        $script:PrefRows.Setting | Should -Be @('Folder: Install', 'Folder: Tools')
        $script:PrefRows[0].Category | Should -Be 'Einstellungen (Preferences)'
        $script:PrefRows[0].Value | Should -Match 'action=U'
        $script:PrefRows[0].Lines.Count | Should -BeGreaterThan 5
    }

    It 'keeps the flat value as the basis of comparisons (a changed property is detected)' {
        $changedXml = $script:FolderXml -replace 'path="C:\\Install"', 'path="D:\Install"'
        $diff = @(Compare-GPOSettingRow -ReferenceRow $script:PrefRows -DifferenceRow @(Get-GPOSettingRow -XmlText $changedXml))
        $diff.Count | Should -Be 1
        $diff[0].Setting | Should -Be 'Folder: Install'
    }

    It 'shows readable key/value pairs without technical noise and translates actions and flags' {
        $detail = InModuleScope GPODocumentation -Parameters @{ Lines = $script:PrefRows[0].Lines } { @(ConvertTo-GPOSettingDetail -Line $Lines) }
        $keys = $detail.Key
        foreach ($noise in 'clsid', 'uid', 'image', 'changed', 'bypassErrors', 'GPOSettingOrder', 'status', 'name') { $keys | Should -Not -Contain $noise }
        ($detail | Where-Object Key -eq 'path').Value | Should -Be 'C:\Install'
        ($detail | Where-Object Key -eq 'action').Value | Should -Be 'Aktualisieren (U)'
        ($detail | Where-Object Key -eq 'archive').Value | Should -Be 'Ja'
        ($detail | Where-Object Key -eq 'hidden').Value | Should -Be 'Nein'
        ($detail | Where-Object Key -eq 'desc').Value | Should -Be 'Folder Update'
    }

    It 'keeps keys of administrative templates and security settings readable' {
        $lines = 'State=Enabled', 'EditText/Name=Path', 'EditText/Value=C:\Temp', 'SettingNumber=14', 'Type=Password'
        $detail = InModuleScope GPODocumentation -Parameters @{ Lines = $lines } { @(ConvertTo-GPOSettingDetail -Line $Lines) }
        ($detail | Where-Object Key -eq 'State').Value | Should -Be 'Enabled'
        ($detail | Where-Object Key -eq 'EditText/Value').Value | Should -Be 'C:\Temp'
        ($detail | Where-Object Key -eq 'SettingNumber').Value | Should -Be '14'
        ($detail | Where-Object Key -eq 'Type').Value | Should -Be 'Password'
    }

    It 'renders the preference as separate lines on the GPO page' {
        $info = ConvertFrom-GPOReportXml -XmlText $script:FolderXml
        $info | Add-Member -NotePropertyName Settings -NotePropertyValue $script:PrefRows -Force
        $info | Add-Member -NotePropertyName Error -NotePropertyValue $null -Force
        $gpo = [pscustomobject]@{
            Id = '11111111-2222-3333-4444-555555555555'; DisplayName = 'Prefs'; Description = ''
            Status = 'AllSettingsEnabled'; CreationTime = Get-Date; ModificationTime = Get-Date; Owner = 'F\Admins'
            WmiFilterName = $null; ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 0; UserVersionSysvol = 0
            SecurityFiltering = @('Authenticated Users')
        }
        $html = New-GPODocumentPage -Gpo $gpo -DomainName 'f.local' -ReportInfo $info -LinkRow @() -Metadata $null
        $html | Should -Match '<span class="muted">path:</span> C:\\Install'
        $html | Should -Match '<span class="muted">action:</span> Aktualisieren \(U\)'
        $html | Should -Match 'Folder: Install'
        $html | Should -Not -Match '77CC39E7'
        $html | Should -Not -Match 'GPOSettingOrder'
    }
}

Describe 'Registry values (registry.pol)' {
    BeforeAll {
        # Builds a registry.pol (PReg) file: header, then [key;value;type;size;data] entries in UTF-16LE.
        function New-PRegBytes {
            param([object[]]$Entry)
            $u = [System.Text.Encoding]::Unicode
            $list = [System.Collections.Generic.List[byte]]::new()
            $list.AddRange([byte[]](0x50, 0x52, 0x65, 0x67, 1, 0, 0, 0))
            $semi = [byte[]](0x3B, 0)
            foreach ($e in $Entry) {
                $list.AddRange([byte[]](0x5B, 0))
                $list.AddRange($u.GetBytes($e.Key + [char]0)); $list.AddRange($semi)
                $list.AddRange($u.GetBytes($e.Name + [char]0)); $list.AddRange($semi)
                $list.AddRange([System.BitConverter]::GetBytes([uint32]$e.Type)); $list.AddRange($semi)
                $list.AddRange([System.BitConverter]::GetBytes([uint32]$e.Data.Length)); $list.AddRange($semi)
                $list.AddRange([byte[]]$e.Data)
                $list.AddRange([byte[]](0x5D, 0))
            }
            , $list.ToArray()
        }
        function ConvertTo-PRegString($text) { , [System.Text.Encoding]::Unicode.GetBytes($text + [char]0) }

        $script:Entries = @(
            @{ Key = 'Software\Policies\Microsoft\Edge'; Name = 'HomepageLocation'; Type = 1; Data = (ConvertTo-PRegString 'https://intranet') }
            @{ Key = 'Software\Policies\Microsoft\Edge'; Name = 'BackgroundModeEnabled'; Type = 4; Data = [System.BitConverter]::GetBytes([uint32]0) }
            @{ Key = 'Software\Policies\Test'; Name = 'Multi'; Type = 7; Data = (ConvertTo-PRegString "one$([char]0)two$([char]0)") }
            @{ Key = 'Software\Policies\Test'; Name = 'Big'; Type = 11; Data = [System.BitConverter]::GetBytes([uint64]5000000000) }
            @{ Key = 'Software\Policies\Test'; Name = '**del.OldValue'; Type = 1; Data = (ConvertTo-PRegString ' ') }
            @{ Key = 'Software\Policies\Gone'; Name = '**DeleteKeys'; Type = 1; Data = (ConvertTo-PRegString ' ') }
            @{ Key = 'Software\Policies\Test'; Name = ''; Type = 3; Data = [byte[]](1, 2, 255) }
        )
        $script:Policies = Join-Path $TestDrive 'RegSysvol\corp.local\Policies'
        $gpoFolder = Join-Path $script:Policies '{AAAAAAAA-0000-0000-0000-00000000000A}'
        $null = New-Item -ItemType Directory -Path (Join-Path $gpoFolder 'Machine'), (Join-Path $gpoFolder 'User') -Force
        $script:MachinePol = Join-Path $gpoFolder 'Machine\registry.pol'
        [System.IO.File]::WriteAllBytes($script:MachinePol, (New-PRegBytes -Entry $script:Entries))
        [System.IO.File]::WriteAllBytes((Join-Path $gpoFolder 'User\registry.pol'), (New-PRegBytes -Entry @(
                    @{ Key = 'Software\Policies\Microsoft\Office'; Name = 'Level'; Type = 4; Data = [System.BitConverter]::GetBytes([uint32]3) })))
        $null = New-Item -ItemType Directory -Path (Join-Path $script:Policies '{BBBBBBBB-0000-0000-0000-00000000000B}') -Force
    }

    It 'parses strings, DWORD, QWORD, multi strings, binary and the delete markers' {
        $result = @(Get-GPORegistryPolicy -Path $script:MachinePol)
        $result.Count | Should -Be 7
        $edge = $result | Where-Object ValueName -eq 'HomepageLocation'
        $edge.Key | Should -Be 'Software\Policies\Microsoft\Edge'
        $edge.Type | Should -Be 'REG_SZ'
        $edge.Data | Should -Be 'https://intranet'
        $dword = $result | Where-Object ValueName -eq 'BackgroundModeEnabled'
        $dword.Type | Should -Be 'REG_DWORD'
        $dword.Data | Should -Be '0'
        ($result | Where-Object ValueName -eq 'Multi').Data | Should -Be 'one | two'
        ($result | Where-Object ValueName -eq 'Big').Data | Should -Be '5000000000'
        ($result | Where-Object { $_.Type -eq 'REG_BINARY' }).Data | Should -Be '01-02-FF'
        $long = Join-Path $TestDrive 'long.pol'
        [System.IO.File]::WriteAllBytes($long, (New-PRegBytes -Entry @(@{ Key = 'K'; Name = 'Blob'; Type = 3; Data = [byte[]](1..100) })))
        (Get-GPORegistryPolicy -Path $long).Data | Should -Match '^01-02-03.*20 \.\.\. \(100 bytes\)$'
        $deleted = $result | Where-Object ValueName -eq 'OldValue'
        $deleted.Action | Should -Be 'DeleteValue'
        ($result | Where-Object Action -eq 'DeleteKeys').Key | Should -Be 'Software\Policies\Gone'
        @($result | Where-Object Action -eq 'Set').Count | Should -Be 5
    }

    It 'rejects files that are not registry.pol and truncated files' {
        $bad = Join-Path $TestDrive 'bad.pol'
        Set-Content -LiteralPath $bad -Value 'not a policy file at all'
        { Get-GPORegistryPolicy -Path $bad } | Should -Throw '*not a registry.pol*'
        $truncated = Join-Path $TestDrive 'truncated.pol'
        $bytes = [System.IO.File]::ReadAllBytes($script:MachinePol)
        [System.IO.File]::WriteAllBytes($truncated, $bytes[0..40])
        { Get-GPORegistryPolicy -Path $truncated } | Should -Throw '*registry.pol*'
        { Get-GPORegistryPolicy -Path (Join-Path $TestDrive 'missing.pol') } | Should -Throw '*does not exist*'
    }

    It 'returns an empty file without entries' {
        $empty = Join-Path $TestDrive 'empty.pol'
        [System.IO.File]::WriteAllBytes($empty, [byte[]](0x50, 0x52, 0x65, 0x67, 1, 0, 0, 0))
        @(Get-GPORegistryPolicy -Path $empty).Count | Should -Be 0
    }

    It 'builds setting rows with hive, key, value name, type and data for both scopes' {
        $rows = @(Get-GPORegistrySettingRow -GpoId 'aaaaaaaa-0000-0000-0000-00000000000a' -PoliciesPath $script:Policies)
        $rows.Count | Should -Be 8
        $edge = $rows | Where-Object RegValueName -eq 'HomepageLocation'
        $edge.Scope | Should -Be 'Computer'
        $edge.Category | Should -Be 'Registry-Werte'
        $edge.Setting | Should -Be 'HKLM\Software\Policies\Microsoft\Edge\HomepageLocation'
        $edge.Value | Should -Be 'REG_SZ = https://intranet'
        $office = $rows | Where-Object RegHive -eq 'HKCU'
        $office.Scope | Should -Be 'User'
        $office.Setting | Should -Be 'HKCU\Software\Policies\Microsoft\Office\Level'
        ($rows | Where-Object RegValueName -eq 'OldValue').Value | Should -Be 'Delete value'
        ($rows | Where-Object RegType -eq 'DeleteKeys').Value | Should -Be 'Delete key'
    }

    It 'treats a GPO without registry.pol as empty but a missing GPO folder as an error' {
        @(Get-GPORegistrySettingRow -GpoId 'bbbbbbbb-0000-0000-0000-00000000000b' -PoliciesPath $script:Policies).Count | Should -Be 0
        { Get-GPORegistrySettingRow -GpoId 'cccccccc-0000-0000-0000-00000000000c' -PoliciesPath $script:Policies } | Should -Throw '*GPO folder not found*'
    }

    It 'finds the GPO id in a native report and reads its registry values' {
        $xml = '<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings"><Identifier><Identifier xmlns="http://schemas.microsoft.com/2004/10/gpo/types">{AAAAAAAA-0000-0000-0000-00000000000A}</Identifier><Domain>corp.local</Domain></Identifier><Name>X</Name></GPO>'
        Mock -ModuleName GPODocumentation Get-GPORegistrySettingRow { [pscustomobject]@{ Setting = "$GpoId|$PoliciesPath|$Source" } }
        $row = InModuleScope GPODocumentation -Parameters @{ Xml = $xml } { Get-GPOReportRegistryRow -XmlText $Xml -Domain 'corp.local' -Server 'dc1.corp.local' -Source 'Src' }
        $row.Setting | Should -Be 'AAAAAAAA-0000-0000-0000-00000000000A|\\dc1.corp.local\SYSVOL\corp.local\Policies|Src'
        $noId = '<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings"><Name>X</Name></GPO>'
        @(InModuleScope GPODocumentation -Parameters @{ Xml = $noId } { Get-GPOReportRegistryRow -XmlText $Xml -Domain 'corp.local' -Server 'dc1.corp.local' }).Count | Should -Be 0
    }

    It 'warns instead of failing when the registry values cannot be read for a comparison' {
        $xml = '<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings"><Identifier><Identifier>{AAAAAAAA-0000-0000-0000-00000000000A}</Identifier></Identifier></GPO>'
        Mock -ModuleName GPODocumentation Get-GPORegistrySettingRow { throw 'GPO folder not found: x' }
        $rows = @(InModuleScope GPODocumentation -Parameters @{ Xml = $xml } { Get-GPOReportRegistryRow -XmlText $Xml -Domain 'corp.local' -Server 'dc1' -WarningVariable w -WarningAction SilentlyContinue; $w })
        ($rows | Out-String) | Should -Match 'not part of the comparison'
    }

    It 'detects changed registry values in a comparison' {
        $ref = @(Get-GPORegistrySettingRow -GpoId 'aaaaaaaa-0000-0000-0000-00000000000a' -PoliciesPath $script:Policies)
        $dif = @($ref | ForEach-Object {
                $copy = $_.PSObject.Copy()
                if ($copy.RegValueName -eq 'HomepageLocation') { $copy.Value = 'REG_SZ = https://other' }
                $copy
            })
        $diff = @(Compare-GPOSettingRow -ReferenceRow $ref -DifferenceRow $dif)
        $diff.Count | Should -Be 1
        $diff[0].Setting | Should -Match 'HomepageLocation'
    }

    It 'renders a registry table with key, value name, type and data on the GPO page' {
        $rows = @(Get-GPORegistrySettingRow -GpoId 'aaaaaaaa-0000-0000-0000-00000000000a' -PoliciesPath $script:Policies)
        $info = ConvertFrom-GPOReportXml -XmlText '<GPO xmlns="http://www.microsoft.com/GroupPolicy/Settings"><Name>R</Name><Computer><Enabled>true</Enabled></Computer><User><Enabled>true</Enabled></User></GPO>'
        $info | Add-Member -NotePropertyName Settings -NotePropertyValue $rows -Force
        $info | Add-Member -NotePropertyName Error -NotePropertyValue $null -Force
        $gpo = [pscustomobject]@{
            Id = '11111111-2222-3333-4444-555555555555'; DisplayName = 'R'; Description = ''
            Status = 'AllSettingsEnabled'; CreationTime = Get-Date; ModificationTime = Get-Date; Owner = 'F\Admins'
            WmiFilterName = $null; ComputerVersionAD = 1; ComputerVersionSysvol = 1; UserVersionAD = 0; UserVersionSysvol = 0
            SecurityFiltering = @('Authenticated Users')
        }
        $html = New-GPODocumentPage -Gpo $gpo -DomainName 'f.local' -ReportInfo $info -LinkRow @() -Metadata $null
        $html | Should -Match 'Registry-Werte'
        $html | Should -Match '<th>Wertname</th>'
        $html | Should -Match 'HomepageLocation'
        $html | Should -Match 'https://intranet'
        $html | Should -Match '\(Default\)'
        $html | Should -Match 'gpsearch\.azurewebsites\.net'
    }

    It 'reads many GPOs in parallel on PowerShell 7 with the same result as sequentially and reports unreadable ones' -Skip:($PSVersionTable.PSVersion.Major -lt 7) {
        $ids = foreach ($n in 1..24) { 'dddddddd-0000-0000-0000-{0:D12}' -f $n }
        foreach ($gpoNumber in 1..24) {
            $folder = Join-Path $script:Policies ('{{{0}}}\Machine' -f $ids[$gpoNumber - 1])
            $null = New-Item -ItemType Directory -Path $folder -Force
            [System.IO.File]::WriteAllBytes((Join-Path $folder 'registry.pol'), (New-PRegBytes -Entry @(
                        @{ Key = 'Software\Policies\Bulk'; Name = "Value$gpoNumber"; Type = 4; Data = [System.BitConverter]::GetBytes([uint32]$gpoNumber) })))
        }
        $requested = @($ids) + 'dddddddd-0000-0000-0000-999999999999'
        $parallel = @(Get-GPORegistryRowBatch -GpoId $requested -PoliciesPath $script:Policies -ThrottleLimit 4)
        $sequential = @(Get-GPORegistryRowBatch -GpoId $requested -PoliciesPath $script:Policies -ThrottleLimit 1)
        $parallel.Count | Should -Be 25
        $sequential.Count | Should -Be 25
        foreach ($id in $ids) {
            $p = $parallel | Where-Object GpoId -eq $id
            $s = $sequential | Where-Object GpoId -eq $id
            $p.Error | Should -BeNullOrEmpty
            @($p.Row).Count | Should -Be 1
            $p.Row[0].Setting | Should -Be $s.Row[0].Setting
            $p.Row[0].Value | Should -Be $s.Row[0].Value
        }
        ($parallel | Where-Object GpoId -eq 'dddddddd-0000-0000-0000-999999999999').Error | Should -Match 'GPO folder not found'
    }

    It 'handles an empty GPO list and rejects an invalid throttle limit' {
        @(Get-GPORegistryRowBatch -GpoId @() -PoliciesPath $script:Policies).Count | Should -Be 0
        { Get-GPORegistryRowBatch -GpoId 'x' -PoliciesPath $script:Policies -ThrottleLimit 0 } | Should -Throw
    }
}

Describe 'Compare-GPOReportFile (offline)' {
    BeforeAll {
        function New-ReportXml($Name, $State) {
            "<?xml version=""1.0"" encoding=""utf-16""?><GPO xmlns=""http://www.microsoft.com/GroupPolicy/Settings""><Name>$Name</Name><Computer><Enabled>true</Enabled><ExtensionData><Extension xmlns:q1=""http://www.microsoft.com/GroupPolicy/Settings/Registry""><q1:Policy><q1:Name>Turn off X</q1:Name><q1:State>$State</q1:State><q1:Category>Windows Components/Foo</q1:Category></q1:Policy></Extension><Name>Registry</Name></ExtensionData></Computer><User><Enabled>true</Enabled></User></GPO>"
        }
        function New-BackupFolder($Name, $State, $Homepage) {
            $root = Join-Path $TestDrive "files\$Name"
            $machine = Join-Path $root 'DomainSysvol\GPO\Machine'
            $null = New-Item -ItemType Directory -Path $machine -Force
            Set-Content -LiteralPath (Join-Path $root 'gpreport.xml') -Value (New-ReportXml 'Baseline' $State) -Encoding Unicode
            # registry.pol with one REG_SZ value
            $u = [System.Text.Encoding]::Unicode
            $bytes = [System.Collections.Generic.List[byte]]::new()
            $bytes.AddRange([byte[]](0x50, 0x52, 0x65, 0x67, 1, 0, 0, 0))
            $data = $u.GetBytes($Homepage + [char]0)
            $semi = [byte[]](0x3B, 0)
            $bytes.AddRange([byte[]](0x5B, 0)); $bytes.AddRange($u.GetBytes('Software\Policies\Edge' + [char]0)); $bytes.AddRange($semi)
            $bytes.AddRange($u.GetBytes('HomepageLocation' + [char]0)); $bytes.AddRange($semi)
            $bytes.AddRange([System.BitConverter]::GetBytes([uint32]1)); $bytes.AddRange($semi)
            $bytes.AddRange([System.BitConverter]::GetBytes([uint32]$data.Length)); $bytes.AddRange($semi)
            $bytes.AddRange($data); $bytes.AddRange([byte[]](0x5D, 0))
            [System.IO.File]::WriteAllBytes((Join-Path $machine 'registry.pol'), $bytes.ToArray())
            $root
        }
        $script:OldFile = Join-Path $TestDrive 'files\old.xml'
        $script:NewFile = Join-Path $TestDrive 'files\new.xml'
        $null = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'files') -Force
        Set-Content -LiteralPath $script:OldFile -Value (New-ReportXml 'Baseline' 'Enabled') -Encoding Unicode
        Set-Content -LiteralPath $script:NewFile -Value (New-ReportXml 'Baseline' 'Disabled') -Encoding Unicode
        $script:BackupA = New-BackupFolder 'backupA' 'Enabled' 'https://intranet'
        $script:BackupB = New-BackupFolder 'backupB' 'Enabled' 'https://other'
    }

    It 'compares two report XML files without any domain access' {
        $result = @(Compare-GPOReportFile -ReferencePath $script:OldFile -DifferencePath $script:NewFile -Quiet)
        $result.Count | Should -Be 1
        $result[0].Setting | Should -Match 'Turn off X'
    }

    It 'compares backup folders including their registry values and can skip them' {
        $result = @(Compare-GPOReportFile -ReferencePath $script:BackupA -DifferencePath $script:BackupB -Quiet)
        $result.Count | Should -Be 1
        $result[0].Setting | Should -Match 'HomepageLocation'
        @(Compare-GPOReportFile -ReferencePath $script:BackupA -DifferencePath $script:BackupB -Quiet -SkipRegistryPol).Count | Should -Be 0
    }

    It 'compares a backup folder with a report file and writes HTML and CSV with the GPO names as labels' {
        $out = Join-Path $TestDrive 'files\out'
        $null = Compare-GPOReportFile -ReferencePath $script:BackupA -DifferencePath $script:NewFile -OutputPath $out -Quiet
        @(Get-ChildItem -Path $out -Filter 'GPOComparison_*.html').Count | Should -Be 1
        @(Get-ChildItem -Path $out -Filter 'GPOComparison_*.csv').Count | Should -Be 1
        (Get-Content -LiteralPath (Get-ChildItem -Path $out -Filter *.html).FullName -Raw) | Should -Match 'Baseline \(backupA\)'
    }

    It 'prints the console summary unless -Quiet is set' {
        $console = @(Compare-GPOReportFile -ReferencePath $script:OldFile -DifferencePath $script:NewFile 6>&1 |
                Where-Object { $_ -is [System.Management.Automation.InformationRecord] })
        $console.Count | Should -BeGreaterThan 0
    }

    It 'rejects missing paths, identical paths, folders without gpreport.xml and files that are not GPO reports' {
        { Compare-GPOReportFile -ReferencePath (Join-Path $TestDrive 'missing.xml') -DifferencePath $script:NewFile } | Should -Throw '*does not exist*'
        { Compare-GPOReportFile -ReferencePath $script:OldFile -DifferencePath $script:OldFile } | Should -Throw '*nothing to compare*'
        $empty = Join-Path $TestDrive 'files\emptyfolder'
        $null = New-Item -ItemType Directory -Path $empty -Force
        { Compare-GPOReportFile -ReferencePath $empty -DifferencePath $script:NewFile } | Should -Throw '*no gpreport.xml*'
        $text = Join-Path $TestDrive 'files\note.txt'
        Set-Content -LiteralPath $text -Value 'hello'
        { Compare-GPOReportFile -ReferencePath $text -DifferencePath $script:NewFile } | Should -Throw '*not a valid XML*'
        $other = Join-Path $TestDrive 'files\other.xml'
        Set-Content -LiteralPath $other -Value '<Root><Name>x</Name></Root>'
        { Compare-GPOReportFile -ReferencePath $other -DifferencePath $script:NewFile } | Should -Throw '*not a GPO report*'
    }
}

Describe 'Change origin (replication metadata and event 5136)' {
    BeforeAll {
        # Stubs for machines without RSAT / without Get-WinEvent so the commands can be mocked.
        $script:Stubbed = [System.Collections.Generic.List[string]]::new()
        if (-not (Get-Command Get-ADReplicationAttributeMetadata -ErrorAction SilentlyContinue)) {
            function global:Get-ADReplicationAttributeMetadata { [CmdletBinding()] param($Object, $Server, [string[]]$Properties, $Credential, [switch]$ShowAllLinkedValues) }
            $script:Stubbed.Add('Get-ADReplicationAttributeMetadata')
        }
        if (-not (Get-Command Get-WinEvent -ErrorAction SilentlyContinue)) {
            function global:Get-WinEvent { [CmdletBinding()] param($LogName, $ComputerName, $Credential, $MaxEvents, $FilterXPath) }
            $script:Stubbed.Add('Get-WinEvent')
        }
        $global:ChangeOriginFake = @{
            Calls = [System.Collections.Generic.List[string]]::new()
            Fail  = $false
            Events = @()
        }
        Mock -ModuleName GPODocumentation Get-ADReplicationAttributeMetadata {
            $global:ChangeOriginFake.Calls.Add("$Object|$($Properties -join ',')")
            if ($global:ChangeOriginFake.Fail) { throw 'Insufficient access rights' }
            [pscustomobject]@{
                AttributeName = @($Properties)[0]
                LastOriginatingChangeTime = [datetime]'2026-12-07 10:12:30'
                LastOriginatingChangeDirectoryServerIdentity = 'CN=NTDS Settings,CN=DC2,CN=Servers,CN=Site1,CN=Sites,CN=Configuration,DC=corp,DC=local'
            }
        }
        Mock -ModuleName GPODocumentation Get-WinEvent {
            $global:ChangeOriginFake.Query = $FilterXPath
            $global:ChangeOriginFake.Computer = $ComputerName
            $global:ChangeOriginFake.Events
        }
        function New-FakeEvent($ObjectDn, $Attribute, $User, $Domain) {
            $xml = '<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><EventData>' +
            "<Data Name=""ObjectDN"">$ObjectDn</Data><Data Name=""AttributeLDAPDisplayName"">$Attribute</Data>" +
            "<Data Name=""SubjectUserName"">$User</Data><Data Name=""SubjectDomainName"">$Domain</Data></EventData></Event>"
            $event = [pscustomobject]@{ Xml = $xml }
            $event | Add-Member -MemberType ScriptMethod -Name ToXml -Value { $this.Xml }
            $event
        }
        $script:GpoDn = 'CN={AAAAAAAA-0000-0000-0000-000000000001},CN=Policies,CN=System,DC=corp,DC=local'
        $script:NewChange = {
            param($Type, $GpoId = 'aaaaaaaa-0000-0000-0000-000000000001', $Target = '')
            InModuleScope GPODocumentation -Parameters @{ Type = $Type; GpoId = $GpoId; Target = $Target } {
                New-GPOChange -Type $Type -GpoId $GpoId -GpoName 'A' -Target $Target
            }
        }
    }

    AfterAll {
        foreach ($name in $script:Stubbed) { Remove-Item -Path "Function:\$name" -ErrorAction SilentlyContinue }
        Remove-Variable -Name ChangeOriginFake -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:ChangeOriginFake.Calls.Clear()
        $global:ChangeOriginFake.Fail = $false
        $global:ChangeOriginFake.Events = @()
    }

    It 'reads time and originating DC from the replication metadata' {
        $origin = InModuleScope GPODocumentation { Get-GPOChangeOrigin -DistinguishedName 'CN=x' -Attribute 'versionNumber' -Server 'dc1.corp.local' }
        $origin.ChangedOnDc | Should -Be 'DC2'
        $origin.ChangedAt | Should -Be ([datetime]'2026-12-07 10:12:30')
    }

    It 'fills time and DC for GPO and link changes, skips removed GPOs and queries each object and attribute once' {
        $changes = @(
            (& $script:NewChange 'SettingsChanged'), (& $script:NewChange 'SettingsChanged'),
            (& $script:NewChange 'LinkChanged' -Target 'OU=Clients,DC=corp,DC=local'), (& $script:NewChange 'GpoRemoved'),
            (& $script:NewChange 'Initial')
        )
        $result = @(InModuleScope GPODocumentation -Parameters @{ Changes = $changes } {
                Add-GPOChangeOrigin -Change $Changes -Domain 'corp.local' -Server 'dc1.corp.local'
            })
        $result.Count | Should -Be 5
        $result[0].ChangedAt | Should -Be '2026-12-07 10:12'
        $result[0].ChangedOnDc | Should -Be 'DC2'
        $result[0].ChangedBy | Should -BeNullOrEmpty
        $result[2].ChangedOnDc | Should -Be 'DC2'
        $result[3].ChangedAt | Should -BeNullOrEmpty
        $result[4].ChangedAt | Should -BeNullOrEmpty
        $global:ChangeOriginFake.Calls.Count | Should -Be 2
        $global:ChangeOriginFake.Calls | Should -Contain "$($script:GpoDn)|versionNumber"
        $global:ChangeOriginFake.Calls | Should -Contain 'OU=Clients,DC=corp,DC=local|gPLink'
    }

    It 'never stops the documentation when the metadata cannot be read, it warns once' {
        $global:ChangeOriginFake.Fail = $true
        $changes = @((& $script:NewChange 'SettingsChanged'), (& $script:NewChange 'StatusChanged'))
        $output = @(InModuleScope GPODocumentation -Parameters @{ Changes = $changes } {
                Add-GPOChangeOrigin -Change $Changes -Domain 'corp.local' -Server 'dc1.corp.local'
            } 3>&1)
        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        $records = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] })
        $records.Count | Should -Be 2
        (@($records | ForEach-Object { $_.ChangedAt }) -join '') | Should -Be ''
        $warnings.Count | Should -Be 1
        $warnings[0].Message | Should -Match 'Insufficient access rights'
    }

    It 'limits the number of metadata queries per run' {
        $changes = @(1..4 | ForEach-Object { & $script:NewChange 'SettingsChanged' ('aaaaaaaa-0000-0000-0000-00000000000{0}' -f $_) })
        $null = InModuleScope GPODocumentation -Parameters @{ Changes = $changes } {
            Add-GPOChangeOrigin -Change $Changes -Domain 'corp.local' -Server 'dc1.corp.local' -MaxLookup 2 -WarningAction SilentlyContinue
        }
        $global:ChangeOriginFake.Calls.Count | Should -Be 2
    }

    It 'finds the account in event 5136 on the originating DC, case-insensitively, with a narrow time window' {
        $global:ChangeOriginFake.Events = @(
            (New-FakeEvent 'CN={BBBBBBBB-0000-0000-0000-000000000002},CN=Policies,CN=System,DC=corp,DC=local' 'versionNumber' 'other' 'CORP'),
            (New-FakeEvent $script:GpoDn.ToLowerInvariant() 'VERSIONNUMBER' 'jan.admin' 'CORP')
        )
        $actor = InModuleScope GPODocumentation -Parameters @{ Dn = $script:GpoDn } {
            Get-GPOChangeActor -ObjectDn $Dn -Attribute versionNumber -ComputerName 'dc2.corp.local' -Time ([datetime]'2026-12-07 10:12:30')
        }
        $actor.Actor | Should -Be 'CORP\jan.admin'
        $global:ChangeOriginFake.Computer | Should -Be 'dc2.corp.local'
        $global:ChangeOriginFake.Query | Should -Match 'EventID=5136'
        # the module converts the local change time to UTC, so the expected window depends on the time zone of the machine
        $changeUtc = ([datetime]'2026-12-07 10:12:30').ToUniversalTime()
        $from = $changeUtc.AddSeconds(-120).ToString("yyyy-MM-dd'T'HH:mm:ss.000'Z'", [cultureinfo]::InvariantCulture)
        $to = $changeUtc.AddSeconds(120).ToString("yyyy-MM-dd'T'HH:mm:ss.000'Z'", [cultureinfo]::InvariantCulture)
        $global:ChangeOriginFake.Query | Should -Match ([regex]::Escape("@SystemTime>='$from'"))
        $global:ChangeOriginFake.Query | Should -Match ([regex]::Escape("@SystemTime<='$to'"))
    }

    It 'explains why no account was found instead of guessing' {
        $actor = InModuleScope GPODocumentation -Parameters @{ Dn = $script:GpoDn } {
            Get-GPOChangeActor -ObjectDn $Dn -Attribute versionNumber -ComputerName 'dc2.corp.local' -Time (Get-Date)
        }
        $actor.Actor | Should -BeNullOrEmpty
        $global:ChangeOriginFake.Events = @((New-FakeEvent 'CN=other' 'versionNumber' 'x' 'CORP'))
        $actor = InModuleScope GPODocumentation -Parameters @{ Dn = $script:GpoDn } {
            Get-GPOChangeActor -ObjectDn $Dn -Attribute versionNumber -ComputerName 'dc2.corp.local' -Time (Get-Date)
        }
        $actor.Reason | Should -Match 'no event 5136 for this object'
    }

    It 'resolves the account for changes with -ResolveChangedBy and reports "nicht ermittelbar" otherwise' {
        $global:ChangeOriginFake.Events = @((New-FakeEvent $script:GpoDn 'versionNumber' 'jan.admin' 'CORP'))
        $changes = @((& $script:NewChange 'SettingsChanged'), (& $script:NewChange 'StatusChanged'))
        $result = @(InModuleScope GPODocumentation -Parameters @{ Changes = $changes } {
                Add-GPOChangeOrigin -Change $Changes -Domain 'corp.local' -Server 'dc1.corp.local' -ResolveChangedBy -WarningAction SilentlyContinue
            })
        $result[0].ChangedBy | Should -Be 'CORP\jan.admin'
        $result[1].ChangedBy | Should -Match '^nicht ermittelbar \(no event 5136 for this object and attribute'
    }

    It 'rejects -ResolveChangedBy together with -SkipChangeOrigin' {
        { New-GPODocumentation -OutputPath $TestDrive -ResolveChangedBy -SkipChangeOrigin } | Should -Throw '*-SkipChangeOrigin*'
    }

    It 'shows time, DC and account in the change log rows and tolerates old logs without these columns' {
        $old = [pscustomobject]@{ Date = '2026-01-01 10:00'; Type = 'GpoAdded'; GpoId = 'x'; GpoName = 'A'; Target = ''; Detail = ''; RecordedBy = 'F\a' }
        $new = [pscustomobject]@{ Date = '2026-12-07 10:15'; Type = 'SettingsChanged'; GpoId = 'x'; GpoName = 'A'; Target = ''; Detail = 'd'; RecordedBy = 'F\a'
            ChangedAt = '2026-12-07 10:12'; ChangedOnDc = 'DC2'; ChangedBy = 'CORP\jan' }
        $rows = InModuleScope GPODocumentation -Parameters @{ Old = $old; New = $new } { @((Format-ChangeRow -Change $Old), (Format-ChangeRow -Change $New)) }
        $rows[0][-1] | Should -Be ''
        $rows[1][-1] | Should -Be '2026-12-07 10:12 / DC2 / CORP\jan'
    }
}

        Describe 'Notifications (webhooks and ticket systems)' {
            BeforeAll {
                $global:NotifyFake = @{ Calls = 0; Fail = 0; Status = $null; Uri = $null; Headers = $null; Body = $null; ContentType = $null }
                Mock -ModuleName GPODocumentation Invoke-RestMethod {
                    $global:NotifyFake.Calls++
                    $global:NotifyFake.Uri = $Uri
                    $global:NotifyFake.Headers = $Headers
                    $global:NotifyFake.ContentType = $ContentType
                    $global:NotifyFake.Body = [System.Text.Encoding]::UTF8.GetString($Body)
                    if ($global:NotifyFake.Fail -gt 0) {
                        $global:NotifyFake.Fail--
                        $ex = [System.Exception]::new("request to $Uri failed")
                        if ($global:NotifyFake.Status) { $ex | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = $global:NotifyFake.Status }) }
                        throw $ex
                    }
                    [pscustomobject]@{ result = [pscustomobject]@{ number = 'INC0012345' } }
                }
                $script:Domain = Join-Path $TestDrive 'notify\corp.local'
                $script:RunPath = Join-Path $script:Domain '20261207-120000'
                $null = New-Item -ItemType Directory -Path $script:RunPath -Force
                $script:Secret = 'https://hooks.example.com/services/T000/B000/secret-token'

                function New-NotifyResult {
                    param([object[]]$Change = @(), [object[]]$Finding = @())
                    [pscustomobject]@{
                        Domain = 'corp.local'; Forest = 'corp.local'; DomainController = 'dc1.corp.local'; RunPath = $script:RunPath
                        IndexPath = (Join-Path $script:RunPath 'index.html'); GpoCount = 4; FindingCount = $Finding.Count
                        DurationSeconds = 8.4; Findings = $Finding; Changes = $Change
                    }
                }
                function New-NotifyChange {
                    param($Type = 'SettingsChanged', $Gpo = 'Baseline <1>')
                    [pscustomobject]@{
                        Date = '2026-12-07 12:04'; Type = $Type; GpoId = 'g1'; GpoName = $Gpo; Target = 'OU=Server,DC=corp,DC=local'; Detail = 'Order 1 -> 2'
                        RecordedBy = 'CORP\svc'; ChangedAt = '2026-12-07 12:03'; ChangedOnDc = 'DC1'; ChangedBy = 'CORP\jan'
                    }
                }
                function New-NotifyFinding {
                    param($Code = 'CpasswordFound', $Gpo = 'Legacy', $Id = 'g9')
                    [pscustomobject]@{ GpoName = $Gpo; Code = $Code; Finding = 'GPP cpassword in SYSVOL'; GpoId = $Id }
                }
                $script:Notice = {
                    param($Result, $Parameters = @{})
                    InModuleScope GPODocumentation -Parameters @{ Result = $Result; Parameters = $Parameters } { New-GPONotice -Result $Result @Parameters }
                }
                $script:Payload = {
                    param($Notice, $Format, $Option = @{})
                    InModuleScope GPODocumentation -Parameters @{ Notice = $Notice; Format = $Format; Option = $Option } {
                        New-GPONotificationPayload -Notice $Notice -Format $Format -Option $Option
                    }
                }
                $script:Full = New-NotifyResult -Change @((New-NotifyChange), (New-NotifyChange -Type LinkChanged -Gpo 'Edge')) -Finding @(
                    (New-NotifyFinding), (New-NotifyFinding -Code NoComment -Gpo 'Other' -Id 'g8'))
            }

            AfterAll { Remove-Variable -Name NotifyFake -Scope Global -ErrorAction SilentlyContinue }

            BeforeEach {
                $global:NotifyFake.Calls = 0
                $global:NotifyFake.Fail = 0
                $global:NotifyFake.Status = $null
                Remove-Item -Path (Join-Path $script:Domain 'State') -Recurse -Force -ErrorAction SilentlyContinue
            }

            It 'builds nothing when there are only the initial record and uncritical findings' {
                $result = New-NotifyResult -Change @([pscustomobject]@{ Type = 'Initial'; Date = 'x' }) -Finding @(New-NotifyFinding -Code NoComment)
                & $script:Notice $result | Should -BeNullOrEmpty
                (& $script:Notice (New-NotifyResult) @{ NotifyOn = 'Always' }).Title | Should -Match 'no changes'
        (& $script:Notice $result @{ NotifyOn = 'Always' }).Title | Should -Match '1 new finding'
                (& $script:Notice $result @{ NotifyOn = 'Findings' }).FindingCount | Should -Be 1
            }

            It 'reports changes and new critical findings with severity, counts and a readable text' {
                $notice = & $script:Notice $script:Full
                $notice.Severity | Should -Be 'critical'
                $notice.Title | Should -Be 'GPO documentation corp.local: 2 change(s), 1 new finding(s) (1 critical)'
                $notice.FindingCount | Should -Be 1
                $notice.Text | Should -Match '- 2026-12-07 12:04 SettingsChanged: Baseline <1> - OU=Server,DC=corp,DC=local - Order 1 -> 2 \[2026-12-07 12:03 / DC1 / CORP\\jan\]'
                $notice.Text | Should -Match '- CpasswordFound: Legacy - GPP cpassword in SYSVOL'
                $notice.Text | Should -Match 'Report: .*index\.html'
                $notice.Text | Should -Not -Match 'NoComment'
            }

            It 'limits the listed items and says how many more exist' {
                $many = @(1..30 | ForEach-Object { New-NotifyChange -Gpo "GPO $_" })
                $notice = & $script:Notice (New-NotifyResult -Change $many) @{ MaxItem = 5 }
                $notice.Text | Should -Match '\.\.\. and 25 more \(see ChangeLog\.csv\)'
                @($notice.Lines | Where-Object { $_ -like '- 2026*' }).Count | Should -Be 5
            }

            It 'builds a generic JSON with machine readable changes and findings' {
                $notice = & $script:Notice $script:Full
                $json = (& $script:Payload $notice 'Generic') | ConvertTo-Json -Depth 8 | ConvertFrom-Json
                $json.tool | Should -Be 'GPODocumentation'
                $json.severity | Should -Be 'critical'
                @($json.changes).Count | Should -Be 2
                $json.changes[0].changedBy | Should -Be 'CORP\jan'
                $json.findings[0].code | Should -Be 'CpasswordFound'
                $json.domain | Should -Be 'corp.local'
            }

            It 'builds the format specific bodies' {
                $notice = & $script:Notice $script:Full
                $slack = & $script:Payload $notice 'Slack'
                $slack.text | Should -Match '^\*GPO documentation corp\.local'
                $slack.text | Should -Match 'Baseline &lt;1&gt;'
                $teams = & $script:Payload $notice 'Teams'
                $teams.type | Should -Be 'message'
                $teams.attachments[0].contentType | Should -Be 'application/vnd.microsoft.card.adaptive'
                $teams.attachments[0].content.type | Should -Be 'AdaptiveCard'
                $teams.attachments[0].content.body[0].color | Should -Be 'Attention'
                $snow = & $script:Payload $notice 'ServiceNow' @{ assignment_group = 'Windows Server'; category = 'Software' }
                $snow.short_description.Length | Should -BeLessOrEqual 160
                $snow.urgency | Should -Be '1'
                $snow.assignment_group | Should -Be 'Windows Server'
                $snow.description | Should -Match 'CpasswordFound'
                $jira = & $script:Payload $notice 'Jira' @{ ProjectKey = 'OPS'; IssueType = 'Incident'; Priority = 'High' }
                $jira.fields.project.key | Should -Be 'OPS'
                $jira.fields.issuetype.name | Should -Be 'Incident'
                $jira.fields.priority.name | Should -Be 'High'
                $jira.fields.labels | Should -Contain 'gpo-documentation'
                $pd = & $script:Payload $notice 'PagerDuty' @{ RoutingKey = 'R0UT1NG' }
                $pd.routing_key | Should -Be 'R0UT1NG'
                $pd.event_action | Should -Be 'trigger'
                $pd.payload.severity | Should -Be 'critical'
                $pd.dedup_key | Should -Be 'gpodoc-corp.local-20261207-120000'
                $og = & $script:Payload $notice 'Opsgenie' @{ Tags = 'ad', 'gpo' }
                $og.message.Length | Should -BeLessOrEqual 130
                $og.priority | Should -Be 'P1'
                $og.tags | Should -Contain 'gpo'
                $splunk = & $script:Payload $notice 'Splunk' @{ Index = 'ad_audit' }
                $splunk.sourcetype | Should -Be '_json'
                $splunk.index | Should -Be 'ad_audit'
                $splunk.event.title | Should -Match 'corp\.local'
            }

            It 'rejects missing mandatory options for Jira and PagerDuty' {
                $notice = & $script:Notice $script:Full
                { & $script:Payload $notice 'Jira' } | Should -Throw '*ProjectKey*'
                { & $script:Payload $notice 'PagerDuty' } | Should -Throw '*RoutingKey*'
            }

            It 'sends UTF-8 JSON with the default headers and returns the response of the ticket system' {
                $out = $script:Full | Send-GPODocumentationNotification -Uri $script:Secret -Format ServiceNow -Option @{ assignment_group = 'Win' }
                $out.Sent | Should -BeTrue
                $out.Response.result.number | Should -Be 'INC0012345'
                $global:NotifyFake.Uri | Should -Be $script:Secret
                $global:NotifyFake.ContentType | Should -Be 'application/json; charset=utf-8'
                $global:NotifyFake.Headers['Accept'] | Should -Be 'application/json'
                ($global:NotifyFake.Body | ConvertFrom-Json).assignment_group | Should -Be 'Win'
            }

            It 'uses basic authentication for a credential and passes custom headers' {
                $credential = [pscredential]::new('api.user', (ConvertTo-SecureString 'p@ss word' -AsPlainText -Force))
                $null = $script:Full | Send-GPODocumentationNotification -Uri $script:Secret -Credential $credential -Header @{ 'X-Env' = 'prod' }
                $expected = 'Basic ' + [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes('api.user:p@ss word'))
                $global:NotifyFake.Headers['Authorization'] | Should -Be $expected
                $global:NotifyFake.Headers['X-Env'] | Should -Be 'prod'
                $null = $script:Full | Send-GPODocumentationNotification -Uri $script:Secret -Credential $credential -Header @{ Authorization = 'Bearer token' }
                $global:NotifyFake.Headers['Authorization'] | Should -Be 'Bearer token'
            }

            It 'masks the PagerDuty routing key in the returned payload but sends it' {
                $out = $script:Full | Send-GPODocumentationNotification -Uri 'https://events.pagerduty.com/v2/enqueue' -Format PagerDuty -Option @{ RoutingKey = 'R0UT1NG' }
                $out.Payload | Should -Not -Match 'R0UT1NG'
                $out.Payload | Should -Match '"routing_key":"\*\*\*"'
                $global:NotifyFake.Body | Should -Match 'R0UT1NG'
            }

            It 'does not report the same finding again, but reports it again after it was resolved or with -Repeat' {
                $result = New-NotifyResult -Finding @(New-NotifyFinding)
                ($result | Send-GPODocumentationNotification -Uri $script:Secret).Sent | Should -BeTrue
                $again = $result | Send-GPODocumentationNotification -Uri $script:Secret
                $again.Sent | Should -BeFalse
                $again.Reason | Should -Be 'nothing to report'
                ($result | Send-GPODocumentationNotification -Uri $script:Secret -Repeat).Sent | Should -BeTrue
                $global:NotifyFake.Calls | Should -Be 2
                # finding resolved in a later run: the state forgets it, so a returning finding is reported again
                $null = (New-NotifyResult) | Send-GPODocumentationNotification -Uri $script:Secret
                ($result | Send-GPODocumentationNotification -Uri $script:Secret).Sent | Should -BeTrue
            }

            It 'keeps the state per destination and never writes the URL into the state' {
                $result = New-NotifyResult -Finding @(New-NotifyFinding)
                $null = $result | Send-GPODocumentationNotification -Uri $script:Secret
                ($result | Send-GPODocumentationNotification -Uri 'https://other.example.com/hook').Sent | Should -BeTrue
                $files = @(Get-ChildItem -Path (Join-Path $script:Domain 'State') -Filter 'Notifications-*.json')
                $files.Count | Should -Be 2
                ($files | Get-Content -Raw) -join '' | Should -Not -Match 'secret-token|hooks\.example\.com'
            }

            It 'sends nothing with -WhatIf and does not remember anything' {
                $result = New-NotifyResult -Finding @(New-NotifyFinding)
                $out = $result | Send-GPODocumentationNotification -Uri $script:Secret -WhatIf
                $out.Sent | Should -BeFalse
                $out.Reason | Should -Match 'WhatIf'
                $out.Payload | Should -Match 'CpasswordFound'
                $global:NotifyFake.Calls | Should -Be 0
                ($result | Send-GPODocumentationNotification -Uri $script:Secret).Sent | Should -BeTrue
            }

            It 'sends an empty report with -NotifyOn Always' {
                $out = (New-NotifyResult) | Send-GPODocumentationNotification -Uri $script:Secret -NotifyOn Always
                $out.Sent | Should -BeTrue
                $out.Severity | Should -Be 'info'
            }

            It 'requires https and a valid URL' {
                { $script:Full | Send-GPODocumentationNotification -Uri 'http://hooks.example.com/x' } | Should -Throw '*uses http*'
                { $script:Full | Send-GPODocumentationNotification -Uri 'not a url' } | Should -Throw '*not a valid*'
                ($script:Full | Send-GPODocumentationNotification -Uri 'http://hooks.example.com/x' -AllowHttp).Sent | Should -BeTrue
            }

            It 'rejects an object that is not the result of New-GPODocumentation' {
                { Send-GPODocumentationNotification -Result ([pscustomobject]@{ A = 1 }) -Uri $script:Secret } | Should -Throw '*result object*'
            }

            It 'retries after network errors and server errors' {
                $global:NotifyFake.Fail = 2
                $out = $script:Full | Send-GPODocumentationNotification -Uri $script:Secret -RetryDelaySeconds 0
                $out.Sent | Should -BeTrue
                $out.Reason | Should -Match 'after 2 retry'
                $global:NotifyFake.Calls | Should -Be 3
                $global:NotifyFake.Calls = 0
                $global:NotifyFake.Fail = 1
                $global:NotifyFake.Status = 503
                ($script:Full | Send-GPODocumentationNotification -Uri $script:Secret -RetryDelaySeconds 0).Sent | Should -BeTrue
            }

            It 'does not retry client errors, reports a non-terminating error without the secret URL and remembers nothing' {
                $global:NotifyFake.Fail = 5
                $global:NotifyFake.Status = 401
                $result = New-NotifyResult -Finding @(New-NotifyFinding)
                $out = $result | Send-GPODocumentationNotification -Uri $script:Secret -RetryDelaySeconds 0 -ErrorAction SilentlyContinue -ErrorVariable sendError
                $out.Sent | Should -BeFalse
                $out.Reason | Should -Match '^failed: request to <webhook hooks\.example\.com> failed'
                $out.Reason | Should -Not -Match 'secret-token'
                @($sendError | Where-Object { "$_" -like 'Notification to*' }).Count | Should -Be 1
        ($sendError | Where-Object { "$_" -like 'Notification to*' } | ForEach-Object { "$_" }) | Should -Not -Match 'secret-token'
        $global:Error | Where-Object { "$($_.Exception.Message)" -match 'secret-token' } | Should -BeNullOrEmpty
                $global:NotifyFake.Calls | Should -Be 1
                $global:NotifyFake.Fail = 0
                ($result | Send-GPODocumentationNotification -Uri $script:Secret).Sent | Should -BeTrue
            }
        }
