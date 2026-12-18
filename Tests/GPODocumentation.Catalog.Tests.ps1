BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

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

    function New-TestStigRule {
        param($Stig, $Title, $Check, $Severity = 'medium')
        $escaped = [System.Security.SecurityElement]::Escape($Check)
        $number = $Stig -replace '\D', ''
        "<Group id=`"V-$number`"><title>g</title><Rule id=`"SV-$number`_rule`" severity=`"$Severity`"><version>$Stig</version><title>$Title</title><fixtext fixref=`"F-1`">Configure the policy to the required value.</fixtext><check system=`"C-1`"><check-content>$escaped</check-content></check></Rule></Group>"
    }

    function New-TestStigFile {
        param($Path)
        $registry = { param($hive, $path, $name, $type, $value) "If the following registry value does not exist or is not configured as specified, this is a finding:`r`n`r`nRegistry Hive: $hive`r`nRegistry Path: $path`r`nValue Name: $name`r`nValue Type: $type`r`nValue: $value`r`n`r`nThis is the default." }
        $rule = @(
            New-TestStigRule 'WN25-SO-000010' 'Windows Server 2025 must not store LAN Manager hash values.' (& $registry 'HKEY_LOCAL_MACHINE' '\SYSTEM\CurrentControlSet\Control\Lsa\' 'NoLMHash' 'REG_DWORD' '0x00000001 (1)') 'high'
            New-TestStigRule 'WN25-SO-000020' 'Windows Server 2025 must lock the session.' (& $registry 'HKEY_LOCAL_MACHINE' '\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\' 'InactivityTimeoutSecs' 'REG_DWORD' '0x00000384 (900) or less (excluding 0)')
            New-TestStigRule 'WN25-SO-000030' 'Windows Server 2025 must use a signing level.' (& $registry 'HKEY_LOCAL_MACHINE' '\SYSTEM\CurrentControlSet\Services\X\' 'Level' 'REG_DWORD' '0x00000001 (1) or 0x00000002 (2)') 'low'
            New-TestStigRule 'WN25-AU-000010' 'Windows Server 2025 must audit Logon/Logoff - Logon failures.' "Use the AuditPol tool to review.`r`n`r`nCompare the AuditPol settings with the following:`r`nLogon/Logoff >> Logon - Failure`r`n`r`nIf the system does not audit, this is a finding."
            New-TestStigRule 'WN25-UR-000010' 'Windows Server 2025 must grant network access only to the Administrators, Authenticated Users and Enterprise Domain Controllers groups on domain controllers.' "If any accounts or groups other than the following are granted the `"Access this computer from the network`" user right, this is a finding:`r`n`r`n- Administrators`r`n- Authenticated Users`r`n- Enterprise Domain Controllers`r`n`r`nFor server core installations, this does not apply."
            New-TestStigRule 'WN25-UR-000011' 'Windows Server 2025 must grant network access only to the Administrators and Authenticated Users groups on domain-joined member servers and standalone or nondomain-joined systems.' "If any accounts or groups other than the following are granted the `"Access this computer from the network`" user right, this is a finding:`r`n`r`n- Administrators`r`n- Authenticated Users"
            New-TestStigRule 'WN25-UR-000020' 'Windows Server 2025 must not allow acting as part of the operating system.' "If any accounts or groups (to include administrators), are granted the `"Act as part of the operating system`" user right, this is a finding."
            New-TestStigRule 'WN25-UR-000030' 'Windows Server 2025 must limit debugging.' "If any accounts or groups other than the following are granted the `"Debug programs`" user right, this is a finding:`r`n`r`n- Foo Bar Operators"
            New-TestStigRule 'WN25-AC-000010' 'Windows Server 2025 minimum password length must be 14 characters.' "Verify the effective setting in Local Group Policy Editor.`r`n`r`nNavigate to Computer Configuration >> Windows Settings >> Security Settings >> Account Policies >> Password Policy.`r`n`r`nIf the value for the `"Minimum password length`" is less than `"14`" characters, this is a finding."
            New-TestStigRule 'WN25-UC-000010' 'Windows Server 2025 user setting.' (& $registry 'HKEY_CURRENT_USER' '\Software\Policies\X\' 'Y' 'REG_DWORD' '0x00000001 (1)')
            New-TestStigRule 'WN25-00-000010' 'Windows Server 2025 must have a firewall.' 'Verify with the firewall console that the product is installed.'
            New-TestStigRule 'WN25-SO-000130' 'Windows Server 2025 must show the legal notice.' (& $registry 'HKEY_LOCAL_MACHINE' '\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\' 'LegalNoticeText' 'REG_SZ' 'See message text below')
            New-TestStigRule 'WN25-CC-000230' 'Windows Server 2025 AutoPlay must be disabled for all drives.' "If the following registry value does not exist or is not configured as specified, this is a finding:`r`n`r`nRegistry Hive: HKEY_LOCAL_MACHINE`r`nRegistry Path\SOFTWARE\Microsoft\Windows\CurrentVersion\policies\Explorer\`r`n`r`nValue Name: NoDriveTypeAutoRun`r`n`r`nType: REG_DWORD`r`nValue: 0x000000ff (255)"
            New-TestStigRule 'WN25-SO-000150' 'Windows Server 2025 smart card removal must lock.' "If the following registry value does not exist or is not configured as specified, this is a finding:`r`n`r`nRegistry Hive: HKEY_LOCAL_MACHINE `r`nRegistry Path: \SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\`r`n `r`nValue Name: scremoveoption`r`n`r`nValue Type: REG_SZ`r`nValue: 1 (Lock Workstation) or 2 (Force Logoff)`r`n`r`nIf configuring this on servers causes issues, document it."
            New-TestStigRule 'WN25-DC-000030' 'Windows Server 2025 Kerberos service ticket maximum lifetime must be limited to 600 minutes or less.' "This applies to domain controllers. It is not applicable for other systems.`r`n`r`nNavigate to Computer Configuration >> Policies >> Windows Settings >> Security Settings >> Account Policies >> Kerberos Policy.`r`n`r`nIf the value for `"Maximum lifetime for service ticket`" is `"0`" or greater than `"600`" minutes, this is a finding."
            New-TestStigRule 'WN25-DC-000390' 'Windows Server 2025 Deny log on as a service must be blank on domain controllers.' "If any accounts or groups are defined for the `"Deny log on as a service`" user right, this is a finding.`r`n`r`nIf any SIDs are granted the `"SeDenyServiceLogonRight`" user right, this is a finding."
            New-TestStigRule 'WN25-AU-000260' 'Windows Server 2025 must audit Policy Change - Audit Policy Change successes.' "Compare the AuditPol settings with the following.`r`n`r`nPolicy Change >> Audit Audit Policy Change - Success"
        ) -join "`n"
        @"
<?xml version="1.0" encoding="utf-8"?>
<Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1" id="MS_Windows_Server_2025_STIG">
<title>Microsoft Windows Server 2025 Security Technical Implementation Guide</title>
<plain-text id="release-info">Release: 1 Benchmark Date: 01 Jan 2026</plain-text>
$rule
</Benchmark>
"@ | Set-Content -LiteralPath $Path -Encoding UTF8
    }
}

Describe 'New-GPOBenchmarkCatalog from a baseline' {
    BeforeAll {
        $script:BaselineRoot = Join-Path $TestDrive 'baseline'
        New-TestBaselineFolder -Root (Join-Path $script:BaselineRoot 'GPOs') -Name 'MSFT Windows Server 2025 - Domain Controller' -Id 'AAAAAAAA-0000-0000-0000-000000000001'
        New-TestBaselineFolder -Root (Join-Path $script:BaselineRoot 'GPOs') -Name 'MSFT Windows Server 2025 - Domain Security' -Id 'AAAAAAAA-0000-0000-0000-000000000002'
        $script:Out = Join-Path $TestDrive 'catalogs'
        $script:Result = New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS-WS2025' -OutputPath $script:Out
    }

    It 'writes <Name>.catalog.json into the folder and reports what it wrote' {
        $script:Result.Path | Should -Be (Join-Path $script:Out 'MS-WS2025.catalog.json')
        $script:Result.Path | Should -Exist
        $script:Result.Source | Should -Be 'Baseline'
        $script:Result.Rules | Should -Be 8
        $script:Result.Skipped | Should -Be 0
        $script:Result.SkippedPath | Should -BeNullOrEmpty
    }

    It 'writes a catalog that loads again and holds exactly the checks of the baseline import' {
        $direct = @(ConvertFrom-GPOBaseline -Path $script:BaselineRoot -Name 'MS-WS2025')
        $loaded = @(Get-GPOBenchmarkCatalog -Path $script:Result.Path)
        $loaded.Count | Should -Be $direct.Count
        ($loaded | Sort-Object Id | ForEach-Object { '{0}|{1}|{2}' -f $_.Id, $_.Key, ($_.Roles -join '+') }) | Should -Be ($direct | Sort-Object Id | ForEach-Object { '{0}|{1}|{2}' -f $_.Id, $_.Key, ($_.Roles -join '+') })
        $lm = $loaded | Where-Object { $_.Key -eq 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash' -and $_.Roles -contains 'DomainController' }
        $lm.Expect[0].Operator | Should -Be 'Equals'
        $lm.Expect[0].Value | Should -Be 1
        $lm.Expect[0].Profiles | Should -Be 'MS-WS2025'
        ($loaded | Where-Object Key -eq 'right:setcbprivilege' | Select-Object -First 1).Expect[0].Operator | Should -Be 'MembersEmpty'
        ($loaded | Where-Object Key -eq 'right:sedebugprivilege' | Select-Object -First 1).Expect[0].Allowed | Should -Be 'S-1-5-32-544'
        ($loaded | Where-Object { $_.Key -eq 'account:minimumpasswordlength' -and @($_.Roles).Count -eq 2 }).DomainLevelOnly | Should -BeTrue
    }

    It 'keeps the case of the registry path in the file (the key is only lower case internally)' {
        $text = Get-Content -LiteralPath $script:Result.Path -Raw
        $text | Should -Match '"Key":\s*"System\\\\CurrentControlSet\\\\Control\\\\Lsa"'
        $text | Should -Match '"ValueName":\s*"NoLMHash"'
        $text | Should -Match '"Hive":\s*"HKLM"'
    }

    It 'refuses to replace a catalog without -Force and writes nothing with -WhatIf' {
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS-WS2025' -OutputPath $script:Out } | Should -Throw '*already exists*-Force*'
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS-WS2025' -OutputPath $script:Out -Force } | Should -Not -Throw
        $null = New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS-Other' -OutputPath $script:Out -WhatIf
        Join-Path $script:Out 'MS-Other.catalog.json' | Should -Not -Exist
    }

    It 'accepts a file name as output path' {
        $file = Join-Path $TestDrive 'sub\mine.json'
        (New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS-X' -OutputPath $file).Path | Should -Be $file
        $file | Should -Exist
    }

    It 'rejects names that cannot be a profile name, a missing source and a call without a source' {
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'MS WS2025' } | Should -Throw
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name 'a,b' } | Should -Throw
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -Name '..\x' } | Should -Throw
        { New-GPOBenchmarkCatalog -BaselinePath (Join-Path $TestDrive 'missing') -Name 'X' -OutputPath $TestDrive } | Should -Throw '*is not a folder*'
        { New-GPOBenchmarkCatalog -BaselinePath $script:BaselineRoot -StigPath $script:BaselineRoot -Name 'X' } | Should -Throw
        $command = Get-Command New-GPOBenchmarkCatalog
        @($command.ParameterSets.Name | Sort-Object) | Should -Be @('Baseline', 'Effective', 'Stig')
        $command.DefaultParameterSet | Should -BeNullOrEmpty -Because 'a default set with a mandatory path would prompt in unattended runs'
    }
}

Describe 'New-GPOBenchmarkCatalog from a DISA STIG' {
    BeforeAll {
        $script:StigFile = Join-Path $TestDrive 'U_MS_Windows_Server_2025_STIG_V1R1_Manual-xccdf.xml'
        New-TestStigFile -Path $script:StigFile
        $script:Stig = ConvertFrom-GPOStig -Path $script:StigFile -Name 'STIG-WS2025'
        $script:ById = @{}
        foreach ($entry in $script:Stig.Rule) { $script:ById[$entry.Id] = $entry }
    }

    It 'reads the title and release of the STIG and converts what Group Policy can test' {
        $script:Stig.Title | Should -Be 'Microsoft Windows Server 2025 Security Technical Implementation Guide'
        $script:Stig.Release | Should -Match 'Release: 1'
        $script:Stig.Rule.Count | Should -Be 13
        $script:Stig.Skipped.Count | Should -Be 4
    }

    It 'converts registry values: exact value, "or less (excluding 0)" and alternatives; the severity follows CAT I, II and III' {
        $exact = $script:ById['WN25-SO-000010']
        $exact.Key | Should -Be 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash'
        $exact.Expect[0].Operator | Should -Be 'Equals'
        $exact.Expect[0].Value | Should -Be 1
        $exact.Severity | Should -Be 'High'
        $exact.Reference | Should -Be 'V-25000010 / SV-25000010_rule'
        $limit = $script:ById['WN25-SO-000020'].Expect[0]
        $limit.Operator | Should -Be 'AtMost'
        $limit.Value | Should -Be 900
        $limit.NotZero | Should -BeTrue
        $either = $script:ById['WN25-SO-000030']
        $either.Expect[0].Operator | Should -Be 'OneOf'
        $either.Expect[0].Values | Should -Be @(1, 2)
        $either.Severity | Should -Be 'Low'
    }

    It 'converts audit subcategories into AuditFlags checks with the right GUID' {
        $audit = $script:ById['WN25-AU-000010']
        $audit.Key | Should -Be 'audit:{0cce9215-69ae-11d9-bed3-505054503030}'
        $audit.Expect[0].Operator | Should -Be 'AuditFlags'
        $audit.Expect[0].Value | Should -Be 'Failure'
    }

    It 'converts user rights (only the listed groups, or no one) and takes the role from the title' {
        $dc = $script:ById['WN25-UR-000010']
        $dc.Key | Should -Be 'right:senetworklogonright'
        $dc.Roles | Should -Be @('DomainController')
        $dc.Expect[0].Operator | Should -Be 'MembersOnly'
        $dc.Expect[0].Allowed | Should -Be @('S-1-5-32-544', 'S-1-5-11', 'S-1-5-9')
        $member = $script:ById['WN25-UR-000011']
        $member.Roles | Should -Be @('MemberServer')
        $member.Expect[0].Allowed | Should -Be @('S-1-5-32-544', 'S-1-5-11')
        $none = $script:ById['WN25-UR-000020']
        $none.Key | Should -Be 'right:setcbprivilege'
        $none.Expect[0].Operator | Should -Be 'MembersEmpty'
        @($none.Roles).Count | Should -Be 2
    }

    It 'converts account policy limits and marks them domain level' {
        $length = $script:ById['WN25-AC-000010']
        $length.Key | Should -Be 'account:minimumpasswordlength'
        $length.Expect[0].Operator | Should -Be 'AtLeast'
        $length.Expect[0].Value | Should -Be 14
        $length.DomainLevelOnly | Should -BeTrue
    }

    It 'copes with the irregular text of the real STIGs: missing colons, text options, Kerberos policy, constants as right names, doubled "Audit"' {
        $autoplay = $script:ById['WN25-CC-000230']
        $autoplay.Key | Should -Be 'reg:hklm\software\microsoft\windows\currentversion\policies\explorer\nodrivetypeautorun'
        $autoplay.Expect[0].Value | Should -Be 255
        $option = $script:ById['WN25-SO-000150'].Expect[0]
        $option.Operator | Should -Be 'OneOf'
        $option.Values | Should -Be @('1', '2')
        $kerberos = $script:ById['WN25-DC-000030']
        $kerberos.Key | Should -Be 'account:maxserviceage'
        $kerberos.Expect[0].Operator | Should -Be 'AtMost'
        $kerberos.Expect[0].Value | Should -Be 600
        $kerberos.Expect[0].NotZero | Should -BeTrue
        $kerberos.Roles | Should -Be @('DomainController')
        $script:ById['WN25-DC-000390'].Key | Should -Be 'right:sedenyservicelogonright'
        $script:ById['WN25-DC-000390'].Expect[0].Operator | Should -Be 'MembersEmpty'
        $script:ById['WN25-AU-000260'].Key | Should -Be 'audit:{0cce922f-69ae-11d9-bed3-505054503030}'
        $script:ById['WN25-AU-000260'].Expect[0].Value | Should -Be 'Success'
    }

    It 'lists what it could not convert, with the reason' {
        $reason = @{}
        foreach ($entry in $script:Stig.Skipped) { $reason[$entry.StigId] = $entry.Reason }
        $reason['WN25-UC-000010'] | Should -Match 'HKLM'
        $reason['WN25-00-000010'] | Should -Match 'manual review'
        $reason['WN25-UR-000030'] | Should -Match "no SID known for 'Foo Bar Operators'"
        $reason['WN25-SO-000130'] | Should -Match 'not machine readable'
    }

    It 'compares a quoted security option string (SettingString="1") with the plain value of a STIG' {
        Test-GPOBenchmarkEqual -Actual '"1"' -Expected 1 | Should -BeTrue
        Test-GPOBenchmarkEqual -Actual '"Lock Workstation"' -Expected 'lock workstation' | Should -BeTrue
        Test-GPOBenchmarkEqual -Actual '"2"' -Expected 1 | Should -BeFalse
    }

    It 'writes a catalog from the STIG ZIP, the skipped list next to it, and the catalog loads again' {
        $zip = Join-Path $TestDrive 'U_MS_Windows_Server_2025_STIG.zip'
        $stage = Join-Path $TestDrive 'zipstage'
        $null = New-Item -ItemType Directory -Path $stage
        Copy-Item -LiteralPath $script:StigFile -Destination $stage
        Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip
        $out = Join-Path $TestDrive 'stigout'
        $result = New-GPOBenchmarkCatalog -StigPath $zip -Name 'STIG-WS2025' -OutputPath $out
        $result.Source | Should -Be 'Stig'
        $result.Rules | Should -Be 13
        $result.Skipped | Should -Be 4
        $result.SkippedPath | Should -Be (Join-Path $out 'STIG-WS2025.catalog.skipped.csv')
        @(Import-Csv -LiteralPath $result.SkippedPath -Delimiter ';').Count | Should -Be 4
        $loaded = @(Get-GPOBenchmarkCatalog -Path $result.Path)
        $loaded.Count | Should -Be 13
        @($loaded | ForEach-Object { $_.Expect[0].Profiles }) | Select-Object -Unique | Should -Be 'STIG-WS2025'
        (Get-GPOBenchmarkProfileName -Rule $loaded) | Should -Contain 'STIG-WS2025'
        $loaded | Where-Object Id -eq 'WN25-SO-000010' | ForEach-Object { $_.Remediation } | Should -Match 'Configure the policy'
        (Get-ChildItem -Path ([System.IO.Path]::GetTempPath()) -Directory -Filter 'gpostig-*' -ErrorAction SilentlyContinue).Count | Should -Be 0 -Because 'the extracted ZIP is removed again'
    }

    It 'explains a folder without a STIG, several STIGs, a missing path and a nothing-to-convert STIG' {
        $empty = Join-Path $TestDrive 'nostig'
        $null = New-Item -ItemType Directory -Path $empty
        { New-GPOBenchmarkCatalog -StigPath $empty -Name 'X' -OutputPath $TestDrive } | Should -Throw '*contains no STIG*'
        { New-GPOBenchmarkCatalog -StigPath (Join-Path $TestDrive 'missing.zip') -Name 'X' -OutputPath $TestDrive } | Should -Throw '*does not exist*'
        $two = Join-Path $TestDrive 'twostigs'
        $null = New-Item -ItemType Directory -Path $two
        Copy-Item -LiteralPath $script:StigFile -Destination (Join-Path $two 'A-xccdf.xml')
        Copy-Item -LiteralPath $script:StigFile -Destination (Join-Path $two 'B-xccdf.xml')
        { New-GPOBenchmarkCatalog -StigPath $two -Name 'X' -OutputPath $TestDrive } | Should -Throw '*contains 2 STIGs*'
        $manual = Join-Path $TestDrive 'manual-xccdf.xml'
        @"
<Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1"><title>T</title>
$(New-TestStigRule 'WN25-00-000001' 'Manual' 'Check by hand.')
</Benchmark>
"@ | Set-Content -LiteralPath $manual -Encoding UTF8
        { New-GPOBenchmarkCatalog -StigPath $manual -Name 'X' -OutputPath $TestDrive } | Should -Throw '*No check could be created*'
        Join-Path $TestDrive 'X.catalog.json' | Should -Not -Exist
    }

    It 'refuses an XML file with a DOCTYPE (no entity expansion)' {
        $bad = Join-Path $TestDrive 'dtd-xccdf.xml'
        '<?xml version="1.0"?><!DOCTYPE Benchmark [<!ENTITY x "y">]><Benchmark xmlns="http://checklists.nist.gov/xccdf/1.1"><title>&x;</title></Benchmark>' | Set-Content -LiteralPath $bad
        { ConvertFrom-GPOStig -Path $bad -Name 'X' } | Should -Throw
    }
}

Describe 'Converted catalogs in a benchmark run and the sample script' {
    BeforeAll {
        $run = Join-Path $TestDrive 'corp.local\20261209-080000'
        $null = New-Item -ItemType Directory -Path $run -Force
        $dc = 'OU=Domain Controllers,DC=corp,DC=local'
        $gpo = 'aaaaaaaa-0000-0000-0000-000000000001'
        Write-CsvFile -Path (Join-Path $run 'Inventory.csv') -InputObject @(
            [pscustomobject]@{ Id = $gpo; DisplayName = 'DC Policy'; Status = 'AllSettingsEnabled'; WmiFilterName = ''; SecurityFiltering = 'Authenticated Users' })
        Write-CsvFile -Path (Join-Path $run 'Links.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'Domain Controllers'; Target = $dc; InheritanceBlocked = 'False'; Order = '1'; GpoId = $gpo; GpoName = 'DC Policy'; Enabled = 'True'; Enforced = 'False' })
        Write-CsvFile -Path (Join-Path $run 'LinkTargets.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'Domain'; Name = 'corp.local'; DistinguishedName = 'DC=corp,DC=local'; BlockInheritance = 'False'; LinkCount = '0' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Domain Controllers'; DistinguishedName = $dc; BlockInheritance = 'False'; LinkCount = '1' })
        Write-CsvFile -Path (Join-Path $run 'EffectivePolicy.csv') -InputObject @(
            [pscustomobject]@{ Target = $dc; TargetName = 'Domain Controllers'; Precedence = '1'; GpoId = $gpo; GpoName = 'DC Policy'; LinkedAt = $dc; LinkOrder = '1'; Enforced = 'False' })
        Write-CsvFile -Path (Join-Path $run 'Settings.csv') -InputObject @(
            [pscustomobject]@{ GpoId = $gpo; GpoName = 'DC Policy'; Scope = 'Computer'; Category = 'Registry-Werte'; Extension = 'registry.pol'; Setting = 'HKLM\System\CurrentControlSet\Control\Lsa\NoLMHash'; Value = 'REG_DWORD = 1'; Comment = '' })
        $script:Run = $run
        $script:Stig = Join-Path $TestDrive 'U_MS_Windows_Server_2025_STIG_V1R1_Manual-xccdf.xml'
        New-TestStigFile -Path $script:Stig
        $script:Baseline = Join-Path $TestDrive 'baseline2025'
        New-TestBaselineFolder -Root (Join-Path $script:Baseline 'GPOs') -Name 'MSFT Windows Server 2025 - Domain Controller' -Id 'AAAAAAAA-0000-0000-0000-000000000011'
        $script:Sample = Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'Examples\New-BenchmarkCatalogs.sample.ps1'
    }

    It 'rates a run against a catalog from a STIG: the converted check passes and the Id is the STIG ID' {
        $file = (New-GPOBenchmarkCatalog -StigPath $script:Stig -Name 'STIG-WS2025' -OutputPath (Join-Path $TestDrive 'c1')).Path
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -CatalogPath $file -Profile 'STIG-WS2025' -OutputPath (Join-Path $TestDrive 'o1') -Quiet
        @($result.Score).Count | Should -Be 1
        ($result.Result | Where-Object RuleId -eq 'WN25-SO-000010').Status | Should -Be 'Pass'
        ($result.Result | Where-Object RuleId -eq 'WN25-UR-000020').Status | Should -Not -Be 'Pass' -Because 'the run has no user rights, so the check is not configured'
    }

    It 'rates a run against a catalog from a baseline' {
        $file = (New-GPOBenchmarkCatalog -BaselinePath $script:Baseline -Name 'MS-WS2025' -OutputPath (Join-Path $TestDrive 'c2')).Path
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -CatalogPath $file -Profile 'MS-WS2025' -OutputPath (Join-Path $TestDrive 'o2') -Quiet
        ($result.Result | Where-Object { $_.RuleId -like '*nolmhash' }).Status | Should -Be 'Pass'
    }

    It 'has a sample script that converts both sources and rates the run against both catalogs' {
        $out = Join-Path $TestDrive 'sample-catalogs'
        $result = & $script:Sample -StigZip $script:Stig -StigName 'STIG-WS2025' -BaselineFolder $script:Baseline -BaselineName 'MS-WS2025' -CatalogFolder $out -RunPath $script:Run 6>$null
        Join-Path $out 'STIG-WS2025.catalog.json' | Should -Exist
        Join-Path $out 'MS-WS2025.catalog.json' | Should -Exist
        @($result.Score | ForEach-Object { $_.Profile } | Select-Object -Unique | Sort-Object) | Should -Be @('MS-WS2025', 'STIG-WS2025')
        Join-Path $script:Run 'BenchmarkCatalogs\SecurityBenchmark.html' | Should -Exist
        { & $script:Sample -StigZip $script:Stig -CatalogFolder $out 6>$null } | Should -Throw '*already exists*'
        { & $script:Sample } | Should -Throw '*Specify -StigZip and/or -BaselineFolder*'
    }
}

Describe 'New-GPOBenchmarkCatalog from the effective policy of a run (customer baseline)' {
    BeforeAll {
        $dc = 'OU=Domain Controllers,DC=corp,DC=local'
        $srv = 'OU=Server,DC=corp,DC=local'
        $domain = 'DC=corp,DC=local'
        $baseline = 'aaaaaaaa-0000-0000-0000-000000000001'
        $customer = 'bbbbbbbb-0000-0000-0000-000000000002'
        $filtered = 'cccccccc-0000-0000-0000-000000000003'
        $default = 'dddddddd-0000-0000-0000-000000000004'
        $run = Join-Path $TestDrive 'corp.local\20261210-080000'
        $null = New-Item -ItemType Directory -Path $run -Force
        $gpo = {
            param($id, $name, $wmi)
            [pscustomobject]@{ Id = $id; DisplayName = $name; Status = 'AllSettingsEnabled'; WmiFilterName = $wmi; SecurityFiltering = 'Authenticated Users' }
        }
        Write-CsvFile -Path (Join-Path $run 'Inventory.csv') -InputObject @(
            (& $gpo $baseline 'MS Baseline DC' ''), (& $gpo $customer 'Customer Hardening' ''), (& $gpo $filtered 'Customer Extra' 'Only Win2025'), (& $gpo $default 'Default Domain Policy' ''))
        Write-CsvFile -Path (Join-Path $run 'Links.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'OU'; TargetName = 'Domain Controllers'; Target = $dc; InheritanceBlocked = 'False'; Order = '1'; GpoId = $customer; GpoName = 'Customer Hardening'; Enabled = 'True'; Enforced = 'False' })
        Write-CsvFile -Path (Join-Path $run 'LinkTargets.csv') -InputObject @(
            [pscustomobject]@{ Scope = 'Domain'; Name = 'corp.local'; DistinguishedName = $domain; BlockInheritance = 'False'; LinkCount = '1' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Domain Controllers'; DistinguishedName = $dc; BlockInheritance = 'False'; LinkCount = '3' }
            [pscustomobject]@{ Scope = 'OU'; Name = 'Server'; DistinguishedName = $srv; BlockInheritance = 'False'; LinkCount = '1' })
        $order = {
            param($target, $name, $precedence, $id, $gpoName, $linkedAt)
            [pscustomobject]@{ Target = $target; TargetName = $name; Precedence = "$precedence"; GpoId = $id; GpoName = $gpoName; LinkedAt = $linkedAt; LinkOrder = '1'; Enforced = 'False' }
        }
        Write-CsvFile -Path (Join-Path $run 'EffectivePolicy.csv') -InputObject @(
            (& $order $dc 'Domain Controllers' 1 $customer 'Customer Hardening' $dc), (& $order $dc 'Domain Controllers' 2 $baseline 'MS Baseline DC' $dc)
            (& $order $dc 'Domain Controllers' 3 $filtered 'Customer Extra' $dc), (& $order $dc 'Domain Controllers' 4 $default 'Default Domain Policy' $domain)
            (& $order $srv 'Server' 1 $customer 'Customer Hardening' $srv))
        $row = {
            param($id, $name, $category, $setting, $value)
            [pscustomobject]@{ GpoId = $id; GpoName = $name; Scope = 'Computer'; Category = $category; Extension = 'x'; Setting = $setting; Value = $value; Comment = '' }
        }
        $reg = 'Registry-Werte'
        $sec = 'Sicherheitseinstellungen'
        Write-CsvFile -Path (Join-Path $run 'Settings.csv') -InputObject @(
            (& $row $baseline 'MS Baseline DC' $reg 'HKLM\System\CurrentControlSet\Control\Lsa\NoLMHash' 'REG_DWORD = 1')
            (& $row $baseline 'MS Baseline DC' $reg 'HKLM\System\CurrentControlSet\Control\Lsa\LmCompatibilityLevel' 'REG_DWORD = 3')
            (& $row $baseline 'MS Baseline DC' $sec 'SeDebugPrivilege' 'Member/SID=S-1-5-32-544; Member/Name=BUILTIN\Administrators')
            (& $row $customer 'Customer Hardening' $reg 'HKLM\System\CurrentControlSet\Control\Lsa\LmCompatibilityLevel' 'REG_DWORD = 5')
            (& $row $customer 'Customer Hardening' $reg 'HKLM\Software\Microsoft\Windows\CurrentVersion\policies\Explorer\NoDriveTypeAutoRun' 'REG_DWORD = 255')
            (& $row $customer 'Customer Hardening' $sec 'PasswordHistorySize' 'SettingNumber=5; Type=Password')
            (& $row $filtered 'Customer Extra' $reg 'HKLM\Software\Policies\Microsoft\Windows\System\EnableSmartScreen' 'REG_DWORD = 1')
            (& $row $default 'Default Domain Policy' $sec 'MinimumPasswordLength' 'SettingNumber=14; Type=Password'))
        $script:Run = $run
        $script:Out = Join-Path $TestDrive 'effective'
    }

    It 'resolves the precedence: the customer GPO overrides the baseline, and the catalog names both' {
        $result = New-GPOBenchmarkCatalog -RunPath $script:Run -Name 'CUST-DC' -OutputPath $script:Out
        $result.Source | Should -Be 'Effective'
        $result.Rules | Should -Be 6
        $result.Conditional | Should -Be 1
        $result.Skipped | Should -Be 0
        $loaded = @(Get-GPOBenchmarkCatalog -Path $result.Path)
        $lm = $loaded | Where-Object Key -eq 'reg:hklm\system\currentcontrolset\control\lsa\lmcompatibilitylevel'
        $lm.Expect[0].Operator | Should -Be 'Equals'
        $lm.Expect[0].Value | Should -Be 5 -Because 'the customer GPO has the higher precedence'
        $lm.Reference | Should -Match 'GPO "Customer Hardening"; overrides: MS Baseline DC'
        $lm.Roles | Should -Be @('DomainController')
        $lm.Expect[0].Profiles | Should -Be 'CUST-DC'
        ($loaded | Where-Object Key -eq 'reg:hklm\system\currentcontrolset\control\lsa\nolmhash').Reference | Should -Be 'GPO "MS Baseline DC"'
        ($loaded | Where-Object Key -eq 'right:sedebugprivilege').Expect[0].Operator | Should -Be 'MembersExact'
        ($loaded | Where-Object Key -eq 'right:sedebugprivilege').Expect[0].Allowed | Should -Be 'S-1-5-32-544'
    }

    It 'takes account policy of a domain controller only from a GPO linked at the domain' {
        $loaded = @(Get-GPOBenchmarkCatalog -Path (Join-Path $script:Out 'CUST-DC.catalog.json'))
        $loaded | Where-Object Key -eq 'account:passwordhistorysize' | Should -BeNullOrEmpty -Because 'it is set in a GPO of the domain controller OU only'
        $length = $loaded | Where-Object Key -eq 'account:minimumpasswordlength'
        $length.Expect[0].Value | Should -Be 14
        $length.DomainLevelOnly | Should -BeTrue
    }

    It 'marks settings of a filtered GPO as conditional and can leave them out' {
        $loaded = @(Get-GPOBenchmarkCatalog -Path (Join-Path $script:Out 'CUST-DC.catalog.json'))
        ($loaded | Where-Object Key -like '*enablesmartscreen').Reference | Should -Match 'conditional'
        $without = New-GPOBenchmarkCatalog -RunPath $script:Run -Name 'CUST-DC2' -OutputPath $script:Out -ExcludeConditional
        $without.Rules | Should -Be 5
        $without.Conditional | Should -Be 0
    }

    It 'a run rated against its own customer baseline passes every check' {
        $result = Invoke-GPOSecurityBenchmark -RunPath $script:Run -CatalogPath (Join-Path $script:Out 'CUST-DC.catalog.json') -Profile 'CUST-DC' -OutputPath (Join-Path $TestDrive 'own-out') -Quiet
        $score = @($result.Score)[0]
        $score.Checks | Should -Be 6
        $score.Pass | Should -Be 6
        $score.Fail | Should -Be 0
        $score.NotConfigured | Should -Be 0
    }

    It 'makes built-in domain groups portable so the catalog also fits another domain' {
        $other = Join-Path $TestDrive 'corp.local\20261212-080000'
        Copy-Item -LiteralPath $script:Run -Destination $other -Recurse
        $settings = @(Import-Csv -LiteralPath (Join-Path $other 'Settings.csv') -Delimiter ';' -Encoding UTF8)
        $settings += [pscustomobject]@{ GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'MS Baseline DC'; Scope = 'Computer'; Category = 'Sicherheitseinstellungen'; Extension = 'x'; Setting = 'SeBackupPrivilege'
            Value = 'Member/SID=S-1-5-32-544; Member/SID=S-1-5-21-111-222-333-512; Member/SID=S-1-5-21-111-222-333-1104'; Comment = '' }
        Write-CsvFile -Path (Join-Path $other 'Settings.csv') -InputObject $settings
        $result = New-GPOBenchmarkCatalog -RunPath $other -Name 'CUST-PORT' -OutputPath (Join-Path $TestDrive 'portable')
        $allowed = @((Get-GPOBenchmarkCatalog -Path $result.Path | Where-Object Key -eq 'right:sebackupprivilege').Expect[0].Allowed)
        $allowed | Should -Contain '*-512' -Because 'a built-in RID is the same in every domain'
        $allowed | Should -Contain 'S-1-5-21-111-222-333-1104' -Because 'a group of the customer is specific to its domain'
        $allowed | Should -Not -Contain 'S-1-5-21-111-222-333-512'
        $rated = Invoke-GPOSecurityBenchmark -RunPath $other -CatalogPath $result.Path -Profile 'CUST-PORT' -OutputPath (Join-Path $TestDrive 'port-out') -Quiet
        @($rated.Score)[0].Fail | Should -Be 0
    }

    It 'does not turn an empty policy key (REG_NONE) into a check' {
        $other = Join-Path $TestDrive 'corp.local\20261213-080000'
        Copy-Item -LiteralPath $script:Run -Destination $other -Recurse
        $settings = @(Import-Csv -LiteralPath (Join-Path $other 'Settings.csv') -Delimiter ';' -Encoding UTF8)
        $settings += [pscustomobject]@{ GpoId = 'aaaaaaaa-0000-0000-0000-000000000001'; GpoName = 'MS Baseline DC'; Scope = 'Computer'; Category = 'Registry-Werte'; Extension = 'x'
            Setting = 'HKLM\Software\Policies\Microsoft\SystemCertificates\EFS\CRLs'; Value = 'REG_NONE = '; Comment = '' }
        Write-CsvFile -Path (Join-Path $other 'Settings.csv') -InputObject $settings
        $result = New-GPOBenchmarkCatalog -RunPath $other -Name 'CUST-NONE' -OutputPath (Join-Path $TestDrive 'none')
        $result.Rules | Should -Be 6
        @(Get-GPOBenchmarkCatalog -Path $result.Path | Where-Object Key -like '*efs\crls') | Should -BeNullOrEmpty
    }

    It 'detects when the effective policy changes against the customer baseline' {
        $changed = Join-Path $TestDrive 'corp.local\20261211-080000'
        Copy-Item -LiteralPath $script:Run -Destination $changed -Recurse
        $settings = Import-Csv -LiteralPath (Join-Path $changed 'Settings.csv') -Delimiter ';' -Encoding UTF8
        ($settings | Where-Object { $_.Setting -like '*LmCompatibilityLevel' -and $_.GpoName -eq 'Customer Hardening' }).Value = 'REG_DWORD = 3'
        Write-CsvFile -Path (Join-Path $changed 'Settings.csv') -InputObject $settings
        $result = Invoke-GPOSecurityBenchmark -RunPath $changed -CatalogPath (Join-Path $script:Out 'CUST-DC.catalog.json') -Profile 'CUST-DC' -OutputPath (Join-Path $TestDrive 'changed-out') -Quiet
        $fail = @($result.Result | Where-Object Status -eq 'Fail')
        $fail.Count | Should -Be 1
        $fail[0].Title | Should -Match 'LmCompatibilityLevel'
        $fail[0].Expected | Should -Be '= 5'
        $fail[0].Actual | Should -Be '3'
    }

    It 'has a sample script that creates the customer baseline and lists what the customer overrides' {
        $sample = Join-Path (Split-Path -Path $PSScriptRoot -Parent) 'Examples\New-CustomerBaselineCatalog.sample.ps1'
        $folder = Join-Path $TestDrive 'sample-customer'
        $stream = @(& $sample -RunPath $script:Run -Name 'CUST-SAMPLE' -CatalogFolder $folder 6>&1)
        $text = (@($stream | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        Join-Path $folder 'CUST-SAMPLE.catalog.json' | Should -Exist
        $text | Should -Match '1 of 6 checks override a setting of another GPO'
        $text | Should -Match 'Customer Hardening'
        { & $sample -RunPath $script:Run -Name 'CUST-SAMPLE' -CatalogFolder $folder 6>$null } | Should -Throw '*already exists*'
    }

    It 'uses the member server role for another OU and rejects an OU that is not in the run' {
        $result = New-GPOBenchmarkCatalog -RunPath $script:Run -Name 'CUST-MS' -TargetOu 'OU=Server,DC=corp,DC=local' -OutputPath $script:Out
        $result.Rules | Should -Be 3 -Because 'registry values plus the account policy of the GPO, which counts for a member server OU'
        $loaded = @(Get-GPOBenchmarkCatalog -Path $result.Path)
        @($loaded | ForEach-Object { $_.Roles } | Select-Object -Unique) | Should -Be 'MemberServer'
        { New-GPOBenchmarkCatalog -RunPath $script:Run -Name 'X' -TargetOu 'OU=Nope,DC=corp,DC=local' -OutputPath $TestDrive } | Should -Throw '*not a link target of the run*'
        { New-GPOBenchmarkCatalog -RunPath (Join-Path $TestDrive 'missing') -Name 'X' -OutputPath $TestDrive } | Should -Throw
    }
}

Describe 'STIG conversion tables' {
    It 'knows the GUID of every audit subcategory that the shipped catalog uses' {
        $table = InModuleScope GPODocumentation { $script:StigAuditSubcategory }
        $known = @($table.Values | ForEach-Object { 'audit:{' + $_.ToLowerInvariant() + '}' })
        $audit = @(Get-GPOBenchmarkCatalog | Where-Object MatchType -eq 'Audit')
        $audit.Count | Should -BeGreaterThan 20
        $missing = @($audit | Where-Object { $known -notcontains $_.Key } | ForEach-Object { $_.Key })
        $missing | Should -BeNullOrEmpty
        @($table.Values | Select-Object -Unique).Count | Should -Be $table.Count
    }

    It 'uses valid constants for the user rights and reads the groups of STIG lists' {
        $right = InModuleScope GPODocumentation { $script:StigUserRight }
        foreach ($constant in $right.Values) { $constant | Should -Match '^Se[A-Za-z]+(Privilege|Right)$' }
        ConvertTo-GPOStigSid -Name 'Administrators' | Should -Be 'S-1-5-32-544'
        ConvertTo-GPOStigSid -Name 'Domain Admins group' | Should -Be '*-512'
        ConvertTo-GPOStigSid -Name 'NT AUTHORITY\Authenticated Users' | Should -Be 'S-1-5-11'
        ConvertTo-GPOStigSid -Name 'Local account (see Note below)' | Should -Be 'S-1-5-113'
        ConvertTo-GPOStigSid -Name 'Unknown Group' | Should -BeNullOrEmpty
    }
}
