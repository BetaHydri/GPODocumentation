# Helper for the Pester files: imports the module and makes its internal (not exported) functions callable from the
# tests. The functions run inside the module scope, so mocks of the module (Mock -ModuleName GPODocumentation) still apply.

function Import-GPODocumentationForTest {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)

    $module = Import-Module -Name (Join-Path $Root 'GPODocumentation.psd1') -Force -PassThru
    $names = @(& $module { Get-ChildItem -Path Function:\ | Where-Object { $_.ModuleName -eq 'GPODocumentation' } | ForEach-Object { $_.Name } })
    $internal = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $names) {
        if ($module.ExportedFunctions.ContainsKey($name)) { continue }
        $definition = & $module { param($functionName) (Get-Item -Path "Function:\$functionName").ScriptBlock } $name
        Set-Item -Path "Function:\global:$name" -Value $module.NewBoundScriptBlock($definition)
        $internal.Add($name)
    }
    $global:GpoDocInternalFunction = $internal.ToArray()
    $module
}

function Remove-GPODocumentationTestFunction {
    [CmdletBinding()]
    param()

    foreach ($name in @($global:GpoDocInternalFunction)) { Remove-Item -Path "Function:\$name" -ErrorAction SilentlyContinue }
    Remove-Variable -Name GpoDocInternalFunction -Scope Global -ErrorAction SilentlyContinue
}
