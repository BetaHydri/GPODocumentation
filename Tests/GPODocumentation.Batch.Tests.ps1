#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

# Tests of the batch operation (JSON configuration, secret references, several domains, notifications per target).
# New-GPODocumentation and the HTTP call are mocked, no domain and no network are needed.

BeforeAll {
    $repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root $repositoryRoot
    $script:SampleConfig = Join-Path $repositoryRoot 'Examples\batch-config.sample.json'

    $script:StubbedSecret = $false
    if (-not (Get-Command Get-Secret -ErrorAction SilentlyContinue)) {
        function global:Get-Secret { param($Name, $Vault, [switch]$AsPlainText) }
        $script:StubbedSecret = $true
    }
    $global:BatchFake = @{
        Calls = [System.Collections.Generic.List[object]]::new()
        Posts = [System.Collections.Generic.List[object]]::new()
        FailDomain = $null
        Findings = @()
        Changes = @()
    }
    Mock -ModuleName GPODocumentation Get-Secret {
        if ($Name -eq 'Missing') { throw "Secret $Name not found" }
        if ($AsPlainText) { "https://hooks.example.com/$Name" } else { [pscredential]::new("user-$Name", (ConvertTo-SecureString "pw-$Name" -AsPlainText -Force)) }
    }
    Mock -ModuleName GPODocumentation New-GPODocumentation {
        # $PSBoundParameters is empty inside a Pester mock, so the values are read from the parameter variables.
        $global:BatchFake.Calls.Add(@{
                Domain = $Domain; Server = $Server; Credential = $Credential; CustomerName = $CustomerName; OutputPath = $OutputPath
                SkipBackup = [bool]$SkipBackup; KeepRuns = $KeepRuns; Quiet = [bool]$Quiet
            })
        $domain = if ($Domain) { $Domain } else { 'local.dom' }
        if ($domain -eq $global:BatchFake.FailDomain) { throw "The domain $domain is not reachable" }
        $run = Join-Path $OutputPath "$domain\20261207-120000"
        [pscustomobject]@{
            Domain = $domain; Forest = $domain; DomainController = 'dc1'; RunPath = $run; IndexPath = (Join-Path $run 'index.html')
            GpoCount = 4; FindingCount = @($global:BatchFake.Findings).Count; Findings = @($global:BatchFake.Findings)
            Changes = @($global:BatchFake.Changes); DurationSeconds = 1
        }
    }
    Mock -ModuleName GPODocumentation Invoke-RestMethod {
        $global:BatchFake.Posts.Add(@{ Uri = $Uri; Body = [System.Text.Encoding]::UTF8.GetString($Body); Headers = $Headers })
        'ok'
    }

    $script:WriteConfig = {
        param($Object)
        $path = Join-Path $TestDrive ('cfg-{0}.json' -f [guid]::NewGuid())
        Set-Content -LiteralPath $path -Value ($Object | ConvertTo-Json -Depth 10) -Encoding UTF8
        $path
    }
    $script:Finding = [pscustomobject]@{ GpoName = 'Legacy'; Code = 'CpasswordFound'; Finding = 'GPP cpassword in SYSVOL'; GpoId = 'g9' }
    $script:Change = [pscustomobject]@{
        Date = '2026-12-07 12:04'; Type = 'SettingsChanged'; GpoId = 'g1'; GpoName = 'Baseline'; Target = ''; Detail = 'Version 1/0 -> 2/0'
        RecordedBy = 'CORP\svc'; ChangedAt = '2026-12-07 12:03'; ChangedOnDc = 'DC1'; ChangedBy = 'CORP\jan'
    }
    $env:GPODOC_TEST_URI = 'https://hooks.example.com/from-env'
}

AfterAll {
    Remove-GPODocumentationTestFunction
    Remove-Item -Path Env:\GPODOC_TEST_URI -ErrorAction SilentlyContinue
    Remove-Variable -Name BatchFake -Scope Global -ErrorAction SilentlyContinue
    if ($script:StubbedSecret) { Remove-Item -Path Function:\Get-Secret -ErrorAction SilentlyContinue }
}

Describe 'Batch configuration' {
    It 'reads the sample configuration and merges defaults, target settings and notifications' {
        $config = Read-GPOBatchConfig -Path $script:SampleConfig
        $config.OutputPath | Should -Be 'D:\GPO-Dokumentation'
        $config.Targets.Name | Should -Be @('Contoso', 'Fabrikam', 'Local', 'Archived')
        $contoso = $config.Targets | Where-Object Name -eq 'Contoso'
        $contoso.Parameters.SkipBackup | Should -BeTrue
        $contoso.Parameters.ResolveChangedBy | Should -BeTrue
        $contoso.Parameters.KeepRuns | Should -Be 30
        $contoso.FailOnFinding | Should -Be 'CpasswordFound'
        $contoso.Notification.format | Should -Be 'ServiceNow'
        $fabrikam = $config.Targets | Where-Object Name -eq 'Fabrikam'
        $fabrikam.Parameters.ContainsKey('SkipBackup') | Should -BeFalse
        $fabrikam.Notification.format | Should -Be 'Teams'
        $fabrikam.Notification.Contains('credential') | Should -BeFalse -Because 'a notification with its own format replaces the defaults'
        $local = $config.Targets | Where-Object Name -eq 'Local'
        $local.Domain | Should -BeNullOrEmpty
        $local.Notification | Should -BeNullOrEmpty
        ($config.Targets | Where-Object Name -eq 'Archived').Enabled | Should -BeFalse
    }

    It 'lets a target override single notification settings without its own format or uri' {
        $path = & $script:WriteConfig @{
            outputPath = 'X:\out'
            defaults   = @{ notification = @{ format = 'Generic'; uri = 'https://a.example.com/x'; maxItem = 10 } }
            targets    = @(@{ name = 'A'; notification = @{ maxItem = 50 } })
        }
        $config = Read-GPOBatchConfig -Path $path
        $config.Targets[0].Notification.maxItem | Should -Be 50
        $config.Targets[0].Notification.uri | Should -Be 'https://a.example.com/x'
    }

    It 'reads the security benchmark settings, lets a target switch them off and expands environment variables' {
        $baseline = Join-Path $TestDrive 'baseline'
        $null = New-Item -ItemType Directory -Path $baseline -Force
        $env:GPODOC_TEST_BASELINE = $baseline
        try {
            $path = & $script:WriteConfig @{
                outputPath = 'X:\out'
                defaults   = @{ benchmark = $true; benchmarkProfile = @('MS-Baseline', 'CIS-L1'); baselinePath = '%GPODOC_TEST_BASELINE%'; baselineName = 'MS-WS2022'; language = 'en' }
                targets    = @(
                    @{ name = 'A'; benchmarkTargetOu = @('OU=Server,DC=a,DC=local'); benchmarkRecurse = $true; evaluateWmiFilter = $true }
                    @{ name = 'B'; benchmark = $false }
                    @{ name = 'C'; benchmarkProfile = @('STIG') }
                )
            }
            $config = Read-GPOBatchConfig -Path $path
        } finally {
            Remove-Item Env:\GPODOC_TEST_BASELINE
        }
        $a = $config.Targets | Where-Object Name -eq 'A'
        $a.Parameters.Benchmark | Should -BeTrue
        $a.Parameters.BenchmarkProfile | Should -Be @('MS-Baseline', 'CIS-L1')
        $a.Parameters.BenchmarkTargetOu | Should -Be 'OU=Server,DC=a,DC=local'
        $a.Parameters.BenchmarkRecurse | Should -BeTrue
        $a.Parameters.BaselinePath | Should -Be $baseline
        $a.Parameters.BaselineName | Should -Be 'MS-WS2022'
        $a.Parameters.EvaluateWmiFilter | Should -BeTrue
        $a.Parameters.Language | Should -Be 'en'
        $b = $config.Targets | Where-Object Name -eq 'B'
        $b.Parameters.ContainsKey('Benchmark') | Should -BeFalse
        $b.Parameters.Language | Should -Be 'en' -Because 'the language is not a benchmark setting and stays when the benchmark is switched off'
        $b.Parameters.ContainsKey('BenchmarkProfile') | Should -BeFalse
        $b.Parameters.ContainsKey('BaselinePath') | Should -BeFalse
        ($config.Targets | Where-Object Name -eq 'C').Parameters.BenchmarkProfile | Should -Be 'STIG'
    }

    It 'reads catalogPath as a list of own catalog files and drops it when a target switches the benchmark off' {
        $catalog = Join-Path $TestDrive 'MS-WS2025.catalog.json'
        Set-Content -LiteralPath $catalog -Value '{ "Rules": [] }'
        $path = & $script:WriteConfig @{
            outputPath = 'X:\out'
            defaults   = @{ benchmark = $true; benchmarkProfile = @('MS-WS2025'); catalogPath = @($catalog) }
            targets    = @( @{ name = 'A' }, @{ name = 'B'; benchmark = $false } )
        }
        $config = Read-GPOBatchConfig -Path $path
        ($config.Targets | Where-Object Name -eq 'A').Parameters.CatalogPath | Should -Be $catalog
        ($config.Targets | Where-Object Name -eq 'B').Parameters.ContainsKey('CatalogPath') | Should -BeFalse
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'a profile that is not a list of texts'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmark": true, "benchmarkProfile": [ 1 ] } ] }'; Match = "*'benchmarkProfile'*non-empty list of texts*" }
        @{ Name = 'an unknown language'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "language": "fr" } ] }'; Match = "*language*'de' or 'en'*" }
        @{ Name = 'an empty baseline path'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmark": true, "baselinePath": "" } ] }'; Match = "*'baselinePath'*non-empty text*" }
        @{ Name = 'a baseline folder that does not exist'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmark": true, "baselinePath": "Z:\\nope\\baseline" } ] }'; Match = "*does not exist*" }
        @{ Name = 'a catalog file that does not exist'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmark": true, "catalogPath": [ "Z:\\nope\\x.catalog.json" ] } ] }'; Match = "*CatalogPath*does not exist*" }
        @{ Name = 'benchmark settings without "benchmark": true'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmarkProfile": [ "CIS-L1" ] } ] }'; Match = "*but not 'benchmark': true*" }
        @{ Name = 'a text where true/false is expected for benchmark'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "benchmark": "yes" } ] }'; Match = "*'benchmark'*true or false*" }
    ) {
        $path = Join-Path $TestDrive ('bad-{0}.json' -f [guid]::NewGuid())
        Set-Content -LiteralPath $path -Value $Json -Encoding UTF8
        { Read-GPOBatchConfig -Path $path } | Should -Throw $Match
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'a missing outputPath'; Json = '{ "targets": [ { "name": "A" } ] }'; Match = '*outputPath*' }
        @{ Name = 'an empty target list'; Json = '{ "outputPath": "x", "targets": [] }'; Match = '*non-empty list*' }
        @{ Name = 'an unknown setting (typo protection)'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "skipbackup": true } ] }'; Match = "*unknown setting 'skipbackup'*" }
        @{ Name = 'a text where true/false is expected'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "skipBackup": "yes" } ] }'; Match = "*'skipBackup'*true or false*" }
        @{ Name = 'a duplicate target name'; Json = '{ "outputPath": "x", "targets": [ { "name": "A" }, { "name": "a" } ] }'; Match = '*used twice*' }
        @{ Name = 'a domain configured twice'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "domain": "c.local" }, { "name": "B", "domain": "C.local" } ] }'; Match = '*configured twice*' }
        @{ Name = 'an invalid domain name'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "domain": "bad domain" } ] }'; Match = '*not a valid*' }
        @{ Name = 'keepRuns 1'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "keepRuns": 1 } ] }'; Match = '*keepRuns*' }
        @{ Name = 'an unknown finding code'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "failOnFinding": [ "Nope" ] } ] }'; Match = '*unknown finding code ''Nope''*' }
        @{ Name = 'a notification without uri'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "notification": { "format": "Teams" } } ] }'; Match = "*needs 'uri'*" }
        @{ Name = 'a notification with an unknown format'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "notification": { "format": "Mail", "uri": "https://x" } } ] }'; Match = "*needs 'format'*" }
        @{ Name = 'a literal credential'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "credential": "admin:password" } ] }'; Match = '*must be a reference*' }
        @{ Name = 'a credential from an environment variable'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "credential": { "env": "PW" } } ] }'; Match = '*environment variable*' }
        @{ Name = 'a reference with two sources'; Json = '{ "outputPath": "x", "targets": [ { "name": "A", "credential": { "secret": "a", "clixml": "b" } } ] }'; Match = '*exactly one*' }
    ) {
        $path = Join-Path $TestDrive ('bad-{0}.json' -f [guid]::NewGuid())
        Set-Content -LiteralPath $path -Value $Json -Encoding UTF8
        { Read-GPOBatchConfig -Path $path } | Should -Throw $Match
    }

    It 'rejects a missing file and invalid JSON' {
        { Read-GPOBatchConfig -Path (Join-Path $TestDrive 'missing.json') } | Should -Throw '*does not exist*'
        $path = Join-Path $TestDrive 'broken.json'
        Set-Content -LiteralPath $path -Value '{ "outputPath": ' -Encoding UTF8
        { Read-GPOBatchConfig -Path $path } | Should -Throw '*not valid JSON*'
    }
}

Describe 'Secret references' {
    It 'resolves environment variables, Clixml files and SecretManagement secrets' {
        Resolve-GPOBatchReference -Reference 'https://literal.example.com' | Should -Be 'https://literal.example.com'
        Resolve-GPOBatchReference -Reference @{ env = 'GPODOC_TEST_URI' } | Should -Be 'https://hooks.example.com/from-env'
        $credential = [pscredential]::new('adm', (ConvertTo-SecureString 'pw' -AsPlainText -Force))
        $file = Join-Path $TestDrive 'cred.xml'
        $credential | Export-Clixml -LiteralPath $file
        (Resolve-GPOBatchReference -Reference @{ clixml = $file } -As Credential).UserName | Should -Be 'adm'
        $secureFile = Join-Path $TestDrive 'secure.xml'
        (ConvertTo-SecureString 'https://secure.example.com' -AsPlainText -Force) | Export-Clixml -LiteralPath $secureFile
        Resolve-GPOBatchReference -Reference @{ clixml = $secureFile } | Should -Be 'https://secure.example.com'
        Resolve-GPOBatchReference -Reference @{ secret = 'Teams' } | Should -Be 'https://hooks.example.com/Teams'
        (Resolve-GPOBatchReference -Reference @{ secret = 'Contoso' } -As Credential).UserName | Should -Be 'user-Contoso'
    }

    It 'fails with a clear message for missing or wrong references' {
        { Resolve-GPOBatchReference -Reference @{ env = 'GPODOC_DOES_NOT_EXIST' } } | Should -Throw '*not set*'
        { Resolve-GPOBatchReference -Reference @{ clixml = (Join-Path $TestDrive 'nope.xml') } -As Credential } | Should -Throw '*not found*'
        { Resolve-GPOBatchReference -Reference @{ env = 'GPODOC_TEST_URI' } -As Credential } | Should -Throw '*environment variable*'
        { Resolve-GPOBatchReference -Reference 'plain' -As Credential } | Should -Throw '*must be a reference*'
        { Resolve-GPOBatchReference -Reference @{ other = 1 } } | Should -Throw '*needs one of*'
        { Resolve-GPOBatchReference -Reference @{ secret = 'Missing' } } | Should -Throw '*not found*'
        $file = Join-Path $TestDrive 'text.xml'
        'just text' | Export-Clixml -LiteralPath $file
        { Resolve-GPOBatchReference -Reference @{ clixml = $file } -As Credential } | Should -Throw '*does not contain a PSCredential*'
    }
}

Describe 'Invoke-GPODocumentationBatch' {
    BeforeAll {
        $script:Out = Join-Path $TestDrive 'batch-out'
        $script:Config = {
            param($Extra = @{})
            $table = @{
                outputPath = $script:Out
                defaults   = @{ skipBackup = $true; keepRuns = 30 }
                targets    = @(
                    @{
                        name = 'Contoso'; domain = 'contoso.local'; server = 'dc01.contoso.local'; customerName = 'Contoso AG'
                        credential = @{ secret = 'Contoso' }
                        notification = @{ format = 'Generic'; uri = @{ secret = 'ContosoHook' }; headers = @{ 'X-Token' = @{ env = 'GPODOC_TEST_URI' } } }
                    }
                    @{ name = 'Fabrikam'; domain = 'bad.local'; credential = @{ secret = 'Fabrikam' }; notification = @{ format = 'Generic'; uri = 'https://hooks.example.com/fab' } }
                    @{ name = 'Local'; notification = $false }
                )
            }
            foreach ($key in $Extra.Keys) { $table[$key] = $Extra[$key] }
            & $script:WriteConfig $table
        }
    }

    BeforeEach {
        $global:BatchFake.Calls.Clear()
        $global:BatchFake.Posts.Clear()
        $global:BatchFake.FailDomain = 'bad.local'
        $global:BatchFake.Findings = @($script:Finding)
        $global:BatchFake.Changes = @($script:Change)
        Remove-Item -Path $script:Out -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'documents every target with its own domain, server and credential, and continues after a failure' {
        $results = @(Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) -Quiet)
        $results.Count | Should -Be 3
        ($results | Where-Object Name -eq 'Contoso').Status | Should -Be 'Succeeded'
        ($results | Where-Object Name -eq 'Contoso').GpoCount | Should -Be 4
        ($results | Where-Object Name -eq 'Contoso').ChangeCount | Should -Be 1
        ($results | Where-Object Name -eq 'Fabrikam').Status | Should -Be 'Failed'
        ($results | Where-Object Name -eq 'Fabrikam').Error | Should -Match 'not reachable'
        ($results | Where-Object Name -eq 'Local').Domain | Should -Be 'local.dom'
        $global:BatchFake.Calls.Count | Should -Be 3
        $contoso = $global:BatchFake.Calls | Where-Object { $_.Domain -eq 'contoso.local' }
        $contoso.Server | Should -Be 'dc01.contoso.local'
        $contoso.Credential.UserName | Should -Be 'user-Contoso'
        $contoso.CustomerName | Should -Be 'Contoso AG'
        $contoso.OutputPath | Should -Be $script:Out
        $contoso.SkipBackup | Should -BeTrue
        $contoso.KeepRuns | Should -Be 30
        $contoso.Quiet | Should -BeTrue
        $local = $global:BatchFake.Calls | Where-Object { -not $_.Domain }
        $local.Credential | Should -BeNullOrEmpty -Because 'a target without credential runs as the current account'
        $local.Server | Should -BeNullOrEmpty
    }

    It 'writes a summary file without secrets and prints a console summary' {
        $console = @(Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) 6>&1)
        $text = (@($console | Where-Object { $_ -is [System.Management.Automation.InformationRecord] }) | ForEach-Object { "$($_.MessageData)" }) -join "`n"
        $text | Should -Match 'batch, 3 target\(s\)'
        $text | Should -Match 'Contoso'
        $text | Should -Match '\[FAIL\]'
        $text | Should -Match 'Summary'
        @($text.ToCharArray() | Where-Object { [int]$_ -gt 126 }).Count | Should -Be 0
        $file = Get-ChildItem -Path (Join-Path $script:Out 'Batch') -Filter 'batch-*.json'
        $file.Count | Should -Be 1
        $json = Get-Content -LiteralPath $file.FullName -Raw
        $json | Should -Not -Match 'pw-|hooks\.example\.com|user-'
        @((ConvertFrom-Json $json).Targets).Count | Should -Be 3
    }

    It 'sends the result per target and a failure notification once until the target works again' {
        $config = & $script:Config
        $null = Invoke-GPODocumentationBatch -ConfigPath $config -Quiet
        $contosoPost = $global:BatchFake.Posts | Where-Object { $_.Uri -eq 'https://hooks.example.com/ContosoHook' }
        $contosoPost.Body | Should -Match 'SettingsChanged'
        $contosoPost.Headers['X-Token'] | Should -Be 'https://hooks.example.com/from-env'
        $failPost = $global:BatchFake.Posts | Where-Object { $_.Uri -eq 'https://hooks.example.com/fab' }
        @($failPost).Count | Should -Be 1
        $failPost.Body | Should -Match 'DocumentationFailed'
        $failPost.Body | Should -Match 'not reachable'
        $failPost.Body | Should -Match '"severity":"critical"'

        $global:BatchFake.Posts.Clear()
        $second = @(Invoke-GPODocumentationBatch -ConfigPath $config -Quiet)
        @($global:BatchFake.Posts | Where-Object { $_.Uri -eq 'https://hooks.example.com/fab' }).Count | Should -Be 0 -Because 'the same failure is not reported every night'
        ($second | Where-Object Name -eq 'Fabrikam').NotificationReason | Should -Be 'nothing to report'

        # the target works again, so the memory is cleared and a new failure is reported again
        $global:BatchFake.FailDomain = $null
        $null = Invoke-GPODocumentationBatch -ConfigPath $config -Quiet
        $global:BatchFake.FailDomain = 'bad.local'
        $global:BatchFake.Posts.Clear()
        $null = Invoke-GPODocumentationBatch -ConfigPath $config -Quiet
        @($global:BatchFake.Posts | Where-Object { $_.Uri -eq 'https://hooks.example.com/fab' }).Count | Should -Be 1
    }

    It 'keeps the notification memory per target in the batch folder' {
        $null = Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) -Quiet
        @(Get-ChildItem -Path (Join-Path $script:Out 'Batch\State\Fabrikam') -Filter 'Notifications-*.json').Count | Should -Be 1
        @(Get-ChildItem -Path (Join-Path $script:Out 'Batch\State\Contoso') -Filter 'Notifications-*.json').Count | Should -Be 1
        (Get-ChildItem -Path (Join-Path $script:Out 'Batch\State') -Recurse -Filter '*.json' | Get-Content -Raw) -join '' | Should -Not -Match 'hooks\.example\.com'
    }

    It 'reports a notification that could not be sent without losing the documentation' {
        $global:BatchFake.FailDomain = $null
        $config = & $script:WriteConfig @{
            outputPath = $script:Out
            targets    = @(@{ name = 'A'; domain = 'a.local'; notification = @{ format = 'Generic'; uri = @{ secret = 'Missing' } } })
        }
        $results = @(Invoke-GPODocumentationBatch -ConfigPath $config -Quiet)
        $results[0].Status | Should -Be 'Succeeded'
        $results[0].NotificationSent | Should -BeFalse
        $results[0].NotificationReason | Should -Match 'failed: .*not found'
        { Invoke-GPODocumentationBatch -ConfigPath $config -Quiet -FailOnError } | Should -Throw '*A (notification)*'
    }

    It 'fails at the end with -FailOnError when a target failed' {
        { Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) -Quiet -FailOnError } | Should -Throw '*1 of 3 target(s)*Fabrikam (Failed)*'
        $global:BatchFake.FailDomain = $null
        { Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) -Quiet -FailOnError } | Should -Not -Throw
    }

    It 'marks a target when a failOnFinding code matched' {
        $global:BatchFake.FailDomain = $null
        $config = & $script:Config @{ defaults = @{ failOnFinding = @('CpasswordFound') } }
        $results = @(Invoke-GPODocumentationBatch -ConfigPath $config -Quiet)
        ($results | Where-Object Name -eq 'Contoso').Status | Should -Be 'FindingsExceeded'
        ($results | Where-Object Name -eq 'Contoso').Error | Should -Match 'CpasswordFound'
        { Invoke-GPODocumentationBatch -ConfigPath $config -Quiet -FailOnError } | Should -Throw '*FindingsExceeded*'
    }

    It 'selects targets by name, skips disabled targets and rejects unknown names' {
        $config = & $script:WriteConfig @{
            outputPath = $script:Out
            targets    = @(@{ name = 'A'; domain = 'a.local' }, @{ name = 'B'; domain = 'b.local'; enabled = $false })
        }
        @(Invoke-GPODocumentationBatch -ConfigPath $config -Quiet).Name | Should -Be 'A'
        @(Invoke-GPODocumentationBatch -ConfigPath $config -Quiet -Target B).Name | Should -Be 'B'
        { Invoke-GPODocumentationBatch -ConfigPath $config -Quiet -Target Z } | Should -Throw '*Unknown target(s): Z*'
    }

    It 'validates the configuration and the secrets without contacting a domain with -ValidateOnly' {
        $valid = @(Invoke-GPODocumentationBatch -ConfigPath (& $script:Config) -ValidateOnly -Quiet)
        $valid.Status | Should -Be @('Valid', 'Valid', 'Valid')
        $global:BatchFake.Calls.Count | Should -Be 0
        $global:BatchFake.Posts.Count | Should -Be 0
        $broken = & $script:WriteConfig @{ outputPath = $script:Out; targets = @(@{ name = 'A'; domain = 'a.local'; credential = @{ secret = 'Missing' } }) }
        $invalid = @(Invoke-GPODocumentationBatch -ConfigPath $broken -ValidateOnly -Quiet)
        $invalid[0].Status | Should -Be 'Invalid'
        $invalid[0].Error | Should -Match 'not found'
    }

    It 'rejects a missing config file' {
        { Invoke-GPODocumentationBatch -ConfigPath (Join-Path $TestDrive 'missing.json') } | Should -Throw '*does not exist*'
    }

    It 'overrides the output path' {
        $other = Join-Path $TestDrive 'other-out'
        $config = & $script:WriteConfig @{ outputPath = $script:Out; targets = @(@{ name = 'A'; domain = 'a.local' }) }
        $null = Invoke-GPODocumentationBatch -ConfigPath $config -Quiet -OutputPath $other
        $global:BatchFake.Calls[0].OutputPath | Should -Be $other
        Test-Path (Join-Path $other 'Batch') | Should -BeTrue
    }
}
