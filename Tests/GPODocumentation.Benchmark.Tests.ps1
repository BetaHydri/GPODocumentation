BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

    function New-TestSettingRow {
        param($Setting, $Value, $Category = 'Sicherheitseinstellungen', $Scope = 'Computer', $Extension = 'Security')
        [pscustomobject]@{ Scope = $Scope; Category = $Category; Extension = $Extension; Setting = $Setting; Value = $Value; Comment = '' }
    }
    function New-TestEffective {
        param($Kind = 'Registry', $Value = $null, $Members = @())
        [pscustomobject]@{ Key = 'k'; Kind = $Kind; Value = $Value; Members = @($Members); MemberNames = @(); Display = ''; Overridden = [System.Collections.Generic.List[string]]::new() }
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
}

Describe 'ConvertTo-GPOBenchmarkSetting' {
    It 'reads registry.pol rows (DWORD as number, HKLM only) and ignores delete actions' {
        $dword = New-TestSettingRow -Setting 'HKLM\System\CurrentControlSet\Control\Lsa\NoLMHash' -Value 'REG_DWORD = 1' -Category 'Registry-Werte' -Extension 'registry.pol'
        $item = @($dword | ConvertTo-GPOBenchmarkSetting)
        $item.Count | Should -Be 1
        $item[0].Key | Should -Be 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash'
        $item[0].Value | Should -Be 1
        $item[0].Value | Should -BeOfType [long]
        @(New-TestSettingRow -Setting 'HKCU\Software\X\Y' -Value 'REG_DWORD = 1' -Category 'Registry-Werte' | ConvertTo-GPOBenchmarkSetting).Count | Should -Be 0
        @(New-TestSettingRow -Setting 'HKLM\Software\X\Y' -Value 'Delete value' -Category 'Registry-Werte' | ConvertTo-GPOBenchmarkSetting).Count | Should -Be 0
    }

    It 'normalizes security options with a registry key, with and without a localized display name' {
        $plain = New-TestSettingRow -Setting 'MACHINE\System\CurrentControlSet\Control\Lsa\NoLMHash' -Value 'SettingNumber=1; Display/DisplayBoolean=true'
        ($plain | ConvertTo-GPOBenchmarkSetting).Key | Should -Be 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash'
        $localized = New-TestSettingRow -Setting 'Netzwerksicherheit: LAN Manager' -Value 'KeyName=MACHINE\System\CurrentControlSet\Control\Lsa\LmCompatibilityLevel; SettingNumber=5; Display/Name=Netzwerksicherheit'
        $item = $localized | ConvertTo-GPOBenchmarkSetting
        $item.Key | Should -Be 'reg:hklm\system\currentcontrolset\control\lsa\lmcompatibilitylevel'
        $item.Value | Should -Be 5
    }

    It 'normalizes account policy, system access settings, user rights, audit policy and services' {
        (New-TestSettingRow -Setting 'MinimumPasswordLength' -Value 'SettingNumber=14; Type=Password' | ConvertTo-GPOBenchmarkSetting).Key | Should -Be 'account:minimumpasswordlength'
        (New-TestSettingRow -Setting 'PasswordComplexity' -Value 'SettingBoolean=true; Type=Password' | ConvertTo-GPOBenchmarkSetting).Value | Should -Be 1
        $sys = New-TestSettingRow -Setting 'SecurityOptions: EnableGuestAccount' -Value 'SystemAccessPolicyName=EnableGuestAccount; SettingNumber=0' | ConvertTo-GPOBenchmarkSetting
        $sys.Key | Should -Be 'sys:enableguestaccount'
        $right = New-TestSettingRow -Setting 'SeDebugPrivilege' -Value 'Member/SID=S-1-5-32-544; Member/Name=BUILTIN\Administrators; Member/SID=S-1-5-11; Member/Name=NT AUTHORITY\Authenticated Users' | ConvertTo-GPOBenchmarkSetting
        $right.Key | Should -Be 'right:sedebugprivilege'
        $right.Members | Should -Be @('S-1-5-32-544', 'S-1-5-11')
        (New-TestSettingRow -Setting 'SeTcbPrivilege' -Value '' | ConvertTo-GPOBenchmarkSetting).Members.Count | Should -Be 0
        $audit = New-TestSettingRow -Setting 'AuditSetting: System/Audit Logon' -Value 'SubcategoryGuid={0CCE9215-69AE-11D9-BED3-505054503030}; SettingValue=3; PolicyTarget=System' | ConvertTo-GPOBenchmarkSetting
        $audit.Key | Should -Be 'audit:{0cce9215-69ae-11d9-bed3-505054503030}'
        $audit.Value | Should -Be 3
        $service = New-TestSettingRow -Setting 'Spooler' -Value 'StartupMode=Disabled' | ConvertTo-GPOBenchmarkSetting
        $service.Key | Should -Be 'service:spooler'
        $service.Value | Should -Be 'Disabled'
    }

    It 'ignores settings a benchmark cannot test and user scope is the caller''s business' {
        @(New-TestSettingRow -Setting 'Turn off X' -Value 'State=Enabled' -Category 'Administrative Vorlagen' | ConvertTo-GPOBenchmarkSetting).Count | Should -Be 0
    }
}

Describe 'Test-GPOBenchmarkExpectation' {
    It 'compares numbers, booleans and text' {
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect Equals 1) -Setting (New-TestEffective -Value 1)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect Equals $true) -Setting (New-TestEffective -Value 1)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect Equals 'Disabled') -Setting (New-TestEffective -Value 'disabled')).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect NotEquals 0) -Setting (New-TestEffective -Value 0)).Pass | Should -BeFalse
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect OneOf -Values 1, 2) -Setting (New-TestEffective -Value 2)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect Between -Min 1 -Max 5) -Setting (New-TestEffective -Value 6)).Pass | Should -BeFalse
    }

    It 'handles AtLeast with AllowZero and AtMost with NotZero (0 means unlimited or off)' {
        $atLeast = New-TestExpect AtLeast 15 -AllowZero $true
        (Test-GPOBenchmarkExpectation -Expect $atLeast -Setting (New-TestEffective -Value 0)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect $atLeast -Setting (New-TestEffective -Value 10)).Pass | Should -BeFalse
        $atMost = New-TestExpect AtMost 365 -NotZero $true
        (Test-GPOBenchmarkExpectation -Expect $atMost -Setting (New-TestEffective -Value 0)).Pass | Should -BeFalse
        (Test-GPOBenchmarkExpectation -Expect $atMost -Setting (New-TestEffective -Value 42)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect $atMost -Setting (New-TestEffective -Value 42)).Expected | Should -Be '<= 365 (not 0)'
    }

    It 'checks user right members: only, include, empty, exact and SID patterns' {
        $admins = 'S-1-5-32-544'
        $domainAdmins = 'S-1-5-21-1-2-3-512'
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersOnly -Allowed $admins, '*-512') -Setting (New-TestEffective Right -Members $admins, $domainAdmins)).Pass | Should -BeTrue
        $tooMany = Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersOnly -Allowed $admins) -Setting (New-TestEffective Right -Members $admins, 'S-1-5-32-550')
        $tooMany.Pass | Should -BeFalse
        $tooMany.Actual | Should -Be 'Administrators, Print Operators'
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersInclude -Required 'S-1-5-32-546') -Setting (New-TestEffective Right -Members 'S-1-5-32-546', $admins)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersInclude -Required 'S-1-5-32-546') -Setting (New-TestEffective Right -Members $admins)).Pass | Should -BeFalse
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersEmpty) -Setting (New-TestEffective Right)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersEmpty) -Setting (New-TestEffective Right -Members $admins)).Pass | Should -BeFalse
        $exclude = New-TestExpect MembersExclude -Forbidden 'S-1-1-0', 'S-1-5-11', '*-513'
        (Test-GPOBenchmarkExpectation -Expect $exclude -Setting (New-TestEffective Right -Members $admins, 'S-1-5-32-555')).Pass | Should -BeTrue
        $broad = Test-GPOBenchmarkExpectation -Expect $exclude -Setting (New-TestEffective Right -Members $admins, 'S-1-5-21-1-2-3-513')
        $broad.Pass | Should -BeFalse
        $broad.Expected | Should -Be 'none of: Everyone, Authenticated Users, Domain Users'
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersExact -Allowed $admins, 'S-1-5-11') -Setting (New-TestEffective Right -Members $admins)).Pass | Should -BeFalse
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect MembersExact -Allowed $admins, 'S-1-5-11') -Setting (New-TestEffective Right -Members 'S-1-5-11', $admins)).Pass | Should -BeTrue
    }

    It 'checks audit flags as a minimum and reads text values' {
        $success = New-TestExpect AuditFlags 'Success'
        (Test-GPOBenchmarkExpectation -Expect $success -Setting (New-TestEffective Audit -Value 3)).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect $success -Setting (New-TestEffective Audit -Value 2)).Pass | Should -BeFalse
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect AuditFlags 'SuccessAndFailure') -Setting (New-TestEffective Audit -Value 1)).Actual | Should -Be 'Success'
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect Contains -Values 'RequireMutualAuthentication=1', 'RequireIntegrity=1') -Setting (New-TestEffective -Value 'RequireMutualAuthentication=1,RequireIntegrity=1')).Pass | Should -BeTrue
        (Test-GPOBenchmarkExpectation -Expect (New-TestExpect NotEmpty) -Setting (New-TestEffective -Value '  ')).Pass | Should -BeFalse
    }
}

Describe 'Get-GPOBenchmarkEffectiveSetting' {
    BeforeAll {
        $script:Settings = @{
            'a' = @((New-TestSettingRow 'HKLM\Software\X\V' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol'), (New-TestSettingRow 'MinimumPasswordLength' 'SettingNumber=14; Type=Password'))
            'b' = @((New-TestSettingRow 'HKLM\Software\X\V' 'REG_DWORD = 0' 'Registry-Werte' -Extension 'registry.pol'), (New-TestSettingRow 'MinimumPasswordLength' 'SettingNumber=7; Type=Password'))
            'u' = @((New-TestSettingRow 'HKLM\Software\X\U' 'REG_DWORD = 9' 'Registry-Werte' -Scope 'User' -Extension 'registry.pol'))
        }
    }

    It 'lets the GPO with the lowest precedence number win and lists the overridden ones' {
        $policy = @((New-TestPolicyRow 'b' 'Second' 2), (New-TestPolicyRow 'a' 'First' 1), (New-TestPolicyRow 'u' 'User only' 3))
        $map = Get-GPOBenchmarkEffectiveSetting -Policy $policy -SettingsByGpoId $script:Settings
        $map['reg:hklm\software\x\v'].Value | Should -Be 1
        $map['reg:hklm\software\x\v'].GpoName | Should -Be 'First'
        $map['reg:hklm\software\x\v'].Overridden | Should -Contain 'Second'
        $map.ContainsKey('reg:hklm\software\x\u') | Should -BeFalse -Because 'only the computer configuration counts'
    }

    It 'ignores GPOs that do not apply, flags conditional GPOs and can restrict to the domain level' {
        $policy = @((New-TestPolicyRow 'a' 'First' 1 -State 'NotApplied'), (New-TestPolicyRow 'b' 'Second' 2 -State 'Conditional' -LinkedAt 'DC=f,DC=local'))
        $map = Get-GPOBenchmarkEffectiveSetting -Policy $policy -SettingsByGpoId $script:Settings
        $map['reg:hklm\software\x\v'].GpoName | Should -Be 'Second'
        $map['reg:hklm\software\x\v'].Conditional | Should -BeTrue
        $domain = Get-GPOBenchmarkEffectiveSetting -Policy @((New-TestPolicyRow 'a' 'First' 1), (New-TestPolicyRow 'b' 'Second' 2 -LinkedAt 'DC=f,DC=local')) -SettingsByGpoId $script:Settings -OnlyLinkedAt 'DC=f,DC=local'
        $domain['account:minimumpasswordlength'].Value | Should -Be 7
    }
}

Describe 'Benchmark catalog' {
    It 'ships a valid catalog: unique ids, known operators, every rule has an expectation' {
        $rule = @(Get-GPOBenchmarkCatalog)
        $rule.Count | Should -BeGreaterThan 100
        @($rule | Group-Object Id | Where-Object Count -gt 1).Count | Should -Be 0
        foreach ($entry in $rule) { $entry.Key | Should -Match '^(reg|account|sys|right|audit|service):' }
        $profiles = @($rule | ForEach-Object { $_.Expect } | ForEach-Object { $_.Profiles } | Select-Object -Unique)
        $profiles | Should -Contain 'MS-Baseline'
        $profiles | Should -Contain 'CIS-L1'
        $profiles | Should -Contain 'STIG'
    }

    It 'builds the same keys as the setting normalization (UNC hardened paths with a backslash value name)' {
        $rule = @(Get-GPOBenchmarkCatalog) | Where-Object Id -eq 'NET-029'
        $rule.Key | Should -Be 'reg:hklm\software\policies\microsoft\windows\networkprovider\hardenedpaths\\\*\netlogon'
        $row = New-TestSettingRow 'HKLM\Software\Policies\Microsoft\Windows\NetworkProvider\HardenedPaths\\\*\NETLOGON' 'REG_SZ = RequireMutualAuthentication=1,RequireIntegrity=1' 'Registry-Werte'
        ($row | ConvertTo-GPOBenchmarkSetting).Key | Should -Be $rule.Key
    }

    It 'names the rule when a catalog is invalid' {
        $path = Join-Path $TestDrive 'bad.json'
        '{ "Rules": [ { "Id": "X-1", "Title": "t", "Match": { "Type": "Registry", "Key": "A", "ValueName": "B" }, "Expect": [ { "Profiles": ["P"], "Operator": "Bogus" } ] } ] }' | Set-Content -LiteralPath $path
        { Get-GPOBenchmarkCatalog -Path $path } | Should -Throw "*Rule 'X-1': unknown Operator 'Bogus'*"
        '{ "Rules": [ { "Id": "X-2", "Match": { "Type": "Nope" }, "Expect": [ { "Profiles": ["P"], "Operator": "Equals", "Value": 1 } ] } ] }' | Set-Content -LiteralPath $path
        { Get-GPOBenchmarkCatalog -Path $path } | Should -Throw "*Rule 'X-2': unknown Match.Type*"
        'not json' | Set-Content -LiteralPath $path
        { Get-GPOBenchmarkCatalog -Path $path } | Should -Throw '*not valid JSON*'
    }

    It 'lets CIS-L2 fall back to the CIS-L1 expectation and rejects unknown profiles' {
        $rule = New-TestRule 'R' 'reg:x' (New-TestExpect Equals 1)
        $rule.Expect[0].Profiles = @('CIS-L1')
        (Select-GPOBenchmarkExpectation -Rule $rule -Profile 'CIS-L2').Operator | Should -Be 'Equals'
        Select-GPOBenchmarkExpectation -Rule $rule -Profile 'STIG' | Should -BeNullOrEmpty
        { Assert-GPOBenchmarkProfile -Rule @($rule) -Profile 'Nope' } | Should -Throw "*Unknown benchmark profile 'Nope'. Available: CIS-L1*"
        { Assert-GPOBenchmarkProfile -Rule @($rule) -Profile 'CIS-L2' } | Should -Not -Throw -Because 'CIS-L2 has no tags of its own but includes CIS-L1'
        { Assert-GPOBenchmarkProfile -Rule @($rule) -Profile 'STIG' } | Should -Throw '*Unknown benchmark profile*'
    }

    It 'offers the shipped profiles for tab completion, also after a comma' {
        $shipped = @(Get-GPOBenchmarkProfileName -Rule @(Get-GPOBenchmarkCatalog))
        $shipped | Should -Be @('BSI', 'CIS-L1', 'CIS-L2', 'MS-Baseline', 'STIG')
        $line = 'Invoke-GPOSecurityBenchmark -RunPath x -Profile MS-Baseline,C'
        $match = @((TabExpansion2 $line $line.Length).CompletionMatches | ForEach-Object CompletionText)
        $match | Should -Be @('CIS-L1', 'CIS-L2')
    }
}

Describe 'ConvertFrom-GPOBaseline' {
    BeforeAll {
        function New-TestBaselineFolder {
            param($Root, $Name, $Id)
            $folder = Join-Path $Root "{$Id}"
            $null = New-Item -ItemType Directory -Path $folder -Force
            @"
<?xml version="1.0" encoding="utf-16"?>
<GPO xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns="http://www.microsoft.com/GroupPolicy/Settings">
  <Name>$Name</Name>
  <Computer><Enabled>true</Enabled>
    <ExtensionData>
      <Extension xmlns:q1="http://www.microsoft.com/GroupPolicy/Settings/Security" xsi:type="q1:SecuritySettings">
        <q1:Account><q1:Name>MinimumPasswordLength</q1:Name><q1:SettingNumber>14</q1:SettingNumber><q1:Type>Password</q1:Type></q1:Account>
        <q1:SecurityOptions><q1:KeyName>MACHINE\System\CurrentControlSet\Control\Lsa\NoLMHash</q1:KeyName><q1:SettingNumber>1</q1:SettingNumber><q1:Display><q1:Name /><q1:Units /><q1:DisplayBoolean>true</q1:DisplayBoolean></q1:Display></q1:SecurityOptions>
        <q1:UserRightsAssignment><q1:Name>SeDebugPrivilege</q1:Name><q1:Member><q1:SID>S-1-5-32-544</q1:SID><q1:Name>BUILTIN\Administrators</q1:Name></q1:Member></q1:UserRightsAssignment>
        <q1:UserRightsAssignment><q1:Name>SeTcbPrivilege</q1:Name></q1:UserRightsAssignment>
      </Extension>
      <Name>Security</Name>
    </ExtensionData>
  </Computer>
  <User><Enabled>true</Enabled></User>
</GPO>
"@ | Set-Content -LiteralPath (Join-Path $folder 'gpreport.xml') -Encoding Unicode
        }
        $script:BaselineRoot = Join-Path $TestDrive 'baseline'
        New-TestBaselineFolder -Root (Join-Path $script:BaselineRoot 'GPOs') -Name 'MSFT Windows Server 2022 - Domain Controller' -Id 'AAAAAAAA-0000-0000-0000-000000000001'
        New-TestBaselineFolder -Root (Join-Path $script:BaselineRoot 'GPOs') -Name 'MSFT Windows Server 2022 - Domain Security' -Id 'AAAAAAAA-0000-0000-0000-000000000002'
    }

    It 'turns every testable computer setting into a rule that expects exactly the baseline value, by role' {
        $rule = @(ConvertFrom-GPOBaseline -Path $script:BaselineRoot -Name 'MS-WS2022')
        $rule.Count | Should -Be 8
        $dc = @($rule | Where-Object { $_.Roles -contains 'DomainController' -and $_.Roles.Count -eq 1 })
        $dc.Count | Should -Be 4
        ($dc | Where-Object Key -eq 'right:sedebugprivilege').Expect[0].Operator | Should -Be 'MembersExact'
        ($dc | Where-Object Key -eq 'right:setcbprivilege').Expect[0].Operator | Should -Be 'MembersEmpty'
        ($dc | Where-Object Key -eq 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash').Expect[0].Value | Should -Be 1
        $domain = @($rule | Where-Object { $_.Roles.Count -eq 2 -and $_.Key -eq 'account:minimumpasswordlength' })
        $domain.Count | Should -Be 1
        $domain[0].DomainLevelOnly | Should -BeTrue
        $rule[0].Expect[0].Profiles | Should -Be 'MS-WS2022'
    }

    It 'explains an empty or wrong folder' {
        $empty = Join-Path $TestDrive 'empty'
        $null = New-Item -ItemType Directory -Path $empty
        { ConvertFrom-GPOBaseline -Path $empty -Name 'X' } | Should -Throw '*contains no GPO backups*'
        { ConvertFrom-GPOBaseline -Path (Join-Path $TestDrive 'missing') -Name 'X' } | Should -Throw '*is not a folder*'
    }
}

Describe 'Import-GPOBenchmarkDeviation' {
    It 'reads semicolon and comma files and marks expired deviations' {
        $path = Join-Path $TestDrive 'dev.csv'
        "RuleId;Reason;Target;ApprovedBy;ExpiresOn`nNET-001;Legacy app;DC01;J. Doe;2999-12-31`nNET-002;Old;*;;2000-01-01" | Set-Content -LiteralPath $path
        $row = @(Import-GPOBenchmarkDeviation -Path $path)
        $row.Count | Should -Be 2
        $row[0].Target | Should -Be 'DC01'
        $row[0].Expired | Should -BeFalse
        $row[1].Expired | Should -BeTrue
        "RuleId,Reason`nX-1,Because" | Set-Content -LiteralPath $path
        @(Import-GPOBenchmarkDeviation -Path $path)[0].Profile | Should -Be '*'
        "Rule;Why`nX;Y" | Set-Content -LiteralPath $path
        { Import-GPOBenchmarkDeviation -Path $path } | Should -Throw "*needs the column 'RuleId'*"
    }
}

Describe 'Invoke-GPOBenchmarkTarget and Get-GPOBenchmarkScore' {
    BeforeAll {
        $script:Rules = @(
            (New-TestRule 'R-PASS' 'reg:hklm\software\x\pass' (New-TestExpect Equals 1) -Severity High)
            (New-TestRule 'R-FAIL' 'reg:hklm\software\x\fail' (New-TestExpect Equals 1) -Severity High)
            (New-TestRule 'R-NONE' 'reg:hklm\software\x\none' (New-TestExpect Equals 1) -Severity Medium)
            (New-TestRule 'R-ACC' 'account:minimumpasswordlength' (New-TestExpect AtLeast 14) -Severity Low -DomainLevelOnly $true -MatchType 'Account')
            (New-TestRule 'R-MSONLY' 'reg:hklm\software\x\ms' (New-TestExpect Equals 1) -Roles @('MemberServer'))
        )
        $script:Settings = @{
            'a' = @(
                (New-TestSettingRow 'HKLM\Software\X\Pass' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol'),
                (New-TestSettingRow 'HKLM\Software\X\Fail' 'REG_DWORD = 0' 'Registry-Werte' -Extension 'registry.pol'),
                (New-TestSettingRow 'MinimumPasswordLength' 'SettingNumber=7; Type=Password')
            )
        }
        $script:Target = [pscustomobject]@{ Name = 'DC01'; Kind = 'Computer'; Role = 'DomainController'; Basis = 'b' }
    }

    It 'reports Pass, Fail and NotConfigured and skips rules of the other role' {
        $result = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P' -DomainDn 'DC=f,DC=local')
        ($result | Where-Object RuleId -eq 'R-PASS').Status | Should -Be 'Pass'
        ($result | Where-Object RuleId -eq 'R-FAIL').Status | Should -Be 'Fail'
        ($result | Where-Object RuleId -eq 'R-NONE').Status | Should -Be 'NotConfigured'
        ($result | Where-Object RuleId -eq 'R-NONE').Actual | Should -Be '(not configured)'
        ($result | Where-Object RuleId -eq 'R-PASS').SourceGpo | Should -Be 'GPO A'
        ($result | Where-Object RuleId -eq 'R-PASS').Compliant | Should -Be 1
        ($result | Where-Object RuleId -eq 'R-FAIL').Weight | Should -Be 3
        $result.RuleId | Should -Not -Contain 'R-MSONLY'
    }

    It 'counts account policy of a domain controller only from a GPO linked at the domain' {
        $dcLinked = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P' -DomainDn 'DC=f,DC=local')
        $row = $dcLinked | Where-Object RuleId -eq 'R-ACC'
        $row.Status | Should -Be 'NotConfigured'
        $row.Note | Should -Match 'linked at the domain'
        $domainLinked = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1 -LinkedAt 'DC=f,DC=local') -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P' -DomainDn 'DC=f,DC=local')
        ($domainLinked | Where-Object RuleId -eq 'R-ACC').Status | Should -Be 'Fail'
    }

    It 'turns a deviation with justification into Accepted and ignores an expired one' {
        $deviation = @(
            [pscustomobject]@{ RuleId = 'R-FAIL'; Target = 'DC01'; Profile = '*'; Reason = 'Legacy app'; ApprovedBy = 'CISO'; ExpiresOn = $null; Expired = $false }
            [pscustomobject]@{ RuleId = 'R-NONE'; Target = '*'; Profile = '*'; Reason = 'Old'; ApprovedBy = ''; ExpiresOn = (Get-Date).AddDays(-5); Expired = $true }
        )
        $result = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1) -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P' -DomainDn 'DC=f,DC=local' -Deviation $deviation)
        $accepted = $result | Where-Object RuleId -eq 'R-FAIL'
        $accepted.Status | Should -Be 'Accepted'
        $accepted.DeviationReason | Should -Be 'Legacy app (CISO)'
        $accepted.Compliant | Should -Be 1
        $expired = $result | Where-Object RuleId -eq 'R-NONE'
        $expired.Status | Should -Be 'NotConfigured'
        $expired.Note | Should -Match 'expired'
    }

    It 'weights the score by severity and offers a score without the not configured checks' {
        $result = @(Invoke-GPOBenchmarkTarget -Target $script:Target -Policy @(New-TestPolicyRow 'a' 'GPO A' 1 -LinkedAt 'DC=f,DC=local') -SettingsByGpoId $script:Settings -Rule $script:Rules -Profile 'P' -DomainDn 'DC=f,DC=local')
        $score = @(Get-GPOBenchmarkScore -Result $result)
        $all = $score | Where-Object Category -eq '(All)'
        # High pass 3, High fail 3, Medium not configured 2, Low fail 1 => 3 / 9
        $all.Checks | Should -Be 4
        $all.Pass | Should -Be 1
        $all.Fail | Should -Be 2
        $all.NotConfigured | Should -Be 1
        $all.Score | Should -Be 33.3
        $all.ScoreConfigured | Should -Be 42.9
        $all.Grade | Should -Be 'E'
        @($score | Where-Object Category -eq 'Cat').Count | Should -Be 1
    }
}

Describe 'Get-GPOSidDisplayName' {
    It 'names built-in and other well-known SIDs' {
        Get-GPOSidDisplayName -Sid 'S-1-5-32-554' | Should -Be 'Pre-Windows 2000 Compatible Access'
        Get-GPOSidDisplayName -Sid 'S-1-5-32-555' | Should -Be 'Remote Desktop Users'
        Get-GPOSidDisplayName -Sid 'S-1-5-32-580' | Should -Be 'Remote Management Users'
        Get-GPOSidDisplayName -Sid 'S-1-5-7' | Should -Be 'Anonymous Logon'
        Get-GPOSidDisplayName -Sid 'S-1-5-80-0' | Should -Be 'All Services'
    }

    It 'names domain SIDs by their RID and the catalog pattern' {
        Get-GPOSidDisplayName -Sid 'S-1-5-21-1111111111-2222222222-3333333333-512' | Should -Be 'Domain Admins'
        Get-GPOSidDisplayName -Sid 'S-1-5-21-1111111111-2222222222-3333333333-525' | Should -Be 'Protected Users'
        Get-GPOSidDisplayName -Sid '*-519' | Should -Be 'Enterprise Admins'
    }

    It 'keeps an unknown SID as it is' {
        Get-GPOSidDisplayName -Sid 'S-1-5-21-1111111111-2222222222-3333333333-1105' | Should -Be 'S-1-5-21-1111111111-2222222222-3333333333-1105'
        Get-GPOSidDisplayName -Sid 'S-1-5-32-999' | Should -Be 'S-1-5-32-999'
    }
}

Describe 'Get-GPOOuPolicy' {
    It 'marks GPOs filtered to groups or with a WMI filter as Conditional and drops disabled ones' {
        $order = @(
            [pscustomobject]@{ Target = 'OU=S,DC=f,DC=local'; Precedence = 1; GpoId = 'a'; GpoName = 'All'; LinkedAt = 'OU=S,DC=f,DC=local'; Enforced = 'False' }
            [pscustomobject]@{ Target = 'OU=S,DC=f,DC=local'; Precedence = 2; GpoId = 'b'; GpoName = 'Filtered'; LinkedAt = 'OU=S,DC=f,DC=local'; Enforced = 'False' }
            [pscustomobject]@{ Target = 'OU=S,DC=f,DC=local'; Precedence = 3; GpoId = 'c'; GpoName = 'Off'; LinkedAt = 'OU=S,DC=f,DC=local'; Enforced = 'False' }
            [pscustomobject]@{ Target = 'OU=S,DC=f,DC=local'; Precedence = 4; GpoId = 'd'; GpoName = 'Wmi'; LinkedAt = 'OU=S,DC=f,DC=local'; Enforced = 'False' }
        )
        $inventory = @(
            [pscustomobject]@{ Id = 'a'; Status = 'AllSettingsEnabled'; SecurityFiltering = 'Authenticated Users'; WmiFilterName = '' }
            [pscustomobject]@{ Id = 'b'; Status = 'AllSettingsEnabled'; SecurityFiltering = 'Server Group'; WmiFilterName = '' }
            [pscustomobject]@{ Id = 'c'; Status = 'AllSettingsDisabled'; SecurityFiltering = 'Authenticated Users'; WmiFilterName = '' }
            [pscustomobject]@{ Id = 'd'; Status = 'AllSettingsEnabled'; SecurityFiltering = 'Domain Computers'; WmiFilterName = 'Servers' }
        )
        $result = @(Get-GPOOuPolicy -TargetDn 'OU=S,DC=f,DC=local' -EffectiveOrder $order -Inventory $inventory)
        ($result | Where-Object GpoId -eq 'a').State | Should -Be 'Applied'
        ($result | Where-Object GpoId -eq 'b').State | Should -Be 'Conditional'
        ($result | Where-Object GpoId -eq 'b').Reason | Should -Match 'Server Group'
        ($result | Where-Object GpoId -eq 'c').State | Should -Be 'NotApplied'
        ($result | Where-Object GpoId -eq 'd').Reason | Should -Match 'WMI filter "Servers"'
        ($result | Where-Object GpoId -eq 'd').Precedence | Should -Be 3
    }
}

Describe 'Benchmark report and CSV files' {
    BeforeAll {
        $rules = @(
            (New-TestRule 'R-1' 'reg:hklm\software\x\a' (New-TestExpect Equals 1) -Severity High -Category 'Cat <A>')
            (New-TestRule 'R-2' 'reg:hklm\software\x\b' (New-TestExpect Equals 1) -Category 'Cat B')
        )
        $settings = @{ 'a' = @((New-TestSettingRow 'HKLM\Software\X\A' 'REG_SZ = <script>alert(1)</script>' 'Registry-Werte' -Extension 'registry.pol')) }
        $target = [pscustomobject]@{ Name = 'DC<01>'; Kind = 'Computer'; Role = 'DomainController'; Basis = 'Basis' }
        $result = @(Invoke-GPOBenchmarkTarget -Target $target -Policy @(New-TestPolicyRow 'a' 'GPO <A>' 1) -SettingsByGpoId $settings -Rule $rules -Profile 'P')
        $script:Assessment = [pscustomobject]@{ Result = $result; Score = @(Get-GPOBenchmarkScore -Result $result); Target = @($target) }
        $script:Rules2 = $rules
        $script:Files = Write-GPOBenchmarkFile -Path (Join-Path $TestDrive 'bench') -Assessment $script:Assessment -Rule $rules -Info @{ Domain = 'f.local'; CustomerName = 'Cust <X>'; Generated = '2026-12-09 10:00'; Version = '1.0'; Origin = 'Test origin' }
    }

    It 'writes the report with its own CSS and escapes every value' {
        $html = Get-Content -LiteralPath $script:Files.Html -Raw
        $html | Should -Match '<style>'
        $html | Should -Match 'Security Benchmark f\.local'
        $html | Should -Match 'DC&lt;01&gt;'
        $html | Should -Match 'Cust &lt;X&gt;'
        $html | Should -Not -Match '<script>alert'
        $html | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $html | Should -Match 'class="st st-Fail"'
        $html | Should -Match 'Methodik und Grenzen'
        $html | Should -Match 'id="bq"'
        $html | Should -Match 'data-g="st" title="[^"]+" onclick="bSet\(''st'',''Fail'',this\)"'
        $html | Should -Match 'Einstellungen \(<span class="cnt" data-t="\d+">\d+</span>\)' -Because 'the headings show how many rows the filter leaves'
        $html | Should -Match 'von "\+total\+" Pr'
        $html | Should -Match '<div id="bench">'
    }

    It 'explains the statuses and says where a justification is stored' {
        $html = Get-Content -LiteralPath $script:Files.Html -Raw
        $html | Should -Match 'So lesen Sie diesen Bericht'
        $html | Should -Match '<details><summary>So lesen Sie diesen Bericht'
        $html | Should -Match 'Begr&uuml;ndete Abweichung'
        $html | Should -Match 'Wo hinterlegen\?'
        $html | Should -Match 'RuleId;Reason;Target;Profile;ApprovedBy;ExpiresOn'
        $html | Should -Match 'Begr&uuml;ndete Abweichung \(0\)' -Because 'the chip shows how many checks have a documented deviation'
        $html | Should -Match 'keine begr&uuml;ndete Abweichung hinterlegt'
    }

    It 'lets the category bars follow the filters' {
        $html = Get-Content -LiteralPath $script:Files.Html -Raw
        $html | Should -Match '<div class="catrow" data-cat="[^"]+">'
        $html | Should -Match '<i class="f" data-w="[\d.]+" style="width:[\d.]+%"></i>'
        $html | Should -Match 'querySelectorAll\("#bench \.catrow"\)'
        if (Get-Command node -ErrorAction SilentlyContinue) {
            $script = [regex]::Match($html, '(?s)<script>(.*?function bRun.*?)</script>').Groups[1].Value
            $js = Join-Path $TestDrive 'bench.js'
            Set-Content -LiteralPath $js -Value $script -Encoding UTF8
            & node --check $js 2>&1 | Out-String | Should -BeNullOrEmpty
            $LASTEXITCODE | Should -Be 0
        }
    }

    It 'offers a profile filter and recounts the status chips per profile when several profiles are used' {
        $target = $script:Assessment.Target[0]
        $settings = @{ 'a' = @((New-TestSettingRow 'HKLM\Software\X\A' 'REG_DWORD = 1' 'Registry-Werte' -Extension 'registry.pol')) }
        $policy = @(New-TestPolicyRow 'a' 'GPO A' 1)
        $rules = @(
            (New-TestRule 'R-1' 'reg:hklm\software\x\a' (New-TestExpect Equals 1))
            (New-TestRule 'R-2' 'reg:hklm\software\x\b' (New-TestExpect Equals 1))
        )
        foreach ($rule in $rules) { $rule.Expect[0].Profiles = @('P1', 'P2') }
        $result = @(
            Invoke-GPOBenchmarkTarget -Target $target -Policy $policy -SettingsByGpoId $settings -Rule $rules -Profile 'P1'
            Invoke-GPOBenchmarkTarget -Target $target -Policy $policy -SettingsByGpoId $settings -Rule $rules -Profile 'P2'
        )
        $assessment = [pscustomobject]@{ Result = $result; Score = @(Get-GPOBenchmarkScore -Result $result); Target = @($target) }
        $files = Write-GPOBenchmarkFile -Path (Join-Path $TestDrive 'bench2') -Assessment $assessment -Rule $rules -Info @{ Domain = 'f.local'; CustomerName = ''; Generated = '2026-12-09 10:00'; Version = '1.0'; Origin = 'Test' }
        $html = Get-Content -LiteralPath $files.Html -Raw
        $html | Should -Match 'data-g="pr" data-v="P1"'
        $html | Should -Match 'data-g="pr" data-v="P2"'
        $html | Should -Match '<details open data-prof="P1" data-tgt="DC&lt;01&gt;">'
        $html | Should -Match 'data-v="Fail" data-l="Abweichung"'
        $html | Should -Not -Match 'data-g="tg"' -Because 'a single system needs no system filter'
    }

    It 'writes flat CSV files with numeric columns for Excel pivot tables' {
        $result = @(Import-Csv -LiteralPath $script:Files.Results -Delimiter ';')
        $result.Count | Should -Be 2
        @('Domain', 'Target', 'Role', 'Profile', 'RuleId', 'Category', 'Severity', 'Weight', 'Status', 'Compliant', 'Expected', 'Actual', 'SourceGpo') | ForEach-Object { $result[0].PSObject.Properties.Name | Should -Contain $_ }
        ($result | Where-Object RuleId -eq 'R-1').Weight | Should -Be '3'
        ($result | Where-Object RuleId -eq 'R-1').Compliant | Should -Be '0'
        $scores = @(Import-Csv -LiteralPath $script:Files.Scores -Delimiter ';')
        ($scores | Where-Object Category -eq '(All)').Score | Should -Match '^\d+[.,]\d$'
        @(Import-Csv -LiteralPath $script:Files.Rules -Delimiter ';').Count | Should -Be 2
        [System.IO.File]::ReadAllBytes($script:Files.Results)[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
    }
}

Describe 'Invoke-GPOSecurityBenchmark with a documentation run (offline)' {
    BeforeAll {
        $run = Join-Path $TestDrive 'corp.local\20261209-080000'
        $null = New-Item -ItemType Directory -Path $run -Force
        $dc = 'OU=Domain Controllers,DC=corp,DC=local'
        Write-CsvFile -Path (Join-Path $run 'Inventory.csv') -InputObject @(
            [pscustomobject]@{ Id = 'aaaaaaaa-0000-0000-0000-000000000001'; DisplayName = 'DC Policy'; Status = 'AllSettingsEnabled'; WmiFilterName = ''; SecurityFiltering = 'Authenticated Users' }
        )
        Write-CsvFile -Path (Join-Path $run 'Links.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'Domain Controllers'; Target = $dc; InheritanceBlocked = 'False'; Order = '1'; GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'DC Policy'; Enabled = 'True'; Enforced = 'False' }
        )
        Write-CsvFile -Path (Join-Path $run 'LinkTargets.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'Domain'; Name = 'corp.local'; DistinguishedName = 'DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Domain Controllers'; DistinguishedName = $dc; BlockInheritance = 'False'; LinkCount = '1' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Server'; DistinguishedName = 'OU=Server,DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Web'; DistinguishedName = 'OU=Web,OU=Server,DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'SQL'; DistinguishedName = 'OU=SQL,OU=Server,DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Client'; DistinguishedName = 'OU=Client,DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
        )
        Write-CsvFile -Path (Join-Path $run 'EffectivePolicy.csv') -InputObject @(
            [pscustomobject]@{ Target = $dc; TargetName = 'Domain Controllers'; Precedence = '1'; GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'DC Policy'; LinkedAt = $dc; LinkOrder = '1'; Enforced = 'False' }
        )
        Write-CsvFile -Path (Join-Path $run 'Settings.csv') -InputObject @(
            [pscustomobject]@{ GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'DC Policy'; Scope = 'Computer'; Category = 'Registry-Werte'; Extension = 'registry.pol'; Setting = 'HKLM\System\CurrentControlSet\Control\Lsa\NoLMHash'; Value = 'REG_DWORD = 1'; Comment = '' }
            [pscustomobject]@{ GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'DC Policy'; Scope = 'Computer'; Category = 'Sicherheitseinstellungen'; Extension = 'Security'; Setting = 'SeDebugPrivilege'; Value = 'Member/SID=S-1-5-32-544; Member/Name=BUILTIN\Administrators; Member/SID=S-1-5-32-550; Member/Name=BUILTIN\Print Operators' }
        )
        $script:Run = $run
    }

    It 'evaluates the Domain Controllers OU of the run and writes report and CSV files' {
        $out = Join-Path $TestDrive 'out'
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile CIS-L1, STIG -OutputPath $out -Quiet
        $result.Domain | Should -Be 'corp.local'
        @($result.Score).Count | Should -Be 2
        $cis = $result.Score | Where-Object Profile -eq 'CIS-L1'
        $cis.Role | Should -Be 'DomainController'
        $cis.Pass | Should -BeGreaterThan 0
        ($result.Result | Where-Object { $_.RuleId -eq 'NET-001' -and $_.Profile -eq 'CIS-L1' }).Status | Should -Be 'Pass'
        ($result.Result | Where-Object { $_.RuleId -eq 'UR-014' -and $_.Profile -eq 'CIS-L1' }).Status | Should -Be 'Fail'
        Test-Path (Join-Path $out 'SecurityBenchmark.html') | Should -BeTrue
        Test-Path $result.ResultsPath | Should -BeTrue
    }

    It 'keeps the color of the score cells when the mouse is over the row' {
        $out = Join-Path $TestDrive 'out-hover'
        $null = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile CIS-L1 -OutputPath $out -Quiet
        $html = Get-Content -LiteralPath (Join-Path $out 'SecurityBenchmark.html') -Raw
        $html | Should -Match 'tr:hover td:not\(\.cell\)'
        $html | Should -Not -Match 'tr:hover td\{'
    }

    It 'applies the deviation register and uses the imported baseline as default profile' {
        $deviation = Join-Path $TestDrive 'deviation.csv'
        "RuleId;Reason`nUR-014;Print operators need debug rights for the vendor tool" | Set-Content -LiteralPath $deviation
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile CIS-L1 -DeviationFile $deviation -OutputPath (Join-Path $TestDrive 'out2') -Quiet
        ($result.Result | Where-Object RuleId -eq 'UR-014').Status | Should -Be 'Accepted'
        ($result.Result | Where-Object RuleId -eq 'UR-014').DeviationReason | Should -Match 'vendor tool'
    }

    It 'rates the OUs below a target OU as targets of their own with -Recurse and needs -TargetOu for it' {
        $out = Join-Path $TestDrive 'out-recurse'
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Profile MS-Baseline -OutputPath $out -Quiet
        @($result.Score | ForEach-Object Target | Sort-Object) | Should -Be @('Server', 'SQL', 'Web')
        ($result.Score | Where-Object Target -eq 'Web').Role | Should -Be 'MemberServer'
        $single = Invoke-GPOSecurityBenchmark -RunPath $script:Run -TargetOu 'OU=Server,DC=corp,DC=local' -Profile MS-Baseline -OutputPath (Join-Path $TestDrive 'out-single') -Quiet
        @($single.Score).Count | Should -Be 1 -Because 'without -Recurse the OU is rated as a whole'
        { Invoke-GPOSecurityBenchmark -RunPath $script:Run -Recurse -Quiet } | Should -Throw '*-Recurse needs -TargetOu*'
    }

    It 'fails clearly for unknown profiles, a wrong folder and unsupported combinations' {
        { Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile Nope -Quiet } | Should -Throw "*Unknown benchmark profile 'Nope'*"
        { Invoke-GPOSecurityBenchmark -RunPath $TestDrive -Quiet } | Should -Throw '*not a GPODocumentation run folder*'
        $partial = Join-Path $TestDrive 'partial'
        $null = New-Item -ItemType Directory -Path $partial
        foreach ($file in 'Inventory.csv', 'Links.csv', 'Settings.csv', 'LinkTargets.csv') { Copy-Item -LiteralPath (Join-Path $script:Run $file) -Destination $partial }
        { Invoke-GPOSecurityBenchmark -RunPath $partial -Quiet } | Should -Throw '*has no EffectivePolicy.csv*'
        { Invoke-GPOSecurityBenchmark -RunPath $script:Run -Computer SRV1 -Quiet } | Should -Throw '*Parameter set cannot be resolved*' -Because 'a run is evaluated offline and cannot be combined with live parameters'
        { Invoke-GPOSecurityBenchmark -RunPath (Join-Path $TestDrive 'missing') -Quiet } | Should -Throw '*does not exist*'
    }

    It 'writes the whole report in English with -Language en and keeps German as default' {
        $german = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile CIS-L1, BSI -OutputPath (Join-Path $TestDrive 'out-de') -Quiet
        $english = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile CIS-L1, BSI -OutputPath (Join-Path $TestDrive 'out-en') -Language en -Quiet
        $de = Get-Content -LiteralPath (Join-Path $TestDrive 'out-de\SecurityBenchmark.html') -Raw
        $en = Get-Content -LiteralPath (Join-Path $TestDrive 'out-en\SecurityBenchmark.html') -Raw
        $de | Should -Match '<html lang="de">'
        $de | Should -Match 'Ergebnis auf einen Blick'
        $en | Should -Match '<html lang="en">'
        foreach ($text in 'Result at a glance', 'Rating per system and profile', 'Method and limits', 'BSI IT-Grundschutz: requirements', 'Justified deviation', 'Planning Windows Server', 'Deviations and settings that are not configured', 'Set the desired value: ', 'checks shown') {
            $en | Should -Match ([regex]::Escape($text))
        }
        foreach ($text in 'Ergebnis auf einen Blick', 'Methodik und Grenzen', 'Erf&uuml;llt', 'Abweichung', 'Planung von Windows Server', 'Sollwert setzen', 'Kritikalit&auml;t', 'Pr&uuml;fungen angezeigt') {
            $en | Should -Not -Match ([regex]::Escape($text))
        }
        ($english.BsiPath | Import-Csv -Delimiter ';' | Where-Object Requirement -eq 'SYS.1.2.3.A1').Title | Should -Be 'Planning Windows Server'
        ($german.BsiPath | Import-Csv -Delimiter ';' | Where-Object Requirement -eq 'SYS.1.2.3.A1').Title | Should -Be 'Planung von Windows Server'
    }

    It 'has the same text keys in German and English' {
        $de = Get-GPOBenchmarkText -Language de
        $en = Get-GPOBenchmarkText -Language en
        @($en.Keys | Where-Object { $_ -notin $de.Keys }) | Should -BeNullOrEmpty
        @($de.Keys | Where-Object { $_ -notin $en.Keys }) | Should -BeNullOrEmpty
        foreach ($key in $de.Keys) {
            if ($key -in 'BasisMap', 'ColStatus', 'ColSystem', 'System', 'ColBlockName', 'StatusLabel', 'H2Details', 'LevelS') { continue }
            $en[$key] | Should -Not -Be $de[$key] -Because "the text '$key' has to be translated"
            if ($de[$key] -is [string]) {
                @([regex]::Matches($en[$key], '\{\d\}') | ForEach-Object Value | Sort-Object) | Should -Be @([regex]::Matches($de[$key], '\{\d\}') | ForEach-Object Value | Sort-Object) -Because "the placeholders of '$key' must match"
            }
        }
    }

    It 'rates the BSI requirements of the profile BSI, writes BenchmarkBsi.csv and shows them in the report' {
        $out = Join-Path $TestDrive 'out-bsi'
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -Profile BSI -OutputPath $out -Quiet
        Test-Path $result.BsiPath | Should -BeTrue
        $bsi = @(Import-Csv -LiteralPath $result.BsiPath -Delimiter ';')
        $a9 = $bsi | Where-Object Requirement -eq 'APP.2.2.A9'
        $a9.Status | Should -Be 'NotConfigured' -Because 'only NoLMHash is set (and met), the other checks of A9 are not configured'
        $a9.Pass | Should -Be '1'
        ($bsi | Where-Object Requirement -eq 'APP.2.2.A15').Status | Should -Be 'Manual'
        ($bsi | Where-Object Requirement -eq 'APP.2.2.A5').Status | Should -Be 'NotConfigured'
        $bsi.Requirement | Should -Not -Contain 'APP.2.2.A17' -Because 'a domain controller target is not rated for the member server only requirement'
        $html = Get-Content -LiteralPath $result.ReportPath -Raw
        $html | Should -Match 'BSI IT-Grundschutz: Anforderungen'
        $html | Should -Match 'APP\.2\.2\.A9'
        $html | Should -Match 'class="st st-Manual"'
        $html | Should -Match 'SYS\.1\.2\.3</b></td><td>Windows Server</td>' -Because 'the building blocks are explained as text'
        $html | Should -Match 'Baustein SYS\.1\.2\.3 Windows Server'
        $html | Should -Match 'Schichten'
    }
}

Describe 'Resolve-GPOBenchmarkLiveTarget' {
    BeforeEach {
        Mock Get-GPOOuComputer { 'SRV1', 'SRV2', 'DC9' } -ModuleName GPODocumentation
        Mock Get-GPOComputerContext {
            [pscustomobject]@{ Name = $ComputerName; DnsHostName = ''; DistinguishedName = ''; IsDomainController = ($ComputerName -like 'DC*'); Sid = @() }
        } -ModuleName GPODocumentation
        $script:Live = @{ Domain = 'corp.local'; Server = 'dc1.corp.local'; ContainerDn = @('DC=corp,DC=local'); NoTargetMessage = 'no target' }
    }

    It 'rates the servers below the OUs one by one with -Recurse instead of the OU as a whole' {
        $live = Resolve-GPOBenchmarkLiveTarget -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse @script:Live
        @($live.Context | ForEach-Object Name) | Should -Be @('SRV1', 'SRV2', 'DC9')
        @($live.Ou).Count | Should -Be 0
        Should -Invoke Get-GPOOuComputer -ModuleName GPODocumentation -Times 1 -Exactly -ParameterFilter { $TargetOu -contains 'OU=Server,DC=corp,DC=local' }
    }

    It 'keeps only the computers of the requested role and lists a named computer once' {
        $live = Resolve-GPOBenchmarkLiveTarget -Computer 'srv1' -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Role MemberServer @script:Live
        @($live.Context | ForEach-Object Name) | Should -Be @('srv1', 'SRV2')
    }

    It 'searches only named computers without a recursion and keeps the OU as a whole without -Recurse' {
        $named = Resolve-GPOBenchmarkLiveTarget -Computer 'SRV9' @script:Live
        @($named.Context | ForEach-Object Name) | Should -Be @('SRV9')
        Should -Invoke Get-GPOOuComputer -ModuleName GPODocumentation -Times 0 -Exactly
        $whole = Resolve-GPOBenchmarkLiveTarget -TargetOu 'OU=Server,DC=corp,DC=local' @script:Live
        @($whole.Context).Count | Should -Be 0
        @($whole.Ou) | Should -Be @('OU=Server,DC=corp,DC=local')
    }

    It 'fails clearly when no server is found below the OU' {
        Mock Get-GPOOuComputer { } -ModuleName GPODocumentation
        { Resolve-GPOBenchmarkLiveTarget -TargetOu 'OU=Empty,DC=corp,DC=local' -Recurse @script:Live } | Should -Throw 'no target'
    }
}

Describe 'Get-GPOOuComputer and Get-GPOBenchmarkSubOu' {
    BeforeAll {
        # Stub with the real signature for machines without RSAT (build agents).
        $script:AdStub = $false
        if (-not (Get-Command -Name Get-ADComputer -ErrorAction SilentlyContinue)) {
            . ([scriptblock]::Create('function global:Get-ADComputer { [CmdletBinding()] param([object]$Filter, [object]$SearchBase, [object]$SearchScope, [object]$Properties, [object]$Server) }'))
            $script:AdStub = $true
        }
    }
    AfterAll {
        if ($script:AdStub) { Remove-Item -Path 'Function:\Get-ADComputer' -ErrorAction SilentlyContinue }
    }
    It 'searches each OU with a subtree search for Windows Server computers and removes duplicates' {
        Mock Get-ADComputer {
            if ($SearchBase -like 'OU=A,*') { [pscustomobject]@{ Name = 'SRV1' }, [pscustomobject]@{ Name = 'SRV2' } }
            elseif ($SearchBase -like 'OU=B,*') { [pscustomobject]@{ Name = 'srv2' }, [pscustomobject]@{ Name = 'SRV3' } }
        } -ModuleName GPODocumentation
        $names = @(Get-GPOOuComputer -TargetOu 'OU=A,DC=f,DC=local', 'OU=B,DC=f,DC=local', 'OU=Empty,DC=f,DC=local' -Domain 'f.local' -WarningAction SilentlyContinue)
        $names | Should -Be @('SRV1', 'SRV2', 'SRV3')
        Should -Invoke Get-ADComputer -ModuleName GPODocumentation -Times 3 -Exactly -ParameterFilter { $SearchScope -eq 'Subtree' -and $Filter -like '*Windows Server*' }
    }

    It 'expands an OU with the OUs below it but not with look-alike names' {
        $known = 'DC=f,DC=local', 'OU=Server,DC=f,DC=local', 'OU=Web,OU=Server,DC=f,DC=local', 'OU=Old Server,DC=f,DC=local', 'OU=Client,DC=f,DC=local'
        @(Get-GPOBenchmarkSubOu -TargetOu 'OU=Server,DC=f,DC=local' -KnownDn $known) | Should -Be @('OU=Server,DC=f,DC=local', 'OU=Web,OU=Server,DC=f,DC=local')
    }
}

Describe 'BSI requirements and checks' {
    BeforeAll {
        $script:BsiRule = @(Get-GPOBenchmarkCatalog | Where-Object { @($_.Expect | ForEach-Object { $_.Profiles }) -contains 'BSI' })
        $script:BsiRequirement = @(Get-GPOBsiRequirement)
    }

    It 'keeps checks and requirements consistent: every check names a known requirement, manual requirements have no check' {
        $script:BsiRule.Count | Should -BeGreaterThan 25
        $script:BsiRequirement.Count | Should -BeGreaterThan 20
        $ids = @($script:BsiRequirement | ForEach-Object { $_.Id })
        @($ids | Group-Object | Where-Object Count -gt 1).Count | Should -Be 0
        foreach ($rule in $script:BsiRule) {
            foreach ($expect in @($rule.Expect | Where-Object { $_.Profiles -contains 'BSI' })) { $expect.Reference | Should -BeIn $ids -Because $rule.Id }
        }
        $referenced = @($script:BsiRule | ForEach-Object { $_.Expect } | Where-Object { $_.Profiles -contains 'BSI' } | ForEach-Object { $_.Reference } | Select-Object -Unique)
        foreach ($requirement in $script:BsiRequirement) {
            if ($requirement.Mode -eq 'Manual') { $requirement.Id | Should -Not -BeIn $referenced }
            else { $requirement.Id | Should -BeIn $referenced }
            $requirement.Id | Should -Match '^(SYS\.1\.2\.3|APP\.2\.2)\.A\d+$'
            $requirement.Level | Should -BeIn 'B', 'S', 'H'
        }
    }

    It 'derives the status of a requirement from its checks' {
        $result = @(
            [pscustomobject]@{ Target = 'DC1'; Profile = 'BSI'; Reference = 'REQ.Met'; Status = 'Pass' }
            [pscustomobject]@{ Target = 'DC1'; Profile = 'BSI'; Reference = 'REQ.Part'; Status = 'Accepted' }
            [pscustomobject]@{ Target = 'DC1'; Profile = 'BSI'; Reference = 'REQ.Dev'; Status = 'Pass' }
            [pscustomobject]@{ Target = 'DC1'; Profile = 'BSI'; Reference = 'REQ.Dev'; Status = 'Fail' }
            [pscustomobject]@{ Target = 'DC1'; Profile = 'BSI'; Reference = 'REQ.None'; Status = 'NotConfigured' }
        )
        $requirement = @(
            [pscustomobject]@{ Id = 'REQ.Met'; Block = 'b'; Level = 'B'; Mode = 'Checked'; Roles = @('DomainController', 'MemberServer'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.Part'; Block = 'b'; Level = 'S'; Mode = 'Partial'; Roles = @('DomainController', 'MemberServer'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.Dev'; Block = 'b'; Level = 'B'; Mode = 'Checked'; Roles = @('DomainController'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.None'; Block = 'b'; Level = 'B'; Mode = 'Checked'; Roles = @('DomainController'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.Manual'; Block = 'b'; Level = 'H'; Mode = 'Manual'; Roles = @('DomainController'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.MemberOnly'; Block = 'b'; Level = 'B'; Mode = 'Checked'; Roles = @('MemberServer'); Title = 't'; Hint = '' }
            [pscustomobject]@{ Id = 'REQ.NoCheckForRole'; Block = 'b'; Level = 'B'; Mode = 'Partial'; Roles = @('DomainController'); Title = 't'; Hint = '' }
        )
        $status = @(Get-GPOBsiStatus -Result $result -Requirement $requirement -Target @([pscustomobject]@{ Name = 'DC1'; Kind = 'Computer'; Role = 'DomainController' }))
        ($status | Where-Object Requirement -eq 'REQ.Met').Status | Should -Be 'Met'
        ($status | Where-Object Requirement -eq 'REQ.Part').Status | Should -Be 'TechnicallyMet'
        ($status | Where-Object Requirement -eq 'REQ.Dev').Status | Should -Be 'Deviation'
        ($status | Where-Object Requirement -eq 'REQ.Dev').Pass | Should -Be 1
        ($status | Where-Object Requirement -eq 'REQ.None').Status | Should -Be 'NotConfigured'
        ($status | Where-Object Requirement -eq 'REQ.Manual').Status | Should -Be 'Manual'
        $status.Requirement | Should -Not -Contain 'REQ.MemberOnly'
        $status.Requirement | Should -Not -Contain 'REQ.NoCheckForRole'
    }
}
