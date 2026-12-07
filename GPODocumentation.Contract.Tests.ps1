#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Contract and end-to-end tests. They protect against calling GroupPolicy / ActiveDirectory cmdlets with
# parameters that do not exist (for example -Domain on Get-GPResultantSetOfPolicy or Get-GPPermission), which
# unit tests with free-form mocks cannot detect. They run without RSAT and without a domain.

BeforeDiscovery {
    $script:HasScriptAnalyzer = [bool](Get-Module -ListAvailable -Name PSScriptAnalyzer)
}

BeforeAll {
    $script:ModuleRoot = $PSScriptRoot
    $script:ModulePath = Join-Path $PSScriptRoot 'GPODocumentation.psm1'
    Import-Module (Join-Path $PSScriptRoot 'GPODocumentation.psd1') -Force

    # Parameters of the external commands as documented on Microsoft Learn (GroupPolicy) and as installed (AD).
    # A real cmdlet on the machine always wins over this table.
    $script:Contract = [ordered]@{
        'Get-GPO'                      = @{ Params = 'Guid', 'Name', 'Domain', 'Server'; Switches = 'All' }
        'Get-GPPermission'             = @{ Params = 'Guid', 'Name', 'TargetName', 'TargetType', 'DomainName', 'Server'; Switches = 'All' }
        'Get-GPInheritance'            = @{ Params = 'Target', 'Domain', 'Server'; Switches = @() }
        'Get-GPOReport'                = @{ Params = 'Guid', 'Name', 'ReportType', 'Path', 'Domain', 'Server'; Switches = 'All' }
        'Backup-GPO'                   = @{ Params = 'Guid', 'Name', 'Path', 'Comment', 'Domain', 'Server'; Switches = 'All' }
        'Get-GPResultantSetOfPolicy'   = @{ Params = 'Computer', 'User', 'ReportType', 'Path'; Switches = @() }
        'Get-ADDomain'                 = @{ Params = 'Identity', 'Server', 'Credential'; Switches = 'Current' }
        'Get-ADDomainController'       = @{ Params = 'Identity', 'DomainName', 'Service', 'SiteName', 'Server', 'Credential'; Switches = 'Discover', 'ForceDiscover', 'NextClosestSite' }
        'Get-ADOrganizationalUnit'     = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
        'Get-ADRootDSE'                = @{ Params = 'Server', 'Credential'; Switches = @() }
        'Get-ADObject'                 = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
    }
    $script:CommonParameter = [System.Management.Automation.Cmdlet]::CommonParameters +
    [System.Management.Automation.Cmdlet]::OptionalCommonParameters

    function Get-AllowedParameter {
        param([string]$Name)
        $real = Get-Command -Name $Name -CommandType Cmdlet -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($real) {
            $names = @($real.Parameters.Keys) + @($real.Parameters.Values | ForEach-Object { $_.Aliases })
        } else {
            $names = @($script:Contract[$Name].Params) + @($script:Contract[$Name].Switches)
        }
        @($names) + @($script:CommonParameter) + 'WhatIf', 'Confirm'
    }

    # Global stubs with the documented signature for commands that are not installed (no RSAT on build agents).
    $script:CreatedStubs = [System.Collections.Generic.List[string]]::new()
    foreach ($commandName in $script:Contract.Keys) {
        if (Get-Command -Name $commandName -ErrorAction SilentlyContinue) { continue }
        $spec = $script:Contract[$commandName]
        $parameters = @($spec.Params | ForEach-Object { "[object]`$$_" }) + @($spec.Switches | ForEach-Object { "[switch]`$$_" })
        . ([scriptblock]::Create("function global:$commandName { [CmdletBinding()] param($($parameters -join ', ')) }"))
        $script:CreatedStubs.Add($commandName)
    }
}

AfterAll {
    foreach ($commandName in $script:CreatedStubs) { Remove-Item -Path "Function:\$commandName" -ErrorAction SilentlyContinue }
    Remove-Variable -Name GpoDocFake -Scope Global -ErrorAction SilentlyContinue
}

Describe 'Static contract: calls to GroupPolicy and ActiveDirectory cmdlets' {
    BeforeAll {
        $tokens = $null
        $errors = $null
        $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ModulePath, [ref]$tokens, [ref]$errors)
        $script:ParseErrors = @($errors)

        # Keys that are assigned to a splat variable somewhere in the enclosing function.
        function Get-SplatKey {
            param($FunctionAst, [string]$VariableName)
            $assignments = $FunctionAst.FindAll({ param($a) $a -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)
            foreach ($assignment in $assignments) {
                $left = $assignment.Left
                if ($left -is [System.Management.Automation.Language.MemberExpressionAst] -and
                    $left.Expression -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    $left.Expression.VariablePath.UserPath -eq $VariableName) {
                    $left.Member.Value
                } elseif ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    $left.VariablePath.UserPath -eq $VariableName) {
                    $hashtables = $assignment.Right.FindAll({ param($h) $h -is [System.Management.Automation.Language.HashtableAst] }, $true)
                    foreach ($hashtable in $hashtables) {
                        foreach ($pair in $hashtable.KeyValuePairs) { $pair.Item1.Value }
                    }
                }
            }
        }

        $script:Violations = [System.Collections.Generic.List[string]]::new()
        $script:CheckedCalls = 0
        $commands = $script:Ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true)
        foreach ($command in $commands) {
            $name = $command.GetCommandName()
            if (-not $name -or -not $script:Contract.Contains($name)) { continue }
            $script:CheckedCalls++
            $allowed = Get-AllowedParameter -Name $name
            $function = $command.Parent
            while ($function -and $function -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $function = $function.Parent }

            foreach ($element in $command.CommandElements) {
                if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
                    if ($element.ParameterName -notin $allowed) {
                        $script:Violations.Add("$name -$($element.ParameterName) (line $($element.Extent.StartLineNumber))")
                    }
                } elseif ($element -is [System.Management.Automation.Language.VariableExpressionAst] -and $element.Splatted) {
                    foreach ($key in (Get-SplatKey -FunctionAst $function -VariableName $element.VariablePath.UserPath)) {
                        if ($key -notin $allowed) {
                            $script:Violations.Add("$name @$($element.VariablePath.UserPath) contains key '$key' (line $($element.Extent.StartLineNumber))")
                        }
                    }
                }
            }
        }
    }

    It 'parses without syntax errors' {
        $script:ParseErrors | Should -BeNullOrEmpty
    }

    It 'finds the calls it is supposed to check' {
        $script:CheckedCalls | Should -BeGreaterThan 15
    }

    It 'passes only parameters that the called cmdlet really has (named and splatted)' {
        $script:Violations | Should -BeNullOrEmpty -Because ($script:Violations -join '; ')
    }

    It 'detects an invalid parameter (self test of the checker)' {
        $allowed = Get-AllowedParameter -Name 'Get-GPResultantSetOfPolicy'
        'Domain' | Should -Not -BeIn $allowed
        'Computer' | Should -BeIn $allowed
        'Domain' | Should -Not -BeIn (Get-AllowedParameter -Name 'Get-GPPermission')
        'DomainName' | Should -BeIn (Get-AllowedParameter -Name 'Get-GPPermission')
    }
}

Describe 'Module hygiene' {
    It 'exports exactly the functions listed in the manifest' {
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1')
        $exported = (Get-Command -Module GPODocumentation).Name
        $exported | Sort-Object | Should -Be ($manifest.FunctionsToExport | Sort-Object)
    }

    It 'has a valid manifest' {
        { Test-ModuleManifest -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1') -ErrorAction Stop } | Should -Not -Throw
    }

    It 'documents the main commands with a synopsis and an example' -ForEach @(
        @{ Name = 'New-GPODocumentation' }, @{ Name = 'Compare-GPODocumentation' }, @{ Name = 'Compare-GPO' }
        @{ Name = 'Compare-GroupPolicySettings' }, @{ Name = 'Get-EmptyGPO' }, @{ Name = 'Get-AppliedGroupPolicies' }
        @{ Name = 'Resolve-GPOTarget' }, @{ Name = 'Invoke-AsCredential' }
    ) {
        $help = Get-Help -Name $Name
        $help.Synopsis | Should -Not -BeNullOrEmpty
        $help.Synopsis | Should -Not -Match "^\s*$Name\s"
        @($help.Examples.Example).Count | Should -BeGreaterThan 0
    }

    It 'has no PSScriptAnalyzer errors' -Skip:(-not $script:HasScriptAnalyzer) {
        $findings = @(Invoke-ScriptAnalyzer -Path $script:ModulePath -Severity Error)
        $findings | Should -BeNullOrEmpty -Because (($findings | ForEach-Object { "$($_.RuleName) line $($_.Line)" }) -join '; ')
    }
}

Describe 'Parameter validation (foolproof input handling)' {
    BeforeAll {
        $script:Pw = ConvertTo-SecureString 'x' -AsPlainText -Force
        $script:File = Join-Path $TestDrive 'a-file.txt'
        Set-Content -LiteralPath $script:File -Value 'x'
        $script:Folder = Join-Path $TestDrive 'a-folder'
        $null = New-Item -ItemType Directory -Path $script:Folder
    }

    It 'accepts DNS and NetBIOS names and rejects DN, URL, backslash, blanks and wildcards' -ForEach @(
        @{ Value = 'corp.local'; Valid = $true }, @{ Value = 'CORP'; Valid = $true }, @{ Value = 'dc01.corp.local'; Valid = $true }
        @{ Value = ' corp.local '; Valid = $true }, @{ Value = 'a-b.c1.example.com'; Valid = $true }, @{ Value = 'corp.local.'; Valid = $true }
        @{ Value = 'corp\x'; Valid = $false }, @{ Value = 'ldap://dc01'; Valid = $false }, @{ Value = 'DC=corp,DC=local'; Valid = $false }
        @{ Value = 'a b'; Valid = $false }, @{ Value = ''; Valid = $false }, @{ Value = '.corp'; Valid = $false }
        @{ Value = 'corp..local'; Valid = $false }, @{ Value = '*.corp.local'; Valid = $false }
    ) {
        InModuleScope GPODocumentation -Parameters @{ Value = $Value } { Test-DnsHostName $Value } | Should -Be $Valid
    }

    It 'accepts host name, FQDN and domain\computer as computer name and rejects the rest' -ForEach @(
        @{ Value = 'SRV01'; Valid = $true }, @{ Value = 'srv.corp.local'; Valid = $true }, @{ Value = 'corp.local\SRV01'; Valid = $true }
        @{ Value = 'CORP\SRV01'; Valid = $true }, @{ Value = 'a\b\c'; Valid = $false }, @{ Value = 'srv 1'; Valid = $false }
        @{ Value = ''; Valid = $false }
    ) {
        InModuleScope GPODocumentation -Parameters @{ Value = $Value } { Test-ComputerName $Value } | Should -Be $Valid
    }

    It 'rejects an invalid -Domain or -Server before anything is executed' -ForEach @(
        @{ Command = 'New-GPODocumentation'; Parameter = 'Domain'; Value = 'ldap://dc01'; Message = '*not a valid domain name*' }
        @{ Command = 'New-GPODocumentation'; Parameter = 'Server'; Value = 'dc 01'; Message = '*not a valid server name*' }
        @{ Command = 'Get-EmptyGPO'; Parameter = 'Domain'; Value = 'DC=corp,DC=local'; Message = '*not a valid domain name*' }
        @{ Command = 'Get-EmptyGPO'; Parameter = 'Server'; Value = 'corp\dc01'; Message = '*not a valid server name*' }
        @{ Command = 'Resolve-GPOTarget'; Parameter = 'Domain'; Value = 'corp\x'; Message = '*not a valid domain name*' }
    ) {
        $arguments = @{ $Parameter = $Value }
        { & $Command @arguments } | Should -Throw $Message
    }

    It 'rejects a credential without domain part or password' {
        $bare = [pscredential]::new('admin', $script:Pw)
        $empty = [pscredential]::new('adm@corp.local', (New-Object System.Security.SecureString))
        { New-GPODocumentation -Credential $bare } | Should -Throw "*needs a domain*"
        { Get-EmptyGPO -Credential $bare } | Should -Throw "*needs a domain*"
        { Compare-GPO -ReferenceName A -DifferenceName B -Credential $bare } | Should -Throw "*needs a domain*"
        { Compare-GroupPolicySettings -ServerName1 A -ServerName2 B -Credential $bare } | Should -Throw "*needs a domain*"
        { Invoke-AsCredential -Credential $bare -ScriptBlock { 1 } } | Should -Throw "*needs a domain*"
        { Resolve-GPOTarget -Credential $empty } | Should -Throw "*empty password*"
    }

    It 'accepts UPN and DOMAIN\user credentials' {
        foreach ($user in 'adm@corp.local', 'CORP\adm') {
            Invoke-AsCredential -Credential ([pscredential]::new($user, $script:Pw)) -ScriptBlock { 'ok' } | Should -Be 'ok'
        }
    }

    It 'refuses to compare an object with itself' {
        { Compare-GPO -ReferenceName 'Baseline' -DifferenceName ' baseline ' } | Should -Throw '*same GPO*'
        { Compare-GroupPolicySettings -ServerName1 'SRV01' -ServerName2 'srv01' } | Should -Throw '*same server*'
        { Compare-GPODocumentation -ReferencePath $script:Folder -DifferencePath "$script:Folder\" } | Should -Throw '*same folder*'
    }

    It 'validates paths: files vs folders, missing folders' {
        { New-GPODocumentation -OutputPath $script:File } | Should -Throw '*existing file*'
        { Compare-GPODocumentation -DomainPath $script:Folder -OutputPath $script:File } | Should -Throw '*existing file*'
        { Compare-GroupPolicySettings -ServerName1 A -ServerName2 B -OutputFilePath $script:Folder } | Should -Throw '*existing folder*'
        { Compare-GPODocumentation -ReferencePath (Join-Path $TestDrive 'missing') -DifferencePath $script:Folder } | Should -Throw '*does not exist*'
        { Compare-GPODocumentation -DomainPath $script:File } | Should -Throw '*does not exist*'
    }

    It 'rejects empty GPO names' {
        { Compare-GPO -ReferenceName '' -DifferenceName 'B' } | Should -Throw
        { Compare-GPO -ReferenceName 'A' -DifferenceName $null } | Should -Throw
    }

    It 'resolves relative paths against the current PowerShell location' {
        $header = @{
            'Inventory.csv' = '"Id";"DisplayName";"Status"'
            'Links.csv'     = '"Scope";"TargetName";"Target";"InheritanceBlocked";"Order";"GpoId";"GpoName";"Enabled";"Enforced"'
            'Settings.csv'  = '"GpoId";"GpoName";"Scope";"Category";"Extension";"Setting";"Value"'
        }
        foreach ($run in 'runA', 'runB') {
            $dir = Join-Path $TestDrive "rel\$run"
            $null = New-Item -ItemType Directory -Path $dir -Force
            foreach ($file in $header.Keys) { Set-Content -LiteralPath (Join-Path $dir $file) -Value $header[$file] }
        }
        Push-Location (Join-Path $TestDrive 'rel')
        try {
            $result = @(Compare-GPODocumentation -ReferencePath .\runA -DifferencePath .\runB -OutputPath .\out)
        } finally {
            Pop-Location
        }
        $result.Count | Should -Be 0
        @(Get-ChildItem -Path (Join-Path $TestDrive 'rel\out') -Filter 'GPORunCompare_*.html').Count | Should -Be 1
    }
}

Describe 'End to end with contract-enforcing mocks' {
    BeforeAll {
        $a = 'aaaaaaaa-0000-0000-0000-000000000001'
        $b = 'bbbbbbbb-0000-0000-0000-000000000002'
        $c = 'cccccccc-0000-0000-0000-000000000003'
        $script:Ns = 'xmlns="http://www.microsoft.com/GroupPolicy/Settings"'
        function New-FilledXml($Value) {
            "<GPO $script:Ns><Computer><Enabled>true</Enabled><ExtensionData><Extension xmlns:q1=""http://www.microsoft.com/GroupPolicy/Settings/Registry""><q1:Policy><q1:Name>Turn off X</q1:Name><q1:State>$Value</q1:State><q1:Category>Windows Components/Foo</q1:Category></q1:Policy></Extension><Name>Registry</Name></ExtensionData></Computer><User><Enabled>true</Enabled></User></GPO>"
        }
        $script:EmptyXml = "<GPO $script:Ns><Computer><Enabled>true</Enabled></Computer><User><Enabled>true</Enabled></User></GPO>"
        $script:NewFilledXml = ${function:New-FilledXml}

        $global:GpoDocFake = @{
            Gpos = @(
                @{ Id = $a; Name = 'Baseline'; Xml = (New-FilledXml 'Enabled'); Linked = $true }
                @{ Id = $b; Name = 'Empty but linked'; Xml = $script:EmptyXml; Linked = $true }
                @{ Id = $c; Name = 'Unlinked'; Xml = (New-FilledXml 'Enabled'); Linked = $false }
            )
        }

        Mock -ModuleName GPODocumentation Get-Module { [pscustomobject]@{ Name = 'fake' } } -ParameterFilter { $ListAvailable }
        Mock -ModuleName GPODocumentation Import-Module { }
        Mock -ModuleName GPODocumentation Get-ADDomainController { [pscustomobject]@{ HostName = 'dc1.f.local' } }
        Mock -ModuleName GPODocumentation Get-ADDomain {
            [pscustomobject]@{
                DNSRoot = 'f.local'; NetBIOSName = 'F'; Forest = 'f.local'; DistinguishedName = 'DC=f,DC=local'
                DomainSID = [pscustomobject]@{ Value = 'S-1-5-21-1' }
            }
        }
        Mock -ModuleName GPODocumentation Get-ADOrganizationalUnit {
            [pscustomobject]@{ Name = 'Clients'; DistinguishedName = 'OU=Clients,DC=f,DC=local' }
        }
        Mock -ModuleName GPODocumentation Get-ADRootDSE { [pscustomobject]@{ configurationNamingContext = 'CN=Configuration,DC=f,DC=local' } }
        Mock -ModuleName GPODocumentation Get-ADObject { }
        Mock -ModuleName GPODocumentation Get-GPO {
            foreach ($g in $global:GpoDocFake.Gpos) {
                [pscustomobject]@{
                    Id = [guid]$g.Id; DisplayName = $g.Name; Description = ''; GpoStatus = 'AllSettingsEnabled'
                    CreationTime = [datetime]'2026-01-01'; ModificationTime = [datetime]'2026-02-01'; Owner = 'F\Domain Admins'
                    WmiFilter = $null; Computer = [pscustomobject]@{ DSVersion = 1; SysvolVersion = 1 }
                    User = [pscustomobject]@{ DSVersion = 0; SysvolVersion = 0 }
                }
            }
        }
        Mock -ModuleName GPODocumentation Get-GPPermission {
            [pscustomobject]@{ Trustee = [pscustomobject]@{ Name = 'Authenticated Users' }; Permission = 'GpoApply' }
        }
        Mock -ModuleName GPODocumentation Get-GPInheritance {
            $links = @()
            if ($Target -like 'OU=*') {
                $order = 0
                foreach ($g in ($global:GpoDocFake.Gpos | Where-Object { $_.Linked })) {
                    $order++
                    $links += [pscustomobject]@{ GpoId = [guid]$g.Id; DisplayName = $g.Name; Enabled = $true; Enforced = $false; Order = $order }
                }
            }
            [pscustomobject]@{ GpoInheritanceBlocked = $false; GpoLinks = $links }
        }
        Mock -ModuleName GPODocumentation Get-GPOReport {
            if ($All) { Set-Content -LiteralPath $Path -Value '<html>all</html>'; return }
            $g = if ($Name) { $global:GpoDocFake.Gpos | Where-Object { $_.Name -eq $Name } } else { $global:GpoDocFake.Gpos | Where-Object { $_.Id -eq "$Guid" } }
            if ($ReportType -eq 'Xml') { $g.Xml } else { Set-Content -LiteralPath $Path -Value "<html>$($g.Name)</html>" }
        }
        Mock -ModuleName GPODocumentation Backup-GPO {
            foreach ($g in $global:GpoDocFake.Gpos) {
                [pscustomobject]@{ GpoId = [guid]$g.Id; Id = [guid]::NewGuid(); BackupDirectory = $Path; CreationTime = Get-Date }
            }
        }
        Mock -ModuleName GPODocumentation Get-GPResultantSetOfPolicy {
            $ids = if ($Computer -like '*SRV1') { @('aaaaaaaa-0000-0000-0000-000000000001') } else { @('aaaaaaaa-0000-0000-0000-000000000001', 'bbbbbbbb-0000-0000-0000-000000000002') }
            $gpos = foreach ($id in $ids) {
                $name = ($global:GpoDocFake.Gpos | Where-Object { $_.Id -eq $id }).Name
                "<GPO><Name>$name</Name><Path><Identifier>{$id}</Identifier></Path><FilterAllowed>true</FilterAllowed><AccessDenied>false</AccessDenied></GPO>"
            }
            Set-Content -LiteralPath $Path -Value "<Rsop><ComputerResults>$($gpos -join '')</ComputerResults></Rsop>" -Encoding Unicode
        }

        $script:Out = Join-Path $TestDrive 'docs'
        $script:Warnings = $null
        $script:Console = @(New-GPODocumentation -OutputPath $script:Out -Domain 'f.local' -WarningVariable script:Warnings 6>&1)
        $script:Run1 = $script:Console | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] } | Select-Object -Last 1
        $script:ConsoleText = (@($script:Console | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) |
                ForEach-Object { "$($_.MessageData)" }) -join "`n"
    }

    It 'documents without any warning (warnings would hide failing cmdlet calls)' {
        $script:Warnings | Should -BeNullOrEmpty -Because (($script:Warnings | ForEach-Object { "$_" }) -join '; ')
    }

    It 'shows banner, six progress steps and the summary on the console, and returns only the result object' {
        $script:ConsoleText | Should -Match 'documenting f\.local \(F\)'
        foreach ($step in 1..6) { $script:ConsoleText | Should -Match "\[$step/6\]" }
        $script:ConsoleText | Should -Match 'Summary'
        $script:ConsoleText | Should -Match 'linked GPO\(s\) without any setting'
        $script:ConsoleText | Should -Match 'EmptyLinked'
        @($script:Console | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] }).Count | Should -Be 1
        @($script:ConsoleText.ToCharArray() | Where-Object { [int]$_ -gt 126 }).Count | Should -Be 0
    }

    It 'passes the right domain parameter to every external cmdlet' {
        Should -Invoke -Scope Describe -ModuleName GPODocumentation Get-GPPermission -ParameterFilter { $DomainName -eq 'f.local' -and $Server -eq 'dc1.f.local' }
        Should -Invoke -Scope Describe -ModuleName GPODocumentation Get-GPO -ParameterFilter { $Domain -eq 'f.local' -and $Server -eq 'dc1.f.local' }
        Should -Invoke -Scope Describe -ModuleName GPODocumentation Get-GPInheritance -ParameterFilter { $Domain -eq 'f.local' }
        Should -Invoke -Scope Describe -ModuleName GPODocumentation Backup-GPO -ParameterFilter { $All -and $Domain -eq 'f.local' }
    }

    It 'creates the complete output structure per domain' {
        $run = $script:Run1.RunPath
        $run | Should -BeLike (Join-Path $script:Out 'f.local*')
        foreach ($file in 'index.html', 'AllGPOs.html', 'Inventory.csv', 'Links.csv', 'Containers.csv', 'EffectivePolicy.csv', 'Settings.csv', 'Findings.csv') {
            Test-Path -LiteralPath (Join-Path $run $file) | Should -BeTrue -Because $file
        }
        @(Get-ChildItem -Path (Join-Path $run 'GPOs') -Filter *.html).Count | Should -Be 3
        @(Get-ChildItem -Path (Join-Path $run 'Reports') -Filter *.xml).Count | Should -Be 3
        Test-Path (Join-Path $script:Out 'f.local\ChangeLog.csv') | Should -BeTrue
        Test-Path (Join-Path $script:Out 'f.local\GPOMetadata.csv') | Should -BeTrue
    }

    It 'reports security filtering, links, effective order and the empty linked GPO' {
        $run = $script:Run1.RunPath
        (Import-Csv -LiteralPath (Join-Path $run 'Inventory.csv') -Delimiter ';').SecurityFiltering | Select-Object -Unique |
            Should -Be 'Authenticated Users'
        @(Import-Csv -LiteralPath (Join-Path $run 'Links.csv') -Delimiter ';').Count | Should -Be 2
        @(Import-Csv -LiteralPath (Join-Path $run 'EffectivePolicy.csv') -Delimiter ';').GpoName | Should -Contain 'Baseline'
        $findings = @(Import-Csv -LiteralPath (Join-Path $run 'Findings.csv') -Delimiter ';')
        ($findings | Where-Object { $_.GpoName -eq 'Empty but linked' }).Code | Should -Contain 'EmptyLinked'
        ($findings | Where-Object { $_.GpoName -eq 'Unlinked' }).Code | Should -Contain 'Unlinked'
        $index = Get-Content -LiteralPath (Join-Path $run 'index.html') -Raw
        $index | Should -Match 'EmptyLinked'
        $index | Should -Match 'Scope dieser Dokumentation'
        (Get-Content -LiteralPath (Join-Path $script:Out 'f.local\ChangeLog.csv') -Raw) | Should -Match 'Initial'
    }

    It 'detects what changed between two runs' {
        Start-Sleep -Milliseconds 1200
        $global:GpoDocFake.Gpos[0].Xml = & $script:NewFilledXml 'Disabled'
        $global:GpoDocFake.Gpos = @($global:GpoDocFake.Gpos | Where-Object { $_.Name -ne 'Unlinked' })
        $all2 = @(New-GPODocumentation -OutputPath $script:Out -Domain 'f.local' -Quiet -WarningVariable w2 6>&1)
        @($all2 | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }).Count | Should -Be 0 -Because '-Quiet must suppress the console output'
        $second = $all2 | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] } | Select-Object -Last 1
        $w2 | Should -BeNullOrEmpty
        $second.ChangeCount | Should -BeGreaterThan 0
        $log = Get-Content -LiteralPath (Join-Path $script:Out 'f.local\ChangeLog.csv') -Raw
        $log | Should -Match 'GpoRemoved'
        $log | Should -Match 'SettingsChanged'

        $diffAll = @(Compare-GPODocumentation -DomainPath (Join-Path $script:Out 'f.local') 6>&1)
        $diffText = (@($diffAll | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        $diffText | Should -Match 'Changes between two assessments'
        $diff = @($diffAll | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] })
        @(Compare-GPODocumentation -DomainPath (Join-Path $script:Out 'f.local') -Quiet 6>&1 |
                Where-Object { $_ -is [System.Management.Automation.InformationRecord] }).Count | Should -Be 0
        ($diff | Where-Object { $_.Area -eq 'GPO' -and $_.Change -eq 'Removed' }).GpoName | Should -Be 'Unlinked'
        $setting = $diff | Where-Object { $_.Area -eq 'Setting' -and $_.Change -eq 'Changed' }
        $setting.OldValue | Should -Match 'Enabled'
        $setting.NewValue | Should -Match 'Disabled'
    }

    It 'finds the empty linked GPO with Get-EmptyGPO' {
        $result = @(Get-EmptyGPO -Domain 'f.local' -LinkedOnly -WarningVariable w3)
        $w3 | Should -BeNullOrEmpty
        $result.GpoName | Should -Be 'Empty but linked'
        $result[0].ActivelyLinked | Should -BeTrue
    }

    It 'compares two GPOs with Compare-GPO and writes the report' {
        $out = Join-Path $TestDrive 'cmp'
        $result = @(Compare-GPO -ReferenceName 'Baseline' -DifferenceName 'Empty but linked' -Domain 'f.local' -OutputPath $out 6>$null)
        $result.Status | Should -Contain 'OnlyInReference'
        @(Get-ChildItem -Path $out -Filter 'GPOComparison_*.html').Count | Should -Be 1
        Should -Invoke -ModuleName GPODocumentation Get-GPOReport -ParameterFilter { $Name -eq 'Baseline' -and $Domain -eq 'f.local' -and $ReportType -eq 'Xml' }
    }

    It 'compares the applied GPOs of two servers with Compare-GroupPolicySettings' {
        $out = Join-Path $TestDrive 'servers\srv.csv'
        $result = @(Compare-GroupPolicySettings -ServerName1 'SRV1' -ServerName2 'SRV2' -DomainName 'f.local' -OutputFilePath $out 6>$null)
        # Only SRV2 gets "Empty but linked", which has no settings, so both servers show the same settings
        $result.Count | Should -Be 0
        Test-Path $out | Should -BeTrue
        Should -Invoke -ModuleName GPODocumentation Get-GPResultantSetOfPolicy -ParameterFilter { $Computer -eq 'f.local\SRV1' }
        Should -Invoke -ModuleName GPODocumentation Get-GPResultantSetOfPolicy -ParameterFilter { $Computer -eq 'f.local\SRV2' }
    }
}
