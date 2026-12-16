# Razer THX Spatial Audio — audiodg.exe Memory and Handle Leak Workaround

[![Windows PowerShell checks](https://github.com/Xero627a/razer-thx-audiodg-memory-leak/actions/workflows/validate.yml/badge.svg)](https://github.com/Xero627a/razer-thx-audiodg-memory-leak/actions/workflows/validate.yml)
![Windows 11](https://img.shields.io/badge/Windows-11-0078D4)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1-5391FE)
[![License MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)
![Status](https://img.shields.io/badge/Status-Experimental-orange)

An open-source PowerShell toolkit for diagnosing and mitigating excessive RAM consumption and handle leakage in Windows Audio Device Graph Isolation (`audiodg.exe`) associated with Razer THX Spatial Audio (`RzThxSrv`).

The project includes diagnostic tools, an automated and reversible workaround, documented experimental results, and installation safeguards designed to preserve THX Spatial Audio functionality.

During controlled testing, the affected system accumulated approximately **600–700 handles per second**, with private memory growth equivalent to **1.84 GiB per hour** at the highest measured rate. Restarting the THX service after login stopped sustained resource growth during validation across two separate Windows boots.

> [!IMPORTANT]
> **Experimental workaround — December 2026**
>
> Validated on one Windows 11 system. The underlying software defect remains unconfirmed. Automated syntax checks and isolated installation lifecycle tests have passed. Full end-to-end validation of the packaged privileged task remains pending.

## Symptoms

- Windows Audio Device Graph Isolation (`audiodg.exe`) accumulates hundreds of handles per second and consumes increasing memory.
- Audio devices may still appear connected when audio output stops.
- Restarting Windows Audio historically restored sound.
- A normal Windows restart reproduced the leak on the test PC.
- Restarting **only** `RzThxSrv` arrested the growth without an observed audio interruption during the manual test.

The Windows audio engine hosts audio processing objects (APOs). In the leaking process, the only detected non-Microsoft module was `RZTHXHPAPO.dll`. A service-only stop and restart halted growth in the same audio process while that DLL remained loaded. THX subsequently operated with stable resource use. This implicates the service's interaction with the audio engine during startup, but does not identify the faulty allocation or prove that the service or DLL alone is defective.

## Experimental results

The original machine used a Razer Barracuda X Chroma and the standalone THX Spatial playback endpoint. Its `RZTHXHPAPO.dll` version was `10.0.10011.16384` (file timestamp April 26, 2020) and `RZTHXService.exe` version was `1.0.0.1` (same file date). The test PC ran Windows 11. The follow-up test reported Windows build 26300 and Windows PowerShell 5.1. Other audio software was installed and may be relevant.

| Test | Handle growth / sec | Private memory growth / min | Observation |
|---|---:|---:|---|
| Initial active fault | 686.36 | 31.47 MiB | Continuous growth |
| Normal reboot | 624.48 | 28.63 MiB | Reproduced |
| Barracuda selected directly | 557.64 | 24.68 MiB | Continued |
| THX endpoint disabled | 553.71 | 24.87 MiB | Continued |
| THX service stopped | 0.03 | -0.37 MiB | Same audio PID; DLL still loaded |
| THX service restarted, endpoint disabled | -0.07 | -0.10 MiB | Stable |
| THX restored | -0.05 | -0.10 MiB | Stable |
| Delayed service startup | 647.43 | 30.28 MiB | Failed; service still started early |
| THX service-only restart, normal output | -0.08 | -0.17 MiB | Stable; no audible interruption reported |
| Scheduled restart, validation run 1 | 0.004 | -0.003 MiB | Stable |
| Scheduled restart, validation run 2 | -0.05 | Incomplete final sample | Stable handle count |

Rates use differences between the recorded endpoints and elapsed time. PowerShell used its binary MB constant (1,048,576 bytes), so the values are labeled MiB here. Rates can vary with workload. See [investigation](diagnostics/INVESTIGATION.md) and [anonymized measurements](diagnostics/measurements.csv).

## How the workaround operates

The service keeps its existing startup configuration. Windows Task Scheduler runs a fixed Windows PowerShell command as LocalSystem, by default 90 seconds after the selected user logs in. That command restarts only `RzThxSrv` and checks that it reaches Running. It does not restart Windows Audio, install a driver, download executable code, change audio endpoints or alter THX profiles.

The task may allow a short period of leakage at boot. The restart prevents subsequent accumulation in the observed case, but existing leaked handles and private memory may remain until `audiodg.exe` exits. The task runs on each matching login, including a later sign-out/sign-in. There is no resident polling script.

## Windows validation record

On the second boot, the original manually registered task returned 0 with no missed runs. The THX service started at the recorded task time. The diagnostic recorded zero handle growth over 30 seconds with THX loaded. See the [follow-up test record](diagnostics/INVESTIGATION.md#second-boot-and-packaged-script-checks).

## Check the package before installation

Run this from the extracted project folder in Windows PowerShell 5.1. No administrator rights are needed for this check. It parses the scripts and scheduled command and checks the evidence file. It does not run the installer or restart THX.

```powershell
.\tests\Test-Repository.ps1
```

If the test fails, keep your existing configuration and investigate the error before installing. Passing this check does not establish that installation or removal works on Windows.

### If PowerShell blocks the test

Open Windows PowerShell in the extracted project folder. Check the current directory with `Get-Location` and confirm `Test-Path .\tests\Test-Repository.ps1` returns True. A missing file is a path problem. Check `Get-ExecutionPolicy -List` for policy restrictions. On a personal PC with no managed policy, after inspecting the files and deciding to trust them, the following commands limit RemoteSigned to the current PowerShell session and unblock the test file.

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
Unblock-File -LiteralPath .\tests\Test-Repository.ps1
.\tests\Test-Repository.ps1
```

Closing this session ends the temporary policy change. Unblocking the specified file persists. Respect managed policies. Run only the commands, excluding prompts or previous output.

## Requirements

- Windows 11 with Windows PowerShell 5.1 and Task Scheduler.
- The exact service name `RzThxSrv`; other Synapse/THX configurations are outside the verified scope.
- An administrator account to register or remove a privileged task.
- THX configured normally, with sound working after a manual service restart.

Do not use the workaround solely because audiodg appears in Task Manager. Confirm sustained abnormal growth first. Pause important calls, recordings or other sound-sensitive work during tests; restarting the THX service could interrupt audio on different installations.

## Quick start

Download the repository and inspect the scripts before running them. Extract to a regular local folder that you control. Open **Windows PowerShell as administrator**, navigate to that folder, and run:

```powershell
.\Diagnose.ps1 -DurationSeconds 120
```

Keep THX selected as the normal default endpoint. If the handle count and private memory steadily rise, try the following **manual mitigation** in the elevated console:

```powershell
Restart-Service -Name RzThxSrv -ErrorAction Stop
```

Repeat the diagnostic while playing audio. Confirm the same audio process is stable and that THX features still work. A successful restart on its own does not prove the leak has stopped.

### Install

```powershell
.\Install-Fix.ps1 -WhatIf
.\Install-Fix.ps1
```

The default delay is 90 seconds. The script targets the Windows account running the elevated shell. If you elevated using a different administrator account, specify the actual interactive login account explicitly.

```powershell
.\Install-Fix.ps1 -LoginUser 'COMPUTER\YourUser' -DelaySeconds 120
```

The installer checks for the THX service, validates the login account, refuses unrelated tasks with the same name, and supports an explicit `-Update` when replacing its own task. It leaves service startup settings unchanged. A non-automatic service produces a warning; the tested setup used ordinary Automatic.

If PowerShell blocks a downloaded script, inspect it first. If you trust these files, unblock only the specific reviewed scripts using `Unblock-File -LiteralPath .\Install-Fix.ps1` (and likewise for the other scripts if needed). Respect organizational execution policies; do not weaken system-wide policy.

**Existing manual task:** The task installed during the original investigation has the same name but no ownership marker. The installer intentionally refuses to overwrite it. If it is already working, leave it installed. To migrate, first inspect the task's action, trigger, and principal with `Get-ScheduledTask -TaskName 'Razer THX Memory Leak Fix' | Format-List *`. Remove that manually created task only if you confirm it is yours and want the packaged version. Then run the installer.

## Validate after installation

1. Save work and restart Windows normally. Leave THX selected as default.
2. Log in with the configured account; wait at least three minutes for the 90-second delay and completion. For a custom delay, wait longer.
3. Run:

   ```powershell
   Get-ScheduledTaskInfo -TaskName 'Razer THX Memory Leak Fix'
   Get-Service -Name RzThxSrv
   .\Diagnose.ps1 -DurationSeconds 240 -CsvPath .\after-reboot.csv
   ```

4. Leave the PC idle for the first two minutes and play audio through THX for the last two. The task's `LastRunTime` should be after the current boot/login, with `LastTaskResult` equal to 0. Confirm that THX audio works and that the same audiodg PID remains stable. A zero task result by itself is insufficient.
5. Repeat across several ordinary restarts, then during normal daily use. The observed startup accumulation was about 40,000 handles and 56–63 MiB working set after the scheduled task ran. These are measurements from one PC, not universal thresholds. Watch for sustained growth rather than an exact count.
6. If the leak continues, confirm the task ran for the correct user, the service is running, and the THX process start time corresponds to task execution. Try the manual restart once and compare results. If that fails, uninstall and seek vendor support.

Change the delay, if necessary, using `.\Install-Fix.ps1 -DelaySeconds 120 -Update`. This repeats the original controlled experiment with a different timing; success is not guaranteed.

## Uninstall

```powershell
.\Uninstall-Fix.ps1 -WhatIf
.\Uninstall-Fix.ps1
```

This removes the task only. It refuses to remove an unrelated same-name task and will not remove its task while it is running. No audio or registry configuration needs restoration because the installer does not modify the service startup settings. Uninstalling does not release previously accumulated memory or repair the underlying fault.

## Files

- `Install-Fix.ps1` — administrator-only installer.
- `Uninstall-Fix.ps1` — reversible removal.
- `Diagnose.ps1` — read-only sampling, per-PID growth summaries, best-effort module inspection, optional CSV export.
- `diagnostics/INVESTIGATION.md` — experiment sequence, limitations and technical findings.
- `diagnostics/measurements.csv` — actual anonymized start/end measurements.
- `tests/Test-Repository.ps1` — Windows PowerShell syntax checks, task-action parsing and evidence checks without registering a service or task.
- `.github/workflows/validate.yml` — Windows CI for those non-invasive checks.

## Limitations and support

- One affected PC, two separate boots with the original scheduled workaround, and short observation windows. Long-term reliability remains unverified.
- Startup timing interaction is a working hypothesis. The service and audio engine originally started about 18 seconds after boot. Delayed automatic startup remained set but did not actually delay the service in the experiment. The caller requesting early startup remains unknown.
- Plugin/module enumeration only shows what the process exposed to the diagnostic. It cannot prove which instructions leaked handles.
- This does not remove accumulated handles. A scheduled restart at every login may briefly affect THX, and a leak could recur after another event. There is no automatic ongoing recovery.
- Related but distinct THX setups may use other services or DLLs. The workaround targets only the explicitly named service. If task details, service start time or module inspection are unavailable in a standard console, retry the diagnostic in an elevated console before concluding that a component is missing.
- Other audio components and Windows startup conditions may contribute. Personal AI, Docker, WSL and virtualization were left unchanged in the fix.
- The original task and the packaged task have different error handling. The isolated test substituted an interactive limited account and an inert action. Test the unmodified installer, login action and removal on a separate compatible Windows setup before declaring a stable release.

For bug reports, include Windows build, THX software/service/module versions, audio endpoint and headset model, before/after handle and memory samples, timing, and whether the automated task actually ran. The scheduled trigger contains your Windows login account. Redact it before sharing screenshots. Remove account names, hostnames, serial numbers, user paths, security identifiers and unrelated software details.

## References

- [Microsoft: Windows audio architecture](https://learn.microsoft.com/en-us/windows-hardware/drivers/audio/windows-audio-architecture)
- [Microsoft: Investigating user-mode memory leaks with Performance Monitor](https://learn.microsoft.com/en-us/windows-hardware/drivers/debugger/using-performance-monitor-to-find-a-user-mode-memory-leak)
- [Microsoft: Delayed automatic service startup](https://learn.microsoft.com/en-us/windows/win32/api/winsvc/ns-winsvc-service_delayed_auto_start_info)
- [Microsoft: Task Scheduler logon delay](https://learn.microsoft.com/en-us/windows/win32/taskschd/logontrigger-delay)
- [Microsoft: Register-ScheduledTask](https://learn.microsoft.com/en-us/powershell/module/scheduledtasks/register-scheduledtask)
- [Razer Insider community report: similar 7.1 Surround handle leak](https://insider.razer.com/razer-synapse-4-55/bug-7-1-surround-rzsurroundapo-dll-leaks-handles-in-audiodg-exe-until-windows-limit-audio-dies-after-10h-92071). This report identifies a different DLL (`RZSurroundApo.dll`) with the same file version, so it is corroborating context rather than proof of a shared defect.

## License

MIT. This independent project is unaffiliated with Razer, THX or Microsoft. Their software and trademarks remain the property of their respective owners. No proprietary binaries are distributed.
