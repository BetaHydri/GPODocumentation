#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Contract and end-to-end tests. They protect against calling GroupPolicy / ActiveDirectory cmdlets with
# parameters that do not exist (for example -Domain on Get-GPResultantSetOfPolicy or Get-GPPermission), which
# unit tests with free-form mocks cannot detect. They run without RSAT and without a domain.

BeforeDiscovery {
    $script:HasScriptAnalyzer = [bool](Get-Module -ListAvailable -Name PSScriptAnalyzer)
}

BeforeAll {
    $script:ModuleRoot = Split-Path -Path $PSScriptRoot -Parent
    $script:ModulePath = Join-Path $script:ModuleRoot 'GPODocumentation.psm1'
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root $script:ModuleRoot

    # Parameters of the external commands as documented on Microsoft Learn (GroupPolicy) and as installed (AD).
    # A real cmdlet on the machine always wins over this table.
    $script:Contract = [ordered]@{
        'Get-GPO'                            = @{ Params = 'Guid', 'Name', 'Domain', 'Server'; Switches = 'All' }
        'Get-GPPermission'                   = @{ Params = 'Guid', 'Name', 'TargetName', 'TargetType', 'DomainName', 'Server'; Switches = 'All' }
        'Get-GPInheritance'                  = @{ Params = 'Target', 'Domain', 'Server'; Switches = @() }
        'Get-GPOReport'                      = @{ Params = 'Guid', 'Name', 'ReportType', 'Path', 'Domain', 'Server'; Switches = 'All' }
        'Backup-GPO'                         = @{ Params = 'Guid', 'Name', 'Path', 'Comment', 'Domain', 'Server'; Switches = 'All' }
        'Get-GPResultantSetOfPolicy'         = @{ Params = 'Computer', 'User', 'ReportType', 'Path'; Switches = @() }
        'Get-ADDomain'                       = @{ Params = 'Identity', 'Server', 'Credential'; Switches = 'Current' }
        'Get-ADDomainController'             = @{ Params = 'Identity', 'DomainName', 'Service', 'SiteName', 'Server', 'Credential'; Switches = 'Discover', 'ForceDiscover', 'NextClosestSite' }
        'Get-ADOrganizationalUnit'           = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
        'Get-ADRootDSE'                      = @{ Params = 'Server', 'Credential'; Switches = @() }
        'Get-ADForest'                       = @{ Params = 'Identity', 'Server', 'Credential'; Switches = 'Current' }
        'Get-ADObject'                       = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
        'Get-ADComputer'                     = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
        'Get-ADUser'                         = @{ Params = 'Identity', 'Filter', 'LDAPFilter', 'SearchBase', 'SearchScope', 'Properties', 'Server', 'Credential'; Switches = @() }
        'Get-CimInstance'                    = @{ Params = 'ClassName', 'Query', 'Namespace', 'ComputerName', 'CimSession', 'Filter', 'Property', 'QueryDialect', 'OperationTimeoutSec'; Switches = @() }
        'Get-ADReplicationAttributeMetadata' = @{ Params = 'Object', 'Server', 'Properties', 'Credential'; Switches = 'ShowAllLinkedValues' }
        'Get-WinEvent'                       = @{ Params = 'LogName', 'ProviderName', 'Path', 'ComputerName', 'Credential', 'MaxEvents', 'FilterXPath', 'FilterHashtable', 'FilterXml'; Switches = 'Oldest', 'Force', 'ListLog', 'ListProvider' }
    }
    $script:CommonParameter = [System.Management.Automation.Cmdlet]::CommonParameters +
    [System.Management.Automation.Cmdlet]::OptionalCommonParameters

    function Get-AllowedParameter {
        param([string]$Name)
        $real = Get-Command -Name $Name -CommandType Cmdlet -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($real) {
            $names = @($real.Parameters.Keys) + @($real.Parameters.Values | ForEach-Object { $_.Aliases })
        }
        else {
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
    Remove-GPODocumentationTestFunction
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
                }
                elseif ($left -is [System.Management.Automation.Language.VariableExpressionAst] -and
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
                }
                elseif ($element -is [System.Management.Automation.Language.VariableExpressionAst] -and $element.Splatted) {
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

Describe 'Publish script' {
    BeforeAll {
        $script:PublishScript = Join-Path $script:ModuleRoot 'tools\Publish-GPODocumentation.ps1'
        $script:ManifestVersion = (Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1')).ModuleVersion
        # Pester can only mock commands that exist
        foreach ($name in 'Find-Module', 'Publish-Module') {
            if (-not (Get-Command $name -ErrorAction SilentlyContinue)) { Set-Item -Path "Function:\global:$name" -Value { } }
        }
    }

    It 'never assigns a variable that has the name of one of its parameters (variable names are case-insensitive)' {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:PublishScript, [ref]$tokens, [ref]$errors)
        $parameterNames = @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath.ToLowerInvariant() })
        $assigned = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) |
            ForEach-Object { $_.Left } | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] } |
            ForEach-Object { $_.VariablePath.UserPath.ToLowerInvariant() })
        @($assigned | Where-Object { $_ -in $parameterNames }) | Should -BeNullOrEmpty
    }

    It 'stages the module and publishes it to the repository named by the parameter' {
        Mock Find-Module { $null }
        Mock Publish-Module { }
        $env:GALLERY_API_KEY_TEST = 'secret'
        try {
            & $script:PublishScript -StagingPath (Join-Path $TestDrive 'stage') -Tag "v$script:ManifestVersion" -Publish -ApiKeyVariable GALLERY_API_KEY_TEST 6>$null
        }
        finally {
            Remove-Item Env:\GALLERY_API_KEY_TEST
        }
        Should -Invoke Publish-Module -Times 1 -Exactly -ParameterFilter { $Repository -eq 'PSGallery' -and $Path -like '*GPODocumentation' }
        Test-Path (Join-Path $TestDrive 'stage\GPODocumentation\GPODocumentation.psd1') | Should -BeTrue
        Test-Path (Join-Path $TestDrive 'stage\GPODocumentation\GPODocumentation.TestHelper.ps1') | Should -BeFalse
    }

    It 'skips a version that already exists and refuses a tag that does not match the manifest' {
        Mock Find-Module { [pscustomobject]@{ Version = $script:ManifestVersion } }
        Mock Publish-Module { }
        $env:GALLERY_API_KEY_TEST = 'secret'
        try {
            & $script:PublishScript -StagingPath (Join-Path $TestDrive 'stage2') -Publish -ApiKeyVariable GALLERY_API_KEY_TEST 6>$null
        }
        finally {
            Remove-Item Env:\GALLERY_API_KEY_TEST
        }
        Should -Invoke Publish-Module -Times 0 -Exactly
        { & $script:PublishScript -StagingPath (Join-Path $TestDrive 'stage3') -Tag 'v0.0.1' 6>$null } | Should -Throw '*does not match*'
    }
}

Describe 'Module hygiene' {
    It 'exports exactly the functions listed in the manifest' {
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1')
        $exported = @((Get-Module GPODocumentation).ExportedFunctions.Keys)
        $exported | Sort-Object | Should -Be ($manifest.FunctionsToExport | Sort-Object)
    }

    It 'has a valid manifest' {
        { Test-ModuleManifest -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1') -ErrorAction Stop } | Should -Not -Throw
    }

    It 'exports only commands an administrator uses on their own (internal building blocks stay private)' {
        $exported = @((Get-Module GPODocumentation).ExportedFunctions.Keys)
        $exported.Count | Should -BeLessOrEqual 25
        foreach ($internal in 'Get-GPOInventory', 'Get-GPOSettingRow', 'Write-Utf8File', 'New-GPONotice', 'Read-GPOBatchConfig', 'Get-GPOSettingConflict') {
            $exported | Should -Not -Contain $internal
        }
        # the tests can still reach them (bound to the module scope)
        Get-Command -Name 'Get-GPOInventory' -CommandType Function | Should -Not -BeNullOrEmpty
    }

    It 'documents every exported command: synopsis, description, an example and every parameter' {
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1')
        $problems = foreach ($name in $manifest.FunctionsToExport) {
            $help = Get-Help -Name $name -Full
            if (-not $help.Synopsis -or $help.Synopsis -match "^\s*$name\s") { "${name}: no synopsis" }
            if (-not $help.Description) { "${name}: no description" }
            if (@($help.Examples.Example).Count -eq 0) { "${name}: no example" }
            foreach ($parameter in @($help.Parameters.Parameter) | Where-Object { $_.Name -notin 'WhatIf', 'Confirm' }) {
                if (-not $parameter.Description) { "${name} -$($parameter.Name): parameter is not documented" }
            }
        }
        $problems | Should -BeNullOrEmpty -Because (@($problems) -join '; ')
    }

    It 'has no PSScriptAnalyzer errors' -Skip:(-not $script:HasScriptAnalyzer) {
        $findings = @(Invoke-ScriptAnalyzer -Path $script:ModulePath -Severity Error)
        $findings | Should -BeNullOrEmpty -Because (($findings | ForEach-Object { "$($_.RuleName) line $($_.Line)" }) -join '; ')
    }
}

Describe 'Release notes from the CHANGELOG' {
    BeforeAll {
        $script:Tool = Join-Path $script:ModuleRoot 'tools\Get-ChangelogSection.ps1'
        $script:Changelog = Join-Path $TestDrive 'CHANGELOG.md'
        @'
# Changelog

## [Unreleased]

## [1.2.0] - 2026-01-02

### Added

- A new thing, see [the docs](docs/thing.md) and [the site](https://example.com/x) and [top](#top).

## [1.1.0] - 2026-01-01

### Fixed

- An old thing.
'@ | Set-Content -LiteralPath $script:Changelog -Encoding UTF8
    }

    It 'returns only the section of the requested version' {
        $text = & $script:Tool -Version 1.2.0 -ChangelogPath $script:Changelog
        $text | Should -Match '### Added'
        $text | Should -Not -Match 'An old thing'
        (& $script:Tool -Version 1.1.0 -ChangelogPath $script:Changelog) | Should -Match 'An old thing'
    }

    It 'makes relative links absolute for a tag and leaves absolute links and anchors alone' {
        $text = & $script:Tool -Version 1.2.0 -Tag v1.2.0 -Repository 'owner/repo' -ChangelogPath $script:Changelog
        $text | Should -Match '\(https://github.com/owner/repo/blob/v1.2.0/docs/thing.md\)'
        $text | Should -Match '\(https://example.com/x\)'
        $text | Should -Match '\(#top\)'
    }

    It 'has a section for the version of the manifest in the real CHANGELOG' {
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:ModuleRoot 'GPODocumentation.psd1')
        (& $script:Tool -Version $manifest.ModuleVersion).Length | Should -BeGreaterThan 20
    }

    It 'rejects a version that is not in the changelog or not a version' {
        { & $script:Tool -Version 9.9.9 -ChangelogPath $script:Changelog } | Should -Throw '*not in the changelog*'
        { & $script:Tool -Version 'x' -ChangelogPath $script:Changelog } | Should -Throw '*is not a version*'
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
        }
        finally {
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
            "<GPO $script:Ns><Computer><Enabled>true</Enabled><ExtensionData><Extension xmlns:q1=""http://www.microsoft.com/GroupPolicy/Settings/Registry""><q1:Policy><q1:Name>Turn off X</q1:Name><q1:State>$Value</q1:State><q1:Category>Windows Components/Foo</q1:Category><q1:Comment>Why this setting exists</q1:Comment></q1:Policy></Extension><Name>Registry</Name></ExtensionData></Computer><User><Enabled>true</Enabled></User></GPO>"
        }
        $script:EmptyXml = "<GPO $script:Ns><Computer><Enabled>true</Enabled></Computer><User><Enabled>true</Enabled></User></GPO>"
        $script:NewFilledXml = ${function:New-FilledXml}

        $global:GpoDocFake = @{
            Gpos = @(
                @{ Id = $a; Name = 'Baseline'; Xml = (New-FilledXml 'Enabled'); Linked = $true; Description = "Baseline for clients`nOwner: IT <ops>" }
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
        Mock -ModuleName GPODocumentation Get-ADObject {
            [pscustomobject]@{
                Name                     = '{AAAAAAAA-0000-0000-0000-000000000001}'
                gPCMachineExtensionNames = '[{35378EAC-683F-11D2-A89A-00C04FBBCFA2}{D02B1F72-3407-48AE-BA88-E8213C6761F1}][{11111111-2222-3333-4444-555555555555}{22222222-2222-3333-4444-555555555555}]'
                gPCUserExtensionNames    = $null
            }
        } -ParameterFilter { $LDAPFilter -like '*groupPolicyContainer*' }
        Mock -ModuleName GPODocumentation Get-ADReplicationAttributeMetadata {
            [pscustomobject]@{
                AttributeName                                = @($Properties)[0]
                LastOriginatingChangeTime                    = [datetime]'2026-12-07 10:12:30'
                LastOriginatingChangeDirectoryServerIdentity = 'CN=NTDS Settings,CN=DC2,CN=Servers,CN=Site1,CN=Sites,CN=Configuration,DC=f,DC=local'
            }
        }
        Mock -ModuleName GPODocumentation Get-GPO {
            foreach ($g in $global:GpoDocFake.Gpos) {
                [pscustomobject]@{
                    Id = [guid]$g.Id; DisplayName = $g.Name; Description = [string]$g.Description; GpoStatus = 'AllSettingsEnabled'
                    CreationTime = [datetime]'2026-01-01'; ModificationTime = [datetime]'2026-02-01'; Owner = 'F\Domain Admins'
                    WmiFilter = $null; Computer = [pscustomobject]@{ DSVersion = 1; SysvolVersion = 1 }
                    User = [pscustomobject]@{ DSVersion = 0; SysvolVersion = 0 }
                }
            }
        }
        Mock -ModuleName GPODocumentation Get-GPPermission {
            $entry = {
                param($name, $sid, $permission)
                [pscustomobject]@{
                    Trustee = [pscustomobject]@{ Name = $name; Sid = $sid; SidType = 'Group' }
                    Permission = $permission; Denied = $false; Inherited = $false
                }
            }
            & $entry 'Authenticated Users' 'S-1-5-11' 'GpoApply'
            & $entry 'Domain Admins' 'S-1-5-21-1-2-3-512' 'GpoEditDeleteModifySecurity'
            # The "Unlinked" GPO additionally lets the helpdesk edit it.
            if ("$Guid" -eq 'cccccccc-0000-0000-0000-000000000003') { & $entry 'Helpdesk' 'S-1-5-21-1-2-3-1105' 'GpoEdit' }
        }
        Mock -ModuleName GPODocumentation Get-GPOCpassword {
            [pscustomobject]@{ GpoId = 'cccccccc-0000-0000-0000-000000000003'; File = 'Machine\Preferences\Groups\Groups.xml'; ReadError = $null }
        }
        Mock -ModuleName GPODocumentation Get-GPORegistrySettingRow {
            if ($GpoId -eq 'aaaaaaaa-0000-0000-0000-000000000001') {
                [pscustomobject]@{
                    Scope = 'Computer'; Category = 'Registry-Werte'; Extension = 'registry.pol'
                    Setting = 'HKLM\Software\Policies\Microsoft\Edge\HomepageLocation'; Value = 'REG_SZ = https://intranet'; Comment = ''
                    Lines = @('Type=REG_SZ', 'Data=https://intranet'); Source = ''; RegHive = 'HKLM'
                    RegKey = 'Software\Policies\Microsoft\Edge'; RegValueName = 'HomepageLocation'; RegType = 'REG_SZ'; RegData = 'https://intranet'
                }
            }
        }
        Mock -ModuleName GPODocumentation Get-GPInheritance {
            $links = @()
            if ($Target -like 'OU=*') {
                $order = 0
                foreach ($g in ($global:GpoDocFake.Gpos | Where-Object { $_.Linked })) {
                    $order++
                    $links += [pscustomobject]@{ GpoId = [guid]$g.Id; DisplayName = $g.Name; Enabled = $true; Enforced = $false; Order = $order }
                }
                if ($global:GpoDocFake.Dangling) {
                    # a GPO that the account cannot read: the link is returned, but without a name
                    $links += [pscustomobject]@{ GpoId = [guid]'dddddddd-0000-0000-0000-000000000004'; DisplayName = ''; Enabled = $true; Enforced = $false; Order = 9 }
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

    It 'rates the hardening with -Benchmark, links the report in the index and never breaks the documentation' {
        $out = Join-Path $TestDrive 'bench'
        $warnings = $null
        $result = New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -SkipSysvolScan -Benchmark -BenchmarkTargetOu 'OU=Clients,DC=f,DC=local' -BenchmarkProfile CIS-L1 -WarningVariable warnings
        $warnings | Should -BeNullOrEmpty -Because (($warnings | ForEach-Object { "$_" }) -join '; ')
        foreach ($file in 'SecurityBenchmark.html', 'BenchmarkResults.csv', 'BenchmarkScores.csv', 'BenchmarkRules.csv') { Test-Path (Join-Path $result.RunPath $file) | Should -BeTrue -Because $file }
        (Get-Content -LiteralPath (Join-Path $result.RunPath 'index.html') -Raw) | Should -Match 'href="SecurityBenchmark.html"'
        $summary = Get-Content -LiteralPath (Join-Path $result.RunPath 'Summary.json') -Raw | ConvertFrom-Json
        @($summary.Benchmark).Count | Should -Be 1
        $summary.Benchmark[0].Profile | Should -Be 'CIS-L1'
        (Test-GPODocumentationIntegrity -RunPath $result.RunPath -Quiet) | Should -BeTrue

        $broken = New-GPODocumentation -OutputPath (Join-Path $TestDrive 'bench-broken') -Domain 'f.local' -Quiet -SkipSysvolScan -Benchmark -BenchmarkTargetOu 'OU=Clients,DC=f,DC=local' -BenchmarkProfile Nope -WarningVariable brokenWarning 3>$null
        $brokenWarning | Should -Match 'security benchmark failed.*Unknown benchmark profile'
        Test-Path (Join-Path $broken.RunPath 'index.html') | Should -BeTrue
        Test-Path (Join-Path $broken.RunPath 'SecurityBenchmark.html') | Should -BeFalse
        { New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -BenchmarkProfile CIS-L1 } | Should -Throw '*need -Benchmark*'
    }

    It 'shows the benchmark in the console and names the reason when it could not be produced' {
        $text = {
            param($stream)
            (@($stream | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        }
        $ok = @(New-GPODocumentation -OutputPath (Join-Path $TestDrive 'bench-console') -Domain 'f.local' -SkipSysvolScan -Benchmark -BenchmarkTargetOu 'OU=Clients,DC=f,DC=local' -BenchmarkProfile CIS-L1 6>&1)
        $okText = & $text $ok
        $okText | Should -Match 'Security benchmark'
        $okText | Should -Match 'CIS-L1'
        $okText | Should -Match 'SecurityBenchmark\.html'
        $okResult = $ok | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] } | Select-Object -Last 1
        $okResult.BenchmarkError | Should -BeNullOrEmpty
        @($okResult.Benchmark).Count | Should -Be 1

        $broken = @(New-GPODocumentation -OutputPath (Join-Path $TestDrive 'bench-console-broken') -Domain 'f.local' -SkipSysvolScan -Benchmark -BenchmarkTargetOu 'OU=Clients,DC=f,DC=local' -BenchmarkProfile Nope 6>&1 3>$null)
        $brokenText = & $text $broken
        $brokenText | Should -Match 'requested but not produced'
        $brokenText | Should -Match 'Unknown benchmark profile'
        $brokenResult = $broken | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] } | Select-Object -Last 1
        $brokenResult.BenchmarkError | Should -Match 'Unknown benchmark profile'
        $summary = Get-Content -LiteralPath (Join-Path $brokenResult.RunPath 'Summary.json') -Raw | ConvertFrom-Json
        $summary.BenchmarkError | Should -Match 'Unknown benchmark profile'
        $summary.PSObject.Properties['Benchmark'] | Should -BeNullOrEmpty

        $plain = New-GPODocumentation -OutputPath (Join-Path $TestDrive 'bench-none') -Domain 'f.local' -Quiet -SkipSysvolScan
        $plain.BenchmarkError | Should -BeNullOrEmpty
        (Get-Content -LiteralPath (Join-Path $plain.RunPath 'Summary.json') -Raw) | Should -Not -Match 'BenchmarkError'
    }

    It 'documents every domain of the forest with -Forest and reports a failing domain without stopping the others' {
        Mock -ModuleName GPODocumentation Get-ADForest { [pscustomobject]@{ Domains = @('f.local', 'child.f.local', 'broken.f.local') } }
        Mock -ModuleName GPODocumentation New-GPODocumentation {
            if ($Domain -eq 'broken.f.local') { throw 'no access to the domain' }
            [pscustomobject]@{ RunPath = "x\$Domain"; GpoCount = 3; FindingCount = 1; Domain = $Domain }
        }
        $thrown = $null
        try { $null = New-GPODocumentation -Forest -Domain 'f.local' -OutputPath (Join-Path $TestDrive 'forest') -Quiet -WarningAction SilentlyContinue } catch { $thrown = $_.Exception.Message }
        $thrown | Should -Match '1 of 3 domain\(s\) failed: broken\.f\.local: no access to the domain'
        $thrown | Should -Match "-ExcludeDomain 'broken\.f\.local'"
        foreach ($name in 'f.local', 'child.f.local', 'broken.f.local') {
            Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 1 -Exactly -ParameterFilter { $Domain -eq $name -and -not $Forest } -Because $name
        }
        Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 1 -Exactly -ParameterFilter { $Domain -eq 'f.local' }
    }

    It 'passes every switch and setting of a -Forest call on to every domain' {
        Mock -ModuleName GPODocumentation Get-ADForest { [pscustomobject]@{ Domains = @('f.local', 'child.f.local', 'tree.local') } }
        Mock -ModuleName GPODocumentation New-GPODocumentation { [pscustomobject]@{ RunPath = "x\$Domain"; GpoCount = 1; FindingCount = 0; Domain = $Domain } }
        $null = New-GPODocumentation -Forest -Domain 'f.local' -SkipBackup -SkipSites -SkipSysvolScan -SkipRegistryPol -SkipHtmlReports -SkipChangeOrigin -RequireComment `
            -StaleAfterDays 90 -KeepRuns 5 -ThrottleLimit 4 -CustomerName 'Contoso' -OutputPath (Join-Path $TestDrive 'forest4') -Quiet -WarningAction SilentlyContinue
        Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 3 -Exactly -ParameterFilter {
            $SkipBackup -and $SkipSites -and $SkipSysvolScan -and $SkipRegistryPol -and $SkipHtmlReports -and $SkipChangeOrigin -and $RequireComment -and
            $StaleAfterDays -eq 90 -and $KeepRuns -eq 5 -and $ThrottleLimit -eq 4 -and $CustomerName -eq 'Contoso' -and $Quiet -and $OutputPath -like '*forest4'
        } -Because 'each of the three domains gets all skip switches and settings'
    }

    It 'passes the benchmark settings of a -Forest call on to every domain' {
        Mock -ModuleName GPODocumentation Get-ADForest { [pscustomobject]@{ Domains = @('f.local', 'child.f.local') } }
        Mock -ModuleName GPODocumentation New-GPODocumentation { [pscustomobject]@{ RunPath = "x\$Domain"; GpoCount = 1; FindingCount = 0; Domain = $Domain } }
        $null = New-GPODocumentation -Forest -Domain 'f.local' -Benchmark -BenchmarkProfile CIS-L1, STIG -BenchmarkTargetOu 'OU=Server,DC=f,DC=local' -BenchmarkRecurse `
            -OutputPath (Join-Path $TestDrive 'forest5') -Quiet -WarningAction SilentlyContinue
        Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 2 -Exactly -ParameterFilter {
            $Benchmark -and $BenchmarkRecurse -and ($BenchmarkProfile -join ',') -eq 'CIS-L1,STIG' -and $BenchmarkTargetOu -eq 'OU=Server,DC=f,DC=local'
        }
    }

    It 'skips the domains named in -ExcludeDomain and needs -Forest for it' {
        Mock -ModuleName GPODocumentation Get-ADForest { [pscustomobject]@{ Domains = @('f.local', 'child.f.local', 'broken.f.local') } }
        Mock -ModuleName GPODocumentation New-GPODocumentation { [pscustomobject]@{ RunPath = "x\$Domain"; GpoCount = 3; FindingCount = 1; Domain = $Domain } }
        $null = New-GPODocumentation -Forest -Domain 'f.local' -ExcludeDomain 'broken.f.local' -OutputPath (Join-Path $TestDrive 'forest2') -Quiet -WarningAction SilentlyContinue
        Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 2 -Exactly -ParameterFilter { $Domain -in 'f.local', 'child.f.local' -and -not $ExcludeDomain }
        Should -Invoke -ModuleName GPODocumentation New-GPODocumentation -Times 0 -Exactly -ParameterFilter { $Domain -eq 'broken.f.local' }
        { New-GPODocumentation -Domain 'f.local' -ExcludeDomain 'x.f.local' -OutputPath (Join-Path $TestDrive 'forest3') -Quiet } | Should -Throw '*-ExcludeDomain needs -Forest*'
    }

    It 'turns module import errors into a message that names what to install' {
        Mock -ModuleName GPODocumentation Import-Module { throw [System.IO.FileNotFoundException]::new("Could not load file or assembly 'Microsoft.GroupPolicy.Management.Interop, Version=2.0.0.0'.") }
        { InModuleScope GPODocumentation { Import-GPORequiredModule -Name 'GroupPolicy' } } | Should -Throw '*Microsoft.GroupPolicy.Management.Interop*Install-WindowsFeature GPMC*'
        Mock -ModuleName GPODocumentation Import-Module { throw [System.IO.FileNotFoundException]::new("The specified module 'GroupPolicy' was not loaded because no valid module file was found in any module directory.") }
        { InModuleScope GPODocumentation { Import-GPORequiredModule -Name 'GroupPolicy' } } | Should -Throw "*Module 'GroupPolicy' not found*Install-WindowsFeature*"
        Mock -ModuleName GPODocumentation Import-Module { throw 'something else' }
        { InModuleScope GPODocumentation { Import-GPORequiredModule -Name 'GroupPolicy' } } | Should -Throw 'something else'
    }

    It 'documents without any warning (warnings would hide failing cmdlet calls)' {
        $script:Warnings | Should -BeNullOrEmpty -Because (($script:Warnings | ForEach-Object { "$_" }) -join '; ')
    }

    It 'shows banner, six progress steps and the summary on the console, and returns only the result object' {
        $script:ConsoleText | Should -Match 'documenting f\.local \(F\)'
        foreach ($step in 1..7) { $script:ConsoleText | Should -Match "\[$step/7\]" }
        $script:ConsoleText | Should -Match 'Summary'
        $script:ConsoleText | Should -Match 'linked GPO\(s\) without any setting'
        $script:ConsoleText | Should -Match 'EmptyLinked'
        @($script:Console | Where-Object { $_ -isnot [System.Management.Automation.InformationRecord] }).Count | Should -Be 1
        @($script:ConsoleText.ToCharArray() | Where-Object { [int]$_ -gt 126 }).Count | Should -Be 0
    }

    It 'offers a search over the settings on the GPO page and in the index' {
        $page = Get-ChildItem -Path (Join-Path $script:Run1.RunPath 'GPOs') -Filter 'Baseline*.html' | Select-Object -First 1
        $html = Get-Content -LiteralPath $page.FullName -Raw
        $html | Should -Match 'id="settingfilter"'
        $html | Should -Match 'function settingSearch'
        $html | Should -Match '<details class="cat">'
        (Get-Content -LiteralPath $script:Run1.IndexPath -Raw) | Should -Match 'id="gpofilter"'
    }

    It 'reads the extension GUIDs of every GPO and ignores the standard registry extensions' {
        $inventory = @(Get-GPOInventory -Domain 'f.local' -Server 'dc1.f.local' 3>$null)
        $baseline = $inventory | Where-Object DisplayName -EQ 'Baseline'
        @($baseline.ExtensionGuid) | Should -Be @('{11111111-2222-3333-4444-555555555555}', '{22222222-2222-3333-4444-555555555555}')
        @(($inventory | Where-Object DisplayName -EQ 'Unlinked').ExtensionGuid).Count | Should -Be 0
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
        foreach ($file in 'index.html', 'AllGPOs.html', 'Inventory.csv', 'Links.csv', 'LinkTargets.csv', 'EffectivePolicy.csv', 'Settings.csv', 'RegistryValues.csv', 'Findings.csv', 'Conflicts.csv', 'Summary.json', 'Manifest.sha256') {
            Test-Path -LiteralPath (Join-Path $run $file) | Should -BeTrue -Because $file
        }
        @(Get-ChildItem -Path (Join-Path $run 'GPOs') -Filter *.html).Count | Should -Be 3
        @(Get-ChildItem -Path (Join-Path $run 'Reports') -Filter *.xml).Count | Should -Be 3
        Test-Path (Join-Path $script:Out 'f.local\ChangeLog.csv') | Should -BeTrue
        Test-Path (Join-Path $script:Out 'f.local\GPOMetadata.csv') | Should -BeTrue
    }

    It 'writes the security findings, the GPO comment and the setting comment' {
        $run = $script:Run1.RunPath
        $findings = @(Import-Csv -LiteralPath (Join-Path $run 'Findings.csv') -Delimiter ';')
        ($findings | Where-Object { $_.GpoName -eq 'Unlinked' }).Code | Should -Contain 'CpasswordFound'
        $returned = @($script:Run1.Findings)
        $returned.Count | Should -Be $findings.Count
        ($returned | Out-String) | Should -Not -Match '&[a-z]+;'
        ($returned | Where-Object Code -EQ 'EmptyLinked').Finding | Should -Match 'verkn.pft, enth.lt aber keine'
        $listing = $script:Run1 | Format-List | Out-String
        $listing | Should -Match 'FindingCount'
        $listing | Should -Not -Match 'Findings\s*:'
        ($findings | Where-Object { $_.GpoName -eq 'Unlinked' }).Code | Should -Contain 'NonAdminEdit'
        ($findings | Where-Object { $_.GpoName -eq 'Baseline' }).Code | Should -Not -Contain 'NonAdminEdit'
        $inventory = @(Import-Csv -LiteralPath (Join-Path $run 'Inventory.csv') -Delimiter ';')
        ($inventory | Where-Object DisplayName -EQ 'Baseline').Description | Should -Match 'Baseline for clients'
        $settings = @(Import-Csv -LiteralPath (Join-Path $run 'Settings.csv') -Delimiter ';')
        $settings[0].PSObject.Properties.Name | Should -Contain 'Comment'
        ($settings | Where-Object { $_.GpoName -eq 'Baseline' -and $_.Extension -eq 'Registry' }).Comment | Should -Be 'Why this setting exists'
        ($settings | Where-Object { $_.GpoName -eq 'Baseline' -and $_.Extension -eq 'Registry' }).Value | Should -Not -Match 'Why this setting'
        ($settings | Where-Object { $_.GpoName -eq 'Baseline' -and $_.Extension -eq 'registry.pol' }).Setting |
        Should -Be 'HKLM\Software\Policies\Microsoft\Edge\HomepageLocation'
        $registry = @(Import-Csv -LiteralPath (Join-Path $run 'RegistryValues.csv') -Delimiter ';')
        $registry.Count | Should -Be 1
        $registry[0].Key | Should -Be 'Software\Policies\Microsoft\Edge'
        $registry[0].ValueName | Should -Be 'HomepageLocation'
        $registry[0].Type | Should -Be 'REG_SZ'
        $registry[0].Data | Should -Be 'https://intranet'
        $page = Get-ChildItem -Path (Join-Path $run 'GPOs') -Filter 'Baseline*.html' | Select-Object -First 1
        $html = Get-Content -LiteralPath $page.FullName -Raw
        $html | Should -Match 'Baseline for clients<br>Owner: IT &lt;ops&gt;'
        $html | Should -Match 'Why this setting exists'
        $html | Should -Match 'CpasswordFound|NonAdminEdit|Kommentar \(GPMC\)'
        $index = Get-Content -LiteralPath (Join-Path $run 'index.html') -Raw
        $index | Should -Match '<th>Kommentar</th>'
        $index | Should -Match 'gpofilter'
        $index | Should -Match 'CpasswordFound'
    }

    It 'writes Summary.json and a verifiable manifest' {
        $run = $script:Run1.RunPath
        $summary = Get-Content -LiteralPath (Join-Path $run 'Summary.json') -Raw | ConvertFrom-Json
        $summary.Tool | Should -Be 'GPODocumentation'
        $summary.Domain | Should -Be 'f.local'
        $summary.Counts.Gpos | Should -Be 3
        $summary.FindingsByCode.EmptyLinked | Should -Be 1
        $summary.FindingsByCode.CpasswordFound | Should -Be 1
        @($summary.Timings.PSObject.Properties).Count | Should -Be 7
        $summary.Timings.'Exporting native GPO reports' | Should -BeGreaterOrEqual 0
        $summary.DurationSeconds | Should -BeGreaterOrEqual 0
        $script:Run1.DurationSeconds | Should -BeGreaterOrEqual $summary.DurationSeconds
        $script:ConsoleText | Should -Match '(?s)\[3/7\].*?\(\d+\.\d s\)'
        @($summary.Findings).Count | Should -Be $summary.Counts.Findings
        Test-GPODocumentationIntegrity -RunPath $run -Quiet | Should -BeTrue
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
        # The result carries the changes of this run, ready for Send-GPODocumentationNotification.
        @($second.Changes | Where-Object Type -EQ 'SettingsChanged').ChangedOnDc | Should -Be 'DC2'
        $second.Forest | Should -Be 'f.local'
        $second.DomainController | Should -Be 'dc1.f.local'
        Mock -ModuleName GPODocumentation Invoke-RestMethod { $global:GpoDocFake.WebhookBody = [System.Text.Encoding]::UTF8.GetString($Body); 'ok' }
        $notification = $second | Send-GPODocumentationNotification -Uri 'https://hooks.example.com/gpo' -Format Generic
        $notification.Sent | Should -BeTrue
        $global:GpoDocFake.WebhookBody | Should -Match 'SettingsChanged'
        $global:GpoDocFake.WebhookBody | Should -Match '"changedOnDc":"DC2"'
        $log = Get-Content -LiteralPath (Join-Path $script:Out 'f.local\ChangeLog.csv') -Raw
        $log | Should -Match 'GpoRemoved'
        $log | Should -Match 'SettingsChanged'
        # Time and originating DC come from the replication metadata of the DC in use (one query per changed object).
        $log | Should -Match '"2026-12-07 10:12";"DC2";""'
        Should -Invoke -ModuleName GPODocumentation Get-ADReplicationAttributeMetadata -ParameterFilter {
            $Server -eq 'dc1.f.local' -and $Properties -contains 'versionNumber' -and $Object -like 'CN={AAAAAAAA-0000-0000-0000-000000000001},CN=Policies,CN=System,DC=f,DC=local'
        }
        (Get-Content -LiteralPath (Join-Path $script:Out 'f.local\ChangeLog.csv') -TotalCount 1) | Should -Match 'ChangedAt";"ChangedOnDc";"ChangedBy'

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

    It 'fails after writing when a finding matches -FailOnFinding and passes otherwise' {
        $out = Join-Path $TestDrive 'docs-fail'
        { New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -FailOnFinding EmptyLinked } | Should -Throw '*match -FailOnFinding*EmptyLinked*'
        @(Get-ChildItem -Path (Join-Path $out 'f.local') -Directory -Filter '2*').Count | Should -Be 1
        $ok = Join-Path $TestDrive 'docs-pass'
        { New-GPODocumentation -OutputPath $ok -Domain 'f.local' -Quiet -FailOnFinding CpasswordFound, ReportFailed } | Should -Not -Throw
    }

    It 'shows the customer name, can skip the SYSVOL scan and validates -KeepRuns' {
        $out = Join-Path $TestDrive 'docs-customer'
        $result = New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -CustomerName 'Contoso <AG>' -SkipSysvolScan
        (Get-Content -LiteralPath (Join-Path $result.RunPath 'index.html') -Raw) | Should -Match 'Contoso &lt;AG&gt;'
        (Get-Content -LiteralPath (Join-Path $result.RunPath 'Summary.json') -Raw | ConvertFrom-Json).CustomerName | Should -Be 'Contoso <AG>'
        Should -Invoke -ModuleName GPODocumentation Get-GPOCpassword -Times 0 -Exactly
        { New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -KeepRuns 1 } | Should -Throw '*KeepRuns must be 0*'
    }

    It 'can skip the native HTML reports and still reads all settings from the XML' {
        $out = Join-Path $TestDrive 'docs-xmlonly'
        $result = New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -SkipHtmlReports -SkipSysvolScan
        Should -Invoke -ModuleName GPODocumentation Get-GPOReport -Times 0 -Exactly -ParameterFilter { $ReportType -eq 'Html' }
        Test-Path -LiteralPath (Join-Path $result.RunPath 'AllGPOs.html') | Should -BeFalse
        @(Get-ChildItem -Path (Join-Path $result.RunPath 'Reports') -Filter *.html).Count | Should -Be 0
        @(Get-ChildItem -Path (Join-Path $result.RunPath 'Reports') -Filter *.xml).Count | Should -Be @($global:GpoDocFake.Gpos).Count
        $index = Get-Content -LiteralPath (Join-Path $result.RunPath 'index.html') -Raw
        $index | Should -Not -Match 'AllGPOs\.html'
        $page = Get-ChildItem -Path (Join-Path $result.RunPath 'GPOs') -Filter 'Baseline*.html' | Select-Object -First 1
        (Get-Content -LiteralPath $page.FullName -Raw) | Should -Not -Match 'Nativer GPO-Report'
        @(Import-Csv -LiteralPath (Join-Path $result.RunPath 'Settings.csv') -Delimiter ';').Count | Should -BeGreaterThan 0
    }

    It 'keeps only the newest runs with -KeepRuns' {
        $out = Join-Path $TestDrive 'docs-keep'
        foreach ($i in 1..3) {
            $null = New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -KeepRuns 2 -SkipSysvolScan
            Start-Sleep -Milliseconds 1200
        }
        $runs = @(Get-ChildItem -Path (Join-Path $out 'f.local') -Directory -Filter '2*')
        $runs.Count | Should -Be 2
        Test-Path (Join-Path $out 'f.local\ChangeLog.csv') | Should -BeTrue
        Test-Path (Join-Path $out 'f.local\State') | Should -BeTrue
    }

    It 'reports a link to a GPO that the account cannot read with its id' {
        $out = Join-Path $TestDrive 'docs-hidden'
        $global:GpoDocFake.Dangling = $true
        try {
            $run = New-GPODocumentation -OutputPath $out -Domain 'f.local' -Quiet -SkipSysvolScan
            $finding = @(Import-Csv -LiteralPath (Join-Path $run.RunPath 'Findings.csv') -Delimiter ';') | Where-Object Code -EQ 'DanglingLink'
            @($finding).Count | Should -BeGreaterThan 0
            $finding[0].Finding | Should -Match 'dddddddd-0000-0000-0000-000000000004'
            $finding[0].Finding | Should -Match 'nicht lesbare GPO'
        }
        finally {
            $global:GpoDocFake.Dangling = $false
        }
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
