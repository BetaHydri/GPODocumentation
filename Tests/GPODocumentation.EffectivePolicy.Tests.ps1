BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

    # Stubs with the real signature for machines without RSAT (build agents).
    $script:CreatedStubs = [System.Collections.Generic.List[string]]::new()
    foreach ($commandName in 'Get-ADComputer', 'Get-ADUser') {
        if (Get-Command -Name $commandName -ErrorAction SilentlyContinue) { continue }
        . ([scriptblock]::Create("function global:$commandName { [CmdletBinding()] param([object]`$Identity, [object]`$LDAPFilter, [object]`$Properties, [object]`$Server) }"))
        $script:CreatedStubs.Add($commandName)
    }

    function New-TestPermission {
        param($Sid, $Name, $Permission = 'GpoApply', [bool]$Denied = $false)
        [pscustomobject]@{ Sid = $Sid; Name = $Name; Permission = $Permission; Denied = $Denied }
    }
    function New-TestGpo {
        param($Id, $Name, $Status = 'AllSettingsEnabled', $Permission = $null, $WmiFilterName = $null, $WmiFilterId = $null)
        if ($null -eq $Permission) { $Permission = @(New-TestPermission -Sid 'S-1-5-11' -Name 'Authenticated Users') }
        [pscustomobject]@{
            Id = $Id; DisplayName = $Name; Status = $Status; Permissions = @($Permission)
            WmiFilterName = $WmiFilterName; WmiFilterId = $WmiFilterId
        }
    }
    function New-TestOrderRow {
        param($Target, $Precedence, $Id, $Name, $LinkedAt = $Target, $Enforced = 'False')
        [pscustomobject]@{ Target = $Target; Precedence = $Precedence; GpoId = $Id; GpoName = $Name; LinkedAt = $LinkedAt; LinkOrder = 1; Enforced = $Enforced }
    }
}

AfterAll {
    foreach ($commandName in $script:CreatedStubs) { Remove-Item -Path "Function:\$commandName" -ErrorAction SilentlyContinue }
    Remove-GPODocumentationTestFunction
}

Describe 'ConvertFrom-GPOWmiFilterRule' {
    It 'reads namespace and query of a single rule' {
        $rule = @(ConvertFrom-GPOWmiFilterRule -Text '1;3;10;57;WQL;root\CIMv2;select * from Win32_OperatingSystem where ProductType = "3";')
        $rule.Count | Should -Be 1
        $rule[0].Namespace | Should -Be 'root\CIMv2'
        $rule[0].Query | Should -Be 'select * from Win32_OperatingSystem where ProductType = "3"'
    }

    It 'reads several rules and returns nothing for an empty value' {
        $text = '1;3;10;40;WQL;root\CIMv2;select * from Win32_Foo;10;45;WQL;root\cimv2\sub;select * from Win32_Bar where A = 1;'
        $rule = @(ConvertFrom-GPOWmiFilterRule -Text $text)
        $rule.Count | Should -Be 2
        $rule[1].Namespace | Should -Be 'root\cimv2\sub'
        $rule[1].Query | Should -Be 'select * from Win32_Bar where A = 1'
        @(ConvertFrom-GPOWmiFilterRule -Text '').Count | Should -Be 0
    }
}

Describe 'Test-GPOSecurityFilter' {
    It 'applies when a SID of the computer has Apply and nothing is denied' {
        $permission = @(New-TestPermission -Sid 'S-1-5-11' -Name 'Authenticated Users')
        (Test-GPOSecurityFilter -Permission $permission -Sid 'S-1-5-11', 'S-1-5-21-1-2-3-1000').Applies | Should -BeTrue
    }

    It 'does not apply when the computer is not in the filtering group' {
        $permission = @(New-TestPermission -Sid 'S-1-5-21-1-2-3-2001' -Name 'Server Group')
        $result = Test-GPOSecurityFilter -Permission $permission -Sid 'S-1-5-11'
        $result.Applies | Should -BeFalse
        $result.Reason | Should -Match 'computer is not in the security filtering'
        (Test-GPOSecurityFilter -Permission $permission -Sid 'S-1-5-11' -Kind User).Reason | Should -Match 'user is not in'
    }

    It 'lets a deny entry win over an allow entry and ignores Edit rights without Apply' {
        $permission = @(
            (New-TestPermission -Sid 'S-1-5-11' -Name 'Authenticated Users'),
            (New-TestPermission -Sid 'S-1-5-21-1-2-3-2002' -Name 'Excluded' -Denied $true)
        )
        $result = Test-GPOSecurityFilter -Permission $permission -Sid 'S-1-5-11', 'S-1-5-21-1-2-3-2002'
        $result.Applies | Should -BeFalse
        $result.Reason | Should -Match 'denied for Excluded'
        $editOnly = @(New-TestPermission -Sid 'S-1-5-11' -Name 'Authenticated Users' -Permission 'GpoEdit')
        (Test-GPOSecurityFilter -Permission $editOnly -Sid 'S-1-5-11').Applies | Should -BeFalse
    }

    It 'treats a custom permission level as uncertain instead of not applying' {
        $custom = @(New-TestPermission -Sid 'S-1-5-21-1-2-3-2003' -Name 'Admins' -Permission 'GpoCustom')
        $result = Test-GPOSecurityFilter -Permission $custom -Sid 'S-1-5-21-1-2-3-2003'
        $result.Applies | Should -BeTrue
        $result.Certain | Should -BeFalse
        $result.Reason | Should -Match 'Custom permissions for Admins'
        (Test-GPOSecurityFilter -Permission $custom -Sid 'S-1-5-11').Applies | Should -BeFalse
        (Test-GPOSecurityFilter -Permission $custom -Sid 'S-1-5-21-1-2-3-2003').Certain | Should -BeFalse
    }

    It 'prefers a certain Apply entry over a custom one' {
        $permission = @(
            (New-TestPermission -Sid 'S-1-5-21-1-2-3-2003' -Name 'Admins' -Permission 'GpoCustom'),
            (New-TestPermission -Sid 'S-1-5-11' -Name 'Authenticated Users')
        )
        (Test-GPOSecurityFilter -Permission $permission -Sid 'S-1-5-21-1-2-3-2003', 'S-1-5-11').Certain | Should -BeTrue
    }
}

Describe 'Get-GPOComputerContext and Get-GPOUserContext' {
    It 'collects the token groups and adds Everyone and Authenticated Users for a computer' {
        # Like AD: tokenGroups is only returned for a base search (-Identity), never for an LDAP filter search.
        Mock Get-ADComputer {
            if ($LDAPFilter -and $Properties -contains 'tokenGroups') { throw 'The requested search operation is only supported for base searches' }
            $object = [pscustomobject]@{
                Name = 'SRV1'; DNSHostName = 'srv1.f.local'; DistinguishedName = 'CN=SRV1,OU=Server,DC=f,DC=local'
                SID = 'S-1-5-21-1-2-3-1000'; OperatingSystem = 'Windows Server 2022'; PrimaryGroupID = 515
            }
            if ($Identity) { $object | Add-Member -NotePropertyName tokenGroups -NotePropertyValue @('S-1-5-21-1-2-3-515', 'S-1-5-21-1-2-3-3000') }
            $object
        } -ModuleName GPODocumentation
        $context = Get-GPOComputerContext -ComputerName 'srv1.f.local' -Domain 'f.local'
        $context.Name | Should -Be 'SRV1'
        $context.IsDomainController | Should -BeFalse
        $context.Sid | Should -Contain 'S-1-5-11'
        $context.Sid | Should -Contain 'S-1-5-21-1-2-3-3000'
        $context.Sid | Should -Contain 'S-1-5-21-1-2-3-1000'
        Should -Invoke Get-ADComputer -ModuleName GPODocumentation -ParameterFilter { $LDAPFilter -like '*(name=srv1)*(dNSHostName=srv1.f.local)*' }
        Should -Invoke Get-ADComputer -ModuleName GPODocumentation -Times 2 -Exactly -Because 'one search to find the object, one base read for tokenGroups'
    }

    It 'escapes LDAP special characters and fails clearly for an unknown computer or user' {
        Mock Get-ADComputer { @() } -ModuleName GPODocumentation
        { Get-GPOComputerContext -ComputerName 'a*)(objectClass=*' } | Should -Throw '*was not found*'
        Should -Invoke Get-ADComputer -ModuleName GPODocumentation -ParameterFilter { $LDAPFilter -notlike '*a*)(objectClass=**' -and $LDAPFilter -like '*\2a\29\28*' }
        Mock Get-ADUser { @() } -ModuleName GPODocumentation
        { Get-GPOUserContext -UserName 'nobody' } | Should -Throw '*was not found*'
    }

    It 'collects the token groups of a user' {
        Mock Get-ADUser {
            if ($LDAPFilter -and $Properties -contains 'tokenGroups') { throw 'The requested search operation is only supported for base searches' }
            $object = [pscustomobject]@{
                SamAccountName = 'jdoe'; DistinguishedName = 'CN=John Doe,OU=Staff,DC=f,DC=local'; SID = 'S-1-5-21-1-2-3-1105'
            }
            if ($Identity) { $object | Add-Member -NotePropertyName tokenGroups -NotePropertyValue @('S-1-5-21-1-2-3-513', 'S-1-5-21-1-2-3-4000') }
            $object
        } -ModuleName GPODocumentation
        $context = Get-GPOUserContext -UserName 'jdoe@f.local'
        $context.Name | Should -Be 'jdoe'
        $context.Sid | Should -Contain 'S-1-5-21-1-2-3-4000'
        $context.Sid | Should -Contain 'S-1-5-11'
    }
}

Describe 'Get-GPOEffectivePolicy' {
    BeforeAll {
        $script:Gpo = @(
            (New-TestGpo -Id 'a1' -Name 'Servers' -Permission @(New-TestPermission -Sid 'S-1-5-21-1-2-3-3000' -Name 'Server Group'))
            (New-TestGpo -Id 'c3' -Name 'Default Domain Policy')
        )
        $script:Containers = @(
            [pscustomobject]@{
                Scope = 'Domain'; Name = 'f.local'; DistinguishedName = 'DC=f,DC=local'; ParentDistinguishedName = $null; BlockInheritance = $false
                Links = @([pscustomobject]@{ GpoId = 'c3'; GpoName = 'Default Domain Policy'; Order = 1; Enabled = $true; Enforced = $false }); ReadError = $null
            }
            [pscustomobject]@{
                Scope = 'OU'; Name = 'Server'; DistinguishedName = 'OU=Server,DC=f,DC=local'; ParentDistinguishedName = 'DC=f,DC=local'; BlockInheritance = $false
                Links = @([pscustomobject]@{ GpoId = 'a1'; GpoName = 'Servers'; Order = 1; Enabled = $true; Enforced = $false }); ReadError = $null
            }
        )
    }

    It 'resolves computers and users from AD and reports why a filtered GPO does not apply' {
        Mock Get-Module { [pscustomobject]@{ Name = 'x' } } -ModuleName GPODocumentation -ParameterFilter { $ListAvailable }
        Mock Import-Module { } -ModuleName GPODocumentation
        Mock Resolve-GPOTarget { [pscustomobject]@{ Domain = 'f.local'; Server = 'dc1.f.local'; Forest = 'f.local'; NetBiosName = 'F'; DomainSid = 'S-1-5-21-1-2-3'; Source = 'test' } } -ModuleName GPODocumentation
        Mock Get-GPOInventory { $script:Gpo } -ModuleName GPODocumentation
        Mock Get-GPOContainerInventory { $script:Containers } -ModuleName GPODocumentation
        Mock Get-GPOWmiFilterInventory { @() } -ModuleName GPODocumentation
        Mock Get-GPOComputerContext {
            [pscustomobject]@{ Name = 'SRV1'; DnsHostName = 'srv1.f.local'; DistinguishedName = 'CN=SRV1,OU=Server,DC=f,DC=local'; Sid = @('S-1-5-11') }
        } -ModuleName GPODocumentation
        Mock Get-GPOUserContext {
            [pscustomobject]@{ Name = 'jdoe'; DnsHostName = ''; DistinguishedName = 'CN=jdoe,OU=Server,DC=f,DC=local'; Sid = @('S-1-5-11', 'S-1-5-21-1-2-3-3000') }
        } -ModuleName GPODocumentation

        $rows = @(Get-GPOEffectivePolicy -Computer 'SRV1' -User 'jdoe')
        $computerRow = $rows | Where-Object { $_.Scope -eq 'Computer' -and $_.GpoId -eq 'a1' }
        $computerRow.State | Should -Be 'NotApplied'
        $computerRow.Reason | Should -Match 'not in the security filtering'
        ($rows | Where-Object { $_.Scope -eq 'Computer' -and $_.GpoId -eq 'c3' }).Precedence | Should -Be 1
        ($rows | Where-Object { $_.Scope -eq 'User' -and $_.GpoId -eq 'a1' }).State | Should -Be 'Applied'

        $applied = @(Get-GPOEffectivePolicy -Computer 'SRV1' -OnlyApplied)
        $applied.Count | Should -Be 1
        $applied[0].GpoName | Should -Be 'Default Domain Policy'
    }

    It 'requires a computer or a user' {
        { Get-GPOEffectivePolicy } | Should -Throw '*at least one*'
    }
}

Describe 'Get-GPOAppliedPolicy' {
    BeforeAll {
        $script:DomainDn = 'DC=f,DC=local'
        $script:ServerDn = 'OU=Server,DC=f,DC=local'
        $script:Dn = @($script:DomainDn, $script:ServerDn, 'OU=Empty,OU=Server,DC=f,DC=local')
        $script:Order = @(
            (New-TestOrderRow -Target $script:ServerDn -Precedence 1 -Id 'a1' -Name 'Server hardening')
            (New-TestOrderRow -Target $script:ServerDn -Precedence 2 -Id 'b2' -Name 'Filtered' -LinkedAt $script:ServerDn)
            (New-TestOrderRow -Target $script:ServerDn -Precedence 3 -Id 'c3' -Name 'Default Domain Policy' -LinkedAt $script:DomainDn)
            (New-TestOrderRow -Target $script:DomainDn -Precedence 1 -Id 'c3' -Name 'Default Domain Policy')
        )
        $script:Computer = [pscustomobject]@{
            Name = 'SRV1'; DnsHostName = 'srv1.f.local'; DistinguishedName = 'CN=SRV1,OU=Server,DC=f,DC=local'
            Sid = @('S-1-1-0', 'S-1-5-11', 'S-1-5-21-1-2-3-1000')
        }
        $script:Inventory = @(
            (New-TestGpo -Id 'a1' -Name 'Server hardening')
            (New-TestGpo -Id 'b2' -Name 'Filtered' -Permission @(New-TestPermission -Sid 'S-1-5-21-1-2-3-3000' -Name 'Workstations'))
            (New-TestGpo -Id 'c3' -Name 'Default Domain Policy')
        )
    }

    It 'drops GPOs the computer is not allowed to apply and numbers the remaining ones again' {
        $result = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $script:Inventory)
        $result.Count | Should -Be 3
        ($result | Where-Object GpoId -eq 'b2').State | Should -Be 'NotApplied'
        ($result | Where-Object GpoId -eq 'b2').Precedence | Should -Be 0
        ($result | Where-Object GpoId -eq 'c3').Precedence | Should -Be 2
    }

    It 'applies a GPO filtered to a group only to members of that group (nested membership comes from the token)' {
        $member = [pscustomobject]@{
            Name = 'SRV2'; DnsHostName = ''; DistinguishedName = 'CN=SRV2,OU=Server,DC=f,DC=local'
            Sid = @('S-1-5-11', 'S-1-5-21-1-2-3-3000')
        }
        $result = @(Get-GPOAppliedPolicy -Principal $member -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $script:Inventory)
        ($result | Where-Object GpoId -eq 'b2').State | Should -Be 'Applied'
        ($result | Where-Object GpoId -eq 'b2').Reason | Should -Match 'Workstations'
    }

    It 'evaluates the user configuration for a user and ignores a disabled computer configuration' {
        $user = [pscustomobject]@{ Name = 'jdoe'; DnsHostName = ''; DistinguishedName = 'CN=John,OU=Server,DC=f,DC=local'; Sid = @('S-1-5-11') }
        $inventory = @(
            (New-TestGpo -Id 'a1' -Name 'Server hardening' -Status 'ComputerSettingsDisabled')
            (New-TestGpo -Id 'b2' -Name 'Filtered' -Status 'UserSettingsDisabled')
            (New-TestGpo -Id 'c3' -Name 'Default Domain Policy')
        )
        $computerRows = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory)
        ($computerRows | Where-Object GpoId -eq 'a1').State | Should -Be 'NotApplied'
        $userRows = @(Get-GPOAppliedPolicy -Principal $user -Scope User -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory)
        ($userRows | Where-Object GpoId -eq 'a1').State | Should -Be 'Applied'
        ($userRows | Where-Object GpoId -eq 'b2').Reason | Should -Match 'user configuration'
        $userRows[0].Scope | Should -Be 'User'
        $userRows[0].Principal | Should -Be 'jdoe'
    }

    It 'does not apply a GPO whose computer configuration is disabled' {
        $inventory = @($script:Inventory | Where-Object Id -ne 'a1') + (New-TestGpo -Id 'a1' -Name 'Server hardening' -Status 'AllSettingsDisabled')
        $result = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory)
        ($result | Where-Object GpoId -eq 'a1').State | Should -Be 'NotApplied'
        ($result | Where-Object GpoId -eq 'a1').Reason | Should -Match 'disabled'
    }

    It 'uses the closest container of a computer in CN=Computers and the model of the domain root' {
        $computer = [pscustomobject]@{ Name = 'PC9'; DnsHostName = ''; DistinguishedName = 'CN=PC9,CN=Computers,DC=f,DC=local'; Sid = @('S-1-5-11') }
        $result = @(Get-GPOAppliedPolicy -Principal $computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $script:Inventory)
        $result.Count | Should -Be 1
        $result[0].GpoName | Should -Be 'Default Domain Policy'
    }

    It 'marks a WMI filter as Conditional without evaluation and never silently drops the GPO' {
        $inventory = @(
            (New-TestGpo -Id 'a1' -Name 'Server hardening' -WmiFilterName 'Servers only' -WmiFilterId 'f1')
            (New-TestGpo -Id 'c3' -Name 'Default Domain Policy')
        )
        $filter = @([pscustomobject]@{ Id = 'f1'; Name = 'Servers only'; Description = ''; Rule = @([pscustomobject]@{ Namespace = 'root\cimv2'; Query = 'select * from Win32_OperatingSystem' }) })
        $result = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory -WmiFilter $filter)
        ($result | Where-Object GpoId -eq 'a1').State | Should -Be 'Conditional'
        ($result | Where-Object GpoId -eq 'a1').Reason | Should -Match 'was not evaluated'
        ($result | Where-Object GpoId -eq 'a1').Precedence | Should -Be 1
    }

    It 'evaluates the WMI filter on the computer: no match = not applied, query error = Conditional' {
        $inventory = @(
            (New-TestGpo -Id 'a1' -Name 'Server hardening' -WmiFilterName 'Servers only' -WmiFilterId 'f1')
            (New-TestGpo -Id 'c3' -Name 'Default Domain Policy')
        )
        $filter = @([pscustomobject]@{ Id = 'f1'; Name = 'Servers only'; Description = ''; Rule = @([pscustomobject]@{ Namespace = 'root\cimv2'; Query = 'select * from Win32_OperatingSystem' }) })
        Mock Get-CimInstance { @() } -ModuleName GPODocumentation
        $none = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory -WmiFilter $filter -EvaluateWmi)
        ($none | Where-Object GpoId -eq 'a1').State | Should -Be 'NotApplied'
        Mock Get-CimInstance { throw 'RPC server unavailable' } -ModuleName GPODocumentation
        $failed = @(Get-GPOAppliedPolicy -Principal $script:Computer -EffectiveOrder $script:Order -ContainerDn $script:Dn -Inventory $inventory -WmiFilter $filter -EvaluateWmi)
        ($failed | Where-Object GpoId -eq 'a1').State | Should -Be 'Conditional'
        ($failed | Where-Object GpoId -eq 'a1').Reason | Should -Match 'RPC server unavailable'
    }
}
