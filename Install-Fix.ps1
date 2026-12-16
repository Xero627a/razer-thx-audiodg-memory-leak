#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
Registers a delayed login task that restarts the Razer THX service.
.DESCRIPTION
Does not alter the service startup type, audio endpoints, drivers, or existing audio profiles.
Run from an elevated Windows PowerShell 5.1 session as the intended login user,
or pass -LoginUser explicitly if using a different administrator account.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateRange(30, 900)]
    [int]$DelaySeconds = 90,
    [ValidateNotNullOrEmpty()]
    [string]$LoginUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name,
    [switch]$Update
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$taskName = 'Razer THX Memory Leak Fix'
$taskPath = '\'
$marker = '[razer-thx-audiodg-workaround/v1]'
$description = "$marker Restarts only RzThxSrv after login to mitigate audiodg handle leakage."

$service = Get-CimInstance -ClassName Win32_Service -Filter "Name='RzThxSrv'"
if (-not $service) {
    throw 'RzThxSrv is not installed. This workaround is designed for that exact THX service.'
}
if ($service.StartMode -eq 'Disabled') {
    throw 'RzThxSrv is disabled. Enable THX using its normal setup before installing this task.'
}
if ($service.StartMode -ne 'Auto') {
    Write-Warning 'The service is not configured for automatic startup. This installer leaves its startup type unchanged.'
}
# Resolve the account and validate it before registering a privileged task.
$account = [System.Security.Principal.NTAccount]::new($LoginUser)
$sid = $account.Translate([System.Security.Principal.SecurityIdentifier])
if ($sid.Value -in @('S-1-5-18','S-1-5-19','S-1-5-20')) {
    throw 'Choose an interactive Windows login account.'
}
$resolvedUser = $sid.Translate([System.Security.Principal.NTAccount]).Value
$existing = @(Get-ScheduledTask -TaskPath $taskPath -ErrorAction Stop | Where-Object TaskName -eq $taskName)
if ($existing.Count -gt 0) {
    if (-not $existing[0].Description -or -not $existing[0].Description.StartsWith($marker)) {
        throw 'A task with this name already exists and was not created by this installer. Inspect or remove it manually before continuing.'
    }
    if (-not $Update) {
        throw 'The workaround is already installed. Use -Update to replace its settings deliberately.'
    }
}

$exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw "Windows PowerShell executable not found: $exe"
}
# Keep the action fixed and inspectable. No externally writable script is executed as SYSTEM.
$arguments = '-NoProfile -NonInteractive -WindowStyle Hidden -Command "try { Restart-Service -Name RzThxSrv -ErrorAction Stop; (Get-Service -Name RzThxSrv -ErrorAction Stop).WaitForStatus(''Running'', [TimeSpan]::FromSeconds(30)); exit 0 } catch { Write-Error $_; exit 1 }"'
$action = New-ScheduledTaskAction -Execute $exe -Argument $arguments
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $resolvedUser
$trigger.Delay = [System.Xml.XmlConvert]::ToString([TimeSpan]::FromSeconds($DelaySeconds))
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2) -MultipleInstances IgnoreNew

if ($PSCmdlet.ShouldProcess("$taskPath$taskName", "Register login task for $resolvedUser with a $DelaySeconds-second delay")) {
    $params = @{
        TaskName = $taskName
        TaskPath = $taskPath
        Action = $action
        Trigger = $trigger
        Principal = $principal
        Settings = $settings
        Description = $description
        ErrorAction = 'Stop'
    }
    if ($existing.Count -gt 0) { $params.Force = $true }
    Register-ScheduledTask @params | Out-Null
    $task = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath
    $task | Select-Object TaskName, State, Description | Format-List
    $task.Triggers | Select-Object Enabled, Delay, UserId | Format-List
    $task.Actions | Select-Object Execute, Arguments | Format-List
    $task.Principal | Select-Object UserId, RunLevel | Format-List
    Write-Host 'Installed. The task will run at the next matching login. Verify after a normal Windows restart.'
}
