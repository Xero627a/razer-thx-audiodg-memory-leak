#Requires -Version 5.1
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$paths = @('Install-Fix.ps1','Uninstall-Fix.ps1','Diagnose.ps1','tests/Test-Repository.ps1')
foreach ($name in $paths) {
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root $name), [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) { throw "Parse error in ${name}: $($errors | Out-String)" }
    if ($name -eq 'Install-Fix.ps1') {
        $assignment = $ast.Find({param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '$arguments'}, $true)
        if (-not $assignment) { throw 'Scheduled action arguments not found.' }
        # A literal assignment need not be represented as a pipeline.
        $strings = @($assignment.Right.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
        }, $true))
        if ($strings.Count -ne 1) { throw 'Expected a single literal action argument string.' }
        $literal = $strings[0].Value
        if ($literal -notmatch ' -Command ".+"$') { throw 'Missing scheduled PowerShell command.' }
        $command = $literal -replace '^.*-Command "', '' -replace '"$', ''
        $actionTokens = $null
        $actionErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref]$actionTokens, [ref]$actionErrors)
        if ($actionErrors.Count -gt 0) { throw "Scheduled action parse errors: $($actionErrors | Out-String)" }
        if ($command -notmatch 'Restart-Service -Name RzThxSrv' -or $command -match 'Audiosrv|AudioEndpointBuilder') { throw 'Unexpected scheduled action.' }
    }
    Write-Host "Syntax passed: $name"
}
$data = @(Import-Csv (Join-Path $root 'diagnostics/measurements.csv'))
if ($data.Count -ne 13) { throw 'Unexpected number of evidence rows.' }
$first = $data[0]
if (([int]$first.end_handles - [int]$first.start_handles) -ne 82363) { throw 'Evidence changed.' }
$final = $data[-1]
if ($final.end_private_mib -ne '') { throw 'Truncated measurement must remain blank.' }
Write-Host 'Evidence checks passed. No task or service was changed.'
