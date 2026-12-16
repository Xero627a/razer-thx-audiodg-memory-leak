#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
Removes only the scheduled task created by Install-Fix.ps1.
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$taskName = 'Razer THX Memory Leak Fix'
$taskPath = '\'
$marker = '[razer-thx-audiodg-workaround/v1]'
$existing = @(Get-ScheduledTask -TaskPath $taskPath | Where-Object TaskName -eq $taskName)
if ($existing.Count -eq 0) {
    Write-Host 'Workaround task is absent. No changes made.'
    return
}
if (-not $existing[0].Description -or -not $existing[0].Description.StartsWith($marker)) {
    throw 'The task does not have the expected installer marker. Refusing to remove it automatically.'
}
if ($existing[0].State -eq 'Running') {
    throw 'The task is currently running. Wait for it to finish before uninstalling.'
}
if ($PSCmdlet.ShouldProcess("$taskPath$taskName", 'Remove THX restart task')) {
    Unregister-ScheduledTask -TaskName $taskName -TaskPath $taskPath -Confirm:$false
    Write-Host 'Removed. No service settings, audio files, or audio profiles were changed.'
}
