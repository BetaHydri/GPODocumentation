#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Tests for -ReadSystemState of the security benchmark: parsing of the secedit and auditpol output, the comparison of the system with the
# GPO result and the report. The fixtures follow real exports of a German and an English system (identifiers anonymized). Nothing here
# needs administrator rights, a domain or RSAT.

BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

    function New-TestSettingRow {
        param($Setting, $Value, $Category = 'Sicherheitseinstellungen', $Scope = 'Computer', $Extension = 'Security')
        [pscustomobject]@{ Scope = $Scope; Category = $Category; Extension = $Extension; Setting = $Setting; Value = $Value; Comment = '' }
    }
    function New-TestExpect {
        param($Operator, $Value = $null, $Values = @(), $Min = $null, $Max = $null, [bool]$AllowZero = $false, [bool]$NotZero = $false, $Allowed = @(), $Required = @(), $Forbidden = @())
        [pscustomobject]@{ Profiles = @('P'); Operator = $Operator; Value = $Value; Values = @($Values); Min = $Min; Max = $Max; AllowZero = $AllowZero; NotZero = $NotZero; Allowed = @($Allowed); Required = @($Required); Forbidden = @($Forbidden); Reference = '' }
    }
    function New-TestRule {
        param($Id, $Key, $Expect, $Roles = @('DomainController', 'MemberServer'), $Severity = 'Medium', [bool]$DomainLevelOnly = $false, $Category = 'Cat', $MatchType = 'Registry')
        [pscustomobject]@{
            Id = $Id; Title = "Title $Id"; Category = $Category; Roles = $Roles; Severity = $Severity; DomainLevelOnly = $DomainLevelOnly
            MatchType = $MatchType; Key = $Key; Expect = @($Expect); Remediation = ''; Reference = ''; Origin = 'test'
        }
    }
    function New-TestPolicyRow {
        param($Id, $Name, $Precedence, $State = 'Applied', $LinkedAt = 'OU=Domain Controllers,DC=f,DC=local')
        [pscustomobject]@{ Computer = 'x'; Precedence = $Precedence; GpoId = $Id; GpoName = $Name; LinkedAt = $LinkedAt; Enforced = 'False'; State = $State; Reason = '' }
    }

    $script:Inf = @'
[Unicode]
Unicode=yes
[System Access]
MinimumPasswordLength = 14
PasswordComplexity = 1
NewAdministratorName = "Administrator"
EnableGuestAccount = 0
[Event Audit]
AuditSystemEvents = 0
[Kerberos Policy]
MaxTicketAge = 10
[Registry Values]
MACHINE\System\CurrentControlSet\Control\Lsa\NoLMHash=4,1
[Privilege Rights]
SeNetworkLogonRight = *S-1-1-0,*S-1-5-32-544
SeInteractiveLogonRight = Gast,*S-1-5-32-544,Unbekannt
SeDenyNetworkLogonRight = Gast
[Version]
signature="$CHICAGO$"
Revision=1
'@
    $script:AuditGerman = @'
Computername,Richtlinienziel,Unterkategorie,Unterkategorie-GUID,Aufnahmeeinstellung,Ausschlusseinstellung,Einstellungswert
PC1,System,Andere Systemereignisse,{0CCE9214-69AE-11D9-BED3-505054503030},Erfolg und Fehler,,3
PC1,System,Sicherheitsstatusaenderung,{0CCE9210-69AE-11D9-BED3-505054503030},Erfolg,,1
PC1,System,IPSEC-Treiber,{0CCE9213-69AE-11D9-BED3-505054503030},Keine Ueberwachung,,0
PC1,,Option:CrashOnAuditFail,,Deaktiviert,,0
'@
    $script:AuditEnglish = @'
Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value
DC1,System,IPsec Driver,{0CCE9213-69AE-11D9-BED3-505054503030},No Auditing,,0
DC1,System,Security State Change,{0CCE9210-69AE-11D9-BED3-505054503030},Success,,1
DC1,System,Logon,{0CCE9215-69AE-11D9-BED3-505054503030},Failure,,2
DC1,,Option:FullPrivilegeAuditing,,Disabled,,0
'@
}

Describe 'ConvertFrom-GPOAuditpol' {
    It 'reads the GUID and the numeric value of a German export without looking at any text' {
        $map = ConvertFrom-GPOAuditpol -Text $script:AuditGerman
        $map.Count | Should -Be 3
        $map['audit:{0cce9214-69ae-11d9-bed3-505054503030}'].Value | Should -Be 3
        $map['audit:{0cce9210-69ae-11d9-bed3-505054503030}'].Value | Should -Be 1
        $map['audit:{0cce9213-69ae-11d9-bed3-505054503030}'].Value | Should -Be 0
        $map['audit:{0cce9214-69ae-11d9-bed3-505054503030}'].Kind | Should -Be 'Audit'
    }

    It 'gives the same keys for an English export' {
        $map = ConvertFrom-GPOAuditpol -Text $script:AuditEnglish
        $map.Count | Should -Be 3
        $map['audit:{0cce9215-69ae-11d9-bed3-505054503030}'].Value | Should -Be 2
        @($map.Keys | Sort-Object) | Should -Be @(
            'audit:{0cce9210-69ae-11d9-bed3-505054503030}', 'audit:{0cce9213-69ae-11d9-bed3-505054503030}', 'audit:{0cce9215-69ae-11d9-bed3-505054503030}')
    }

    It 'matches the key of an audit rule of the catalog and an empty text gives no settings' {
        $rule = New-TestRule 'AU-1' 'audit:{0cce9210-69ae-11d9-bed3-505054503030}' (New-TestExpect AuditFlags 'Success') -MatchType 'Audit'
        (ConvertFrom-GPOAuditpol -Text $script:AuditGerman).ContainsKey($rule.Key) | Should -BeTrue
        (ConvertFrom-GPOAuditpol -Text '').Count | Should -Be 0
    }
}

Describe 'ConvertFrom-GPOSecedit' {
    It 'reads account policy as account and system access settings and the Kerberos policy' {
        $map = ConvertFrom-GPOSecedit -Text $script:Inf
        $map['account:minimumpasswordlength'].Value | Should -Be 14
        $map['sys:passwordcomplexity'].Value | Should -Be 1
        $map['account:passwordcomplexity'].Kind | Should -Be 'Account'
        $map['sys:newadministratorname'].Value | Should -Be 'Administrator'
        $map['account:maxticketage'].Value | Should -Be 10
        $map.ContainsKey('sys:maxticketage') | Should -BeFalse -Because 'the Kerberos policy is not a system access setting'
        $map.Keys | Where-Object { $_ -like 'reg:*' } | Should -BeNullOrEmpty -Because 'registry values come from the live registry, not from the template section'
    }

    It 'reads user rights with SIDs, resolves names with the map of the system and keeps unknown names' {
        $sidMap = @([pscustomobject]@{ Name = 'Gast'; Sid = 'S-1-5-21-1-2-3-501' })
        $map = ConvertFrom-GPOSecedit -Text $script:Inf -SidMap $sidMap
        $network = $map['right:senetworklogonright']
        $network.Kind | Should -Be 'Right'
        $network.Members | Should -Be @('S-1-1-0', 'S-1-5-32-544')
        $network.MemberNames | Should -Be @('Everyone', 'Administrators')
        $map['right:seinteractivelogonright'].Members | Should -Be @('S-1-5-21-1-2-3-501', 'S-1-5-32-544', 'Unbekannt')
        $map['right:sedenynetworklogonright'].Members | Should -Be @('S-1-5-21-1-2-3-501')
        $map.ContainsKey('right:sedebugprivilege') | Should -BeFalse -Because 'a privilege that is not listed has no member'
    }

    It 'lets the expectations of the benchmark judge the parsed settings' {
        $map = ConvertFrom-GPOSecedit -Text $script:Inf -SidMap @([pscustomobject]@{ Name = 'Gast'; Sid = 'S-1-5-21-1-2-3-501' })
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect AtLeast 14) -Setting $map['account:minimumpasswordlength']).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersInclude -Required '*-501') -Setting $map['right:sedenynetworklogonright']).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersOnly -Allowed 'S-1-5-32-544') -Setting $map['right:senetworklogonright']).Pass | Should -BeFalse
    }
}

Describe 'Get-GPOSystemStateRequest and ConvertTo-GPOSystemState' {
    It 'asks only for the registry values and services that the rules need' {
        $rule = @(
            (New-TestRule 'A' 'reg:hklm\software\policies\x\valuea' (New-TestExpect Equals 1))
            (New-TestRule 'B' 'reg:hklm\software\policies\x\valuea' (New-TestExpect Equals 2))
            (New-TestRule 'C' 'service:spooler' (New-TestExpect Equals 'Disabled') -MatchType 'Service')
            (New-TestRule 'D' 'account:minimumpasswordlength' (New-TestExpect AtLeast 14) -MatchType 'Account')
        )
        $request = Get-GPOSystemStateRequest -Rule $rule
        @($request.Registry).Count | Should -Be 1
        $request.Registry[0].SubKey | Should -Be 'software\policies\x'
        $request.Registry[0].ValueName | Should -Be 'valuea'
        @($request.Service) | Should -Be @('spooler')
    }

    It 'turns the raw data of the collector into settings with the keys of the GPO settings' {
        $raw = [pscustomobject]@{
            Secedit = $script:Inf; Audit = $script:AuditEnglish; SidMap = @()
            Registry = @(
                [pscustomobject]@{ Key = 'reg:hklm\software\x\a'; Found = $true; Kind = 'DWord'; Value = 1 }
                [pscustomobject]@{ Key = 'reg:hklm\software\x\b'; Found = $true; Kind = 'String'; Value = 'text' }
                [pscustomobject]@{ Key = 'reg:hklm\software\x\missing'; Found = $false; Kind = ''; Value = $null }
            )
            Service = @([pscustomobject]@{ Name = 'Spooler'; StartMode = 'Auto' }, [pscustomobject]@{ Name = 'Fax'; StartMode = 'Disabled' })
        }
        $map = ConvertTo-GPOSystemState -Raw $raw
        $map['reg:hklm\software\x\a'].Value | Should -Be 1
        $map['reg:hklm\software\x\b'].Value | Should -Be 'text'
        $map.ContainsKey('reg:hklm\software\x\missing') | Should -BeFalse
        $map['service:spooler'].Value | Should -Be 'Automatic'
        $map['service:fax'].Value | Should -Be 'Disabled'
        $map['audit:{0cce9210-69ae-11d9-bed3-505054503030}'].Value | Should -Be 1
        $map['account:minimumpasswordlength'].Value | Should -Be 14
    }
}

Describe 'Get-GPOSystemState' {
    It 'returns the normalized settings of a remote computer' {
        Mock -ModuleName GPODocumentation Invoke-Command {
            [pscustomobject]@{ Secedit = "[System Access]`r`nMinimumPasswordLength = 14`r`n"; Audit = ''; SidMap = @(); Registry = @(); Service = @() }
        }
        $state = Get-GPOSystemState -ComputerName 'srv-remote01.corp.local' -Rule @()
        $state.Ok | Should -BeTrue
        $state.Computer | Should -Be 'srv-remote01'
        $state.Setting['account:minimumpasswordlength'].Value | Should -Be 14
        Should -Invoke -ModuleName GPODocumentation Invoke-Command -Times 1 -ParameterFilter { $ComputerName -eq 'srv-remote01.corp.local' -and -not $Credential }
    }

    It 'passes a credential to the remoting connection' {
        Mock -ModuleName GPODocumentation Invoke-Command { [pscustomobject]@{ Secedit = ''; Audit = ''; SidMap = @(); Registry = @(); Service = @() } }
        $credential = [pscredential]::new('corp\admin', (ConvertTo-SecureString 'x' -AsPlainText -Force))
        $null = Get-GPOSystemState -ComputerName 'srv-remote01' -Rule @() -Credential $credential
        Should -Invoke -ModuleName GPODocumentation Invoke-Command -Times 1 -ParameterFilter { $Credential.UserName -eq 'corp\admin' }
    }

    It 'reports a failure instead of throwing so the other computers can continue' {
        Mock -ModuleName GPODocumentation Invoke-Command { throw 'Access is denied.' }
        $state = Get-GPOSystemState -ComputerName 'srv-remote02' -Rule @()
        $state.Ok | Should -BeFalse
        $state.Error | Should -Match 'Access is denied'
        $state.Setting.Count | Should -Be 0
    }
}

Describe 'Add-GPOBenchmarkSystemResult' {
    BeforeAll {
        $script:Rules = @(
            (New-TestRule 'R-A' 'reg:hklm\software\x\a' (New-TestExpect Equals 1) -Severity High)
            (New-TestRule 'R-B' 'reg:hklm\software\x\b' (New-TestExpect Equals 1) -Severity High)
            (New-TestRule 'R-C' 'reg:hklm\software\x\c' (New-TestExpect Equals 1) -Severity Medium)
            (New-TestRule 'R-D' 'reg:hklm\software\x\d' (New-TestExpect Equals 1) -Severity Low)
            (New-TestRule 'R-RIGHT' 'right:sedebugprivilege' (New-TestExpect MembersEmpty) -Severity Medium -MatchType 'Right')
        )
        # The GPOs set A and B correctly and C wrongly; D and the right are not configured.
        $script:Settings = @{
            'a' = @(
                (New-TestSettingRow 'HKLM\Software\X\A' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol'),
                (New-TestSettingRow 'HKLM\Software\X\B' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol'),
                (New-TestSettingRow 'HKLM\Software\X\C' 'REG_DWORD = 0' 'Registry-Werte' -Extension 'registry.pol')
            )
        }
        $script:Target = [pscustomobject]@{ Name = 'SRV01'; Kind = 'Computer'; Role = 'MemberServer'; Basis = 'b' }
        $script:GpoRow = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P')
        $script:State = [pscustomobject]@{
            Ok = $true; Error = ''
            Setting = @{
                'reg:hklm\software\x\a' = (New-GPOBenchmarkSetting -Key 'reg:hklm\software\x\a' -Kind 'Registry' -Value 1)
                'reg:hklm\software\x\b' = (New-GPOBenchmarkSetting -Key 'reg:hklm\software\x\b' -Kind 'Registry' -Value 0)
                'reg:hklm\software\x\c' = (New-GPOBenchmarkSetting -Key 'reg:hklm\software\x\c' -Kind 'Registry' -Value 1)
            }
        }
    }

    It 'compares the GPO view with the view of the system' {
        $rows = @(Add-GPOBenchmarkSystemResult -Result $script:GpoRow -State $script:State -Rule $script:Rules -TargetName 'SRV01')
        $rows.Count | Should -Be 5
        $a = $rows | Where-Object RuleId -eq 'R-A'
        $a.SystemStatus | Should -Be 'Pass'
        $a.Consistency | Should -Be 'Confirmed'
        $b = $rows | Where-Object RuleId -eq 'R-B'
        $b.Status | Should -Be 'Pass'
        $b.SystemStatus | Should -Be 'Fail'
        $b.SystemActual | Should -Be '0'
        $b.Consistency | Should -Be 'Drift' -Because 'the GPO sets the value but the system does not have it'
        ($rows | Where-Object RuleId -eq 'R-C').Consistency | Should -Be 'SystemBetter'
        $d = $rows | Where-Object RuleId -eq 'R-D'
        $d.SystemStatus | Should -Be 'NotConfigured'
        $d.SystemActual | Should -Be '(not set on the system)'
        $d.Consistency | Should -Be 'Gap'
    }

    It 'treats a user right that the system does not list as assigned to no one' {
        $rows = @(Add-GPOBenchmarkSystemResult -Result $script:GpoRow -State $script:State -Rule $script:Rules -TargetName 'SRV01')
        $right = $rows | Where-Object RuleId -eq 'R-RIGHT'
        $right.SystemStatus | Should -Be 'Pass'
        $right.SystemActual | Should -Be 'No one'
    }

    It 'turns a failed system check with a documented deviation into Accepted' {
        $deviation = @([pscustomobject]@{ RuleId = 'R-B'; Target = 'SRV01'; Profile = '*'; Reason = 'Legacy'; ApprovedBy = ''; ExpiresOn = $null; Expired = $false })
        $rows = @(Add-GPOBenchmarkSystemResult -Result $script:GpoRow -State $script:State -Rule $script:Rules -Deviation $deviation -TargetName 'SRV01')
        ($rows | Where-Object RuleId -eq 'R-B').SystemStatus | Should -Be 'Accepted'
    }

    It 'marks every row as not read when the system could not be read and keeps the GPO result' {
        $failed = [pscustomobject]@{ Ok = $false; Error = 'WinRM cannot connect'; Setting = @{} }
        $rows = @(Add-GPOBenchmarkSystemResult -Result $script:GpoRow -State $failed -Rule $script:Rules -TargetName 'SRV01')
        $rows | ForEach-Object { $_.SystemStatus | Should -Be 'NotRead' }
        $rows[0].SystemActual | Should -Be 'not read: WinRM cannot connect'
        $rows[0].Consistency | Should -Be ''
        ($rows | Where-Object RuleId -eq 'R-A').Status | Should -Be 'Pass'
    }
}

Describe 'System score, files and report' {
    BeforeAll {
        $rules = @(
            (New-TestRule 'R-A' 'reg:hklm\software\x\a' (New-TestExpect Equals 1) -Severity High -Category 'Cat A')
            (New-TestRule 'R-B' 'reg:hklm\software\x\b' (New-TestExpect Equals 1) -Severity High -Category 'Cat A')
        )
        $settings = @{
            'a' = @(
                (New-TestSettingRow 'HKLM\Software\X\A' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol'),
                (New-TestSettingRow 'HKLM\Software\X\B' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol')
            )
        }
        $state = [pscustomobject]@{
            Ok = $true; Error = ''
            Setting = @{
                'reg:hklm\software\x\a' = (New-GPOBenchmarkSetting -Key 'reg:hklm\software\x\a' -Kind 'Registry' -Value 1)
                'reg:hklm\software\x\b' = (New-GPOBenchmarkSetting -Key 'reg:hklm\software\x\b' -Kind 'Registry' -Value 0)
            }
        }
        $target = [pscustomobject]@{ Name = 'SRV01'; Kind = 'Computer'; Role = 'MemberServer'; Basis = 'Basis' }
        $plain = @(Invoke-GPOBenchmarkTarget -Target $target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $settings -Rule $rules -Profile 'P')
        $script:PlainScore = @(Get-GPOBenchmarkScore -Result $plain)
        # Add-GPOBenchmarkSystemResult extends the rows it gets, so it works on its own copy.
        $withSystem = @(Invoke-GPOBenchmarkTarget -Target $target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $settings -Rule $rules -Profile 'P')
        $result = @(Add-GPOBenchmarkSystemResult -Result $withSystem -State $state -Rule $rules -TargetName 'SRV01')
        $script:Assessment = [pscustomobject]@{ Result = $result; Score = @(Get-GPOBenchmarkScore -Result $result); Target = @($target) }
        $info = @{ Domain = 'f.local'; CustomerName = ''; Generated = '2026-12-11 10:00'; Version = '1.0'; Origin = 'Test origin' }
        $script:Files = Write-GPOBenchmarkFile -Path (Join-Path $TestDrive 'system') -Assessment $script:Assessment -Rule $rules -Info $info
        $script:PlainFiles = Write-GPOBenchmarkFile -Path (Join-Path $TestDrive 'plain') `
            -Assessment ([pscustomobject]@{ Result = $plain; Score = $script:PlainScore; Target = @($target) }) -Rule $rules -Info $info
    }

    It 'computes the system score with the same weights and counts the settings that do not take effect' {
        $all = $script:Assessment.Score | Where-Object Category -eq '(All)'
        $all.Score | Should -Be 100
        $all.SystemScore | Should -Be 50
        $all.SystemGrade | Should -Be 'D'
        $all.Drift | Should -Be 1
    }

    It 'leaves the score of a run without system state exactly as it was' {
        $all = $script:PlainScore | Where-Object Category -eq '(All)'
        $all.PSObject.Properties.Name | Should -Not -Contain 'SystemScore'
        $all.PSObject.Properties.Name | Should -Not -Contain 'Drift'
    }

    It 'adds the system columns to the CSV files only when the system was read' {
        $result = @(Import-Csv -LiteralPath $script:Files.Results -Delimiter ';')
        @('SystemStatus', 'SystemActual', 'Consistency') | ForEach-Object { $result[0].PSObject.Properties.Name | Should -Contain $_ }
        ($result | Where-Object RuleId -eq 'R-B').Consistency | Should -Be 'Drift'
        $scores = @(Import-Csv -LiteralPath $script:Files.Scores -Delimiter ';')
        @('SystemScore', 'SystemGrade', 'Drift') | ForEach-Object { $scores[0].PSObject.Properties.Name | Should -Contain $_ }
        $plainResult = @(Import-Csv -LiteralPath $script:PlainFiles.Results -Delimiter ';')
        $plainResult[0].PSObject.Properties.Name | Should -Not -Contain 'SystemStatus'
        @(Import-Csv -LiteralPath $script:PlainFiles.Scores -Delimiter ';')[0].PSObject.Properties.Name | Should -Not -Contain 'SystemScore'
    }

    It 'shows the system column, the legend and the drift count in the report' {
        $html = Get-Content -LiteralPath $script:Files.Html -Raw
        $html | Should -Match '<th[^>]*>Am System</th>'
        $html | Should -Match 'GPO wirkt am System nicht'
        $html | Should -Match 'Am System gelesen: <b>'
        $html | Should -Match 'Zus&auml;tzlich wurde der Ist-Zustand der Computer am System gelesen'
        $plainHtml = Get-Content -LiteralPath $script:PlainFiles.Html -Raw
        $plainHtml | Should -Not -Match '<th[^>]*>Am System</th>'
        $plainHtml | Should -Match 'zeigt diese Pr&uuml;fung nicht'
    }
}

Describe 'Invoke-GPOSecurityBenchmark -ReadSystemState' {
    It 'cannot be combined with an offline run folder' {
        { Invoke-GPOSecurityBenchmark -RunPath $TestDrive -ReadSystemState } | Should -Throw -Because 'the sets cannot be mixed (the message is localized)'
    }

    It 'needs computers: an OU as a whole has no system to read' {
        { Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local' -ReadSystemState } | Should -Throw '*reads the computers themselves*'
        { Invoke-GPOSecurityBenchmark -ReadSystemState } | Should -Throw '*reads the computers themselves*'
    }
}
