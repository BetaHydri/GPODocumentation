BeforeAll {
    . (Join-Path $PSScriptRoot 'GPODocumentation.TestHelper.ps1')
    $null = Import-GPODocumentationForTest -Root (Split-Path -Path $PSScriptRoot -Parent)

    # Names of the parameters that belong to a set; a parameter without a set belongs to every set.
    $script:InSet = {
        param($command, $set)
        $parameterSet = (Get-Command $command).ParameterSets | Where-Object Name -eq $set
        @($parameterSet.Parameters | Where-Object { $_.Name -notin [System.Management.Automation.PSCmdlet]::CommonParameters -and $_.Name -notin [System.Management.Automation.PSCmdlet]::OptionalCommonParameters } | ForEach-Object Name)
    }
}

AfterAll { Remove-GPODocumentationTestFunction }

Describe 'Parameter sets and prompts' {
    # A mandatory parameter in a set makes PowerShell prompt when only that set is left, which hangs unattended runs.
    It 'does not let New-GPODocumentation prompt: the forest and benchmark options are optional switches checked at run time' {
        $command = Get-Command New-GPODocumentation
        @($command.ParameterSets.Name) | Should -Be @('__AllParameterSets')
        @($command.Parameters.Values | Where-Object { $_.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] -and $_.Mandatory } }) | Should -BeNullOrEmpty
    }

    It 'keeps the two sets of Compare-GPODocumentation' {
        @((Get-Command Compare-GPODocumentation).ParameterSets.Name | Sort-Object) | Should -Be @('Latest', 'Runs')
    }
}

Describe 'Parameter sets of Invoke-GPOSecurityBenchmark' {
    It 'has the sets Live (default) and Run' {
        $command = Get-Command Invoke-GPOSecurityBenchmark
        @($command.ParameterSets.Name | Sort-Object) | Should -Be @('Live', 'Run')
        ($command.ParameterSets | Where-Object IsDefault).Name | Should -Be 'Live'
    }

    It 'allows the live parameters only without -RunPath and -RunPath only for an offline run' {
        $run = & $script:InSet 'Invoke-GPOSecurityBenchmark' 'Run'
        $live = & $script:InSet 'Invoke-GPOSecurityBenchmark' 'Live'
        foreach ($name in 'Computer', 'Domain', 'Server', 'Credential', 'EvaluateWmiFilter', 'ReadSystemState') {
            $run | Should -Not -Contain $name
            $live | Should -Contain $name
        }
        $run | Should -Contain 'RunPath'
        $live | Should -Not -Contain 'RunPath'
        foreach ($name in 'TargetOu', 'Recurse', 'Role', 'Profile', 'BaselinePath', 'BaselineName', 'CatalogPath', 'DeviationFile', 'OutputPath', 'CustomerName', 'Quiet', 'Language') {
            $run | Should -Contain $name
            $live | Should -Contain $name
        }
    }

    It 'makes -RunPath mandatory in its own set only' {
        $runParameter = ((Get-Command Invoke-GPOSecurityBenchmark).ParameterSets | Where-Object Name -eq 'Run').Parameters | Where-Object Name -eq 'RunPath'
        $runParameter.IsMandatory | Should -BeTrue
        { Invoke-GPOSecurityBenchmark -RunPath $TestDrive -Domain f.local -Quiet } | Should -Throw -Because 'the sets cannot be mixed (the message is localized)'
    }
}
