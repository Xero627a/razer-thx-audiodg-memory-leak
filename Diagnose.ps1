#Requires -Version 5.1
<#
.SYNOPSIS
Read-only audio process monitoring, with optional local CSV export.
.DESCRIPTION
Run elevated for better access to process timing and modules. No service is stopped or restarted.
The output omits usernames, computer names, and full module paths. Review before sharing.
#>
[CmdletBinding()]
param(
    [ValidateRange(10, 3600)]
    [int]$DurationSeconds = 240,
    [ValidateRange(1, 60)]
    [int]$IntervalSeconds = 10,
    [string]$CsvPath
)

$ErrorActionPreference = 'Stop'
if ($CsvPath -and (Test-Path -LiteralPath $CsvPath)) {
    throw 'The requested CSV already exists. Choose a new path.'
}
$boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
Write-Host "Windows boot: $boot"
$os = Get-CimInstance Win32_OperatingSystem
Write-Host "Windows version: $($os.Version) (build $($os.BuildNumber))"
$task = Get-ScheduledTaskInfo -TaskName 'Razer THX Memory Leak Fix' -TaskPath '\' -ErrorAction SilentlyContinue
if ($task) {
    $task | Select-Object LastRunTime, LastTaskResult, NumberOfMissedRuns | Format-List | Out-Host
} else {
    Write-Host 'Scheduled task information unavailable (missing task or insufficient privileges).'
}
$svc = Get-CimInstance Win32_Service -Filter "Name='RzThxSrv'"
if ($svc) {
    $svc | Select-Object Name, State, StartMode, ProcessId | Format-List | Out-Host
    if ($svc.ProcessId -gt 0) {
        Get-Process -Id $svc.ProcessId -ErrorAction SilentlyContinue |
            Select-Object ProcessName, Id, StartTime | Format-Table -AutoSize | Out-Host
    }
} else { Write-Warning 'RzThxSrv was not detected.' }

$rows = New-Object 'System.Collections.Generic.List[object]'
$clock = [System.Diagnostics.Stopwatch]::StartNew()
$offset = 0
while ($true) {
    $elapsed = [math]::Round($clock.Elapsed.TotalSeconds, 2)
    $processes = @(Get-Process -Name audiodg -ErrorAction SilentlyContinue)
    if ($processes.Count -eq 0) {
        Write-Host "$elapsed s | audiodg not running or not accessible"
        $rows.Add([pscustomobject]@{ ElapsedSeconds=$elapsed; PID=$null; Handles=$null; WorkingSetMiB=$null; PrivateMiB=$null; Status='Unavailable' })
    }
    foreach ($p in $processes) {
        try {
            $sample = [pscustomobject]@{
                ElapsedSeconds = $elapsed
                PID = $p.Id
                Handles = $p.HandleCount
                WorkingSetMiB = [math]::Round($p.WorkingSet64 / 1MB, 2)
                PrivateMiB = [math]::Round($p.PrivateMemorySize64 / 1MB, 2)
                Status = 'Sampled'
            }
            $rows.Add($sample)
            Write-Host ("{0,7:N2} s | PID {1} | Handles {2} | RAM {3:N2} MiB | Private {4:N2} MiB" -f $sample.ElapsedSeconds, $sample.PID, $sample.Handles, $sample.WorkingSetMiB, $sample.PrivateMiB)
        } catch {
            Write-Warning "Process $($p.Id) changed during sampling."
        }
    }
    if ($offset -ge $DurationSeconds) { break }
    $offset = [math]::Min($offset + $IntervalSeconds, $DurationSeconds)
    $remaining = $offset - $clock.Elapsed.TotalSeconds
    if ($remaining -gt 0) { Start-Sleep -Milliseconds ([int][math]::Ceiling($remaining * 1000)) }
}

Write-Host "`n=== Growth by process ID ==="
$rows | Where-Object Status -eq 'Sampled' | Group-Object PID | ForEach-Object {
    $first = $_.Group[0]
    $last = $_.Group[-1]
    $dt = $last.ElapsedSeconds - $first.ElapsedSeconds
    if ($dt -gt 0) {
        [pscustomobject]@{
            PID = $first.PID
            DurationSeconds = [math]::Round($dt,2)
            HandlesDelta = $last.Handles - $first.Handles
            HandlesPerSecond = [math]::Round(($last.Handles - $first.Handles) / $dt,2)
            PrivateMiBPerMinute = [math]::Round(($last.PrivateMiB - $first.PrivateMiB) * 60 / $dt,2)
        }
    }
} | Format-Table -AutoSize | Out-Host

Write-Host "`n=== Loaded non-Microsoft modules (best effort) ==="
foreach ($p in @(Get-Process -Name audiodg -ErrorAction SilentlyContinue)) {
    try {
        $modules = @(Get-Process -Id $p.Id -Module -ErrorAction Stop | Where-Object { $_.FileVersionInfo.CompanyName -notmatch 'Microsoft' })
        if ($modules.Count -eq 0) { Write-Host "PID $($p.Id): none detected" }
        $modules | Select-Object ModuleName,@{N='FileVersion';E={$_.FileVersionInfo.FileVersion}},@{N='Company';E={$_.FileVersionInfo.CompanyName}} | Format-Table -AutoSize | Out-Host
    } catch {
        Write-Warning "Module inspection unavailable for PID $($p.Id)."
    }
}
if ($CsvPath) {
    $rows | Export-Csv -LiteralPath $CsvPath -NoTypeInformation -Encoding UTF8 -NoClobber
    Write-Host "Saved samples to $CsvPath"
}
