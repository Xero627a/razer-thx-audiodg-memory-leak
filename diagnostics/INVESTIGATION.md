# Investigation and evidence

## Scope

The December 2026 troubleshooting session provided the original PowerShell process readings. This folder contains a transcription of recorded endpoint measurements, not newly collected test data. Process IDs are included to establish continuity across interventions. All host/user identities, full registry paths containing security identifiers, and unrelated startup listings are omitted. The historical October reading of approximately 14,367.6 MiB was recovered from a prior conversation; its raw log is unavailable and it is excluded from rate calculations.

## Experiment sequence

1. Original process PID 5536 had 9,394,357 open handles, 3,100.44 MiB working set and 7,066.26 MiB private memory. A two-minute test validated sustained growth (82,363 added handles and 62.94 MiB private memory).
2. Disabling the THX endpoint and restarting Windows Audio recreated audiodg (PID 31124) at a low count. Because two changes occurred together, the result did not isolate THX. Re-enabling THX in PID 31124 did not restart the leak during observation.
3. A normal reboot recreated the fault in PID 5572 with the THX APO loaded. Selecting Barracuda directly and disabling THX's endpoint each failed to stop it. The PID and loaded THX DLL stayed the same.
4. Stopping RzThxSrv arrested growth almost immediately while PID 5572 and the THX module remained. Restarting that service alone did not restore the leak with the endpoint disabled. Re-enabling THX and playing audio remained stable.
5. Delayed startup was tested and failed. The configuration remained in place (Start=2, DelayedAutoStart=1), but the THX process started approximately 17.5 seconds after boot, near audiodg's startup. Its only reported dependency was RPCSS; no registered triggers or dependent services were reported. The early-start cause was not determined.
6. Restarting the THX service while THX remained enabled/default changed its PID from 5784 to 30672; audiodg PID 5544 remained. In the immediate before snapshot audiodg had 413,080 handles and 339.52 MiB RAM. Growth halted, and the user reported no audible interruption.
7. The service was restored to ordinary Automatic. A scheduled task with a 90-second login delay was registered using the SYSTEM account. It restarted the THX service and checked that it was running. Following reboot, the task returned 0 with no missed runs. The THX service was running, and the audio process had started at boot and remained the same through the task and validation.

## Automated validation timeline

Time is represented relative to boot or monitoring start, rather than using actual local wall-clock times.

| Event | Observation |
|---|---|
| Boot | t=0 |
| audiodg started | t≈17.4 s |
| Scheduled task ran | t≈109 s |
| THX service process restarted | t≈109.9 s |
| First monitor started | t≈306 s |
| First monitor ended | t≈546 s |
| Second monitor started | t≈550 s |
| Second monitor ended | t≈790 s |

The two four-minute runs were in the same boot session (audio PID 5624). Working set changed from 56.67–56.46 MiB in run 1 and 62.70–62.64 MiB in run 2. Handles remained around 40,400–40,500, far above the post-audio-restart baseline but stable. A small increase between monitoring runs is consistent with workload changes, and does not establish a new leak.

The original second run's final private-memory value was cut off in the pasted log. The penultimate value was 52.98 MiB. It is not substituted for the missing final reading in the measurements CSV.

## Interpretation

The strongest evidence is the same-process stop/start of RzThxSrv and the service-only restart with normal THX audio active. During the original leak, private memory rose in proportion to the handle count; before the first manual restart the two-minute slope was about 801 bytes of private memory per additional handle. A related community report for a different Razer APO reported a similar magnitude of growth and eventual loss of audio. This motivates further investigation by the vendor but cannot establish identical bugs or a guaranteed Windows handle exhaustion threshold.

There is credible evidence that the service participates in a startup-specific failure state. There is no allocation stack trace, vendor confirmation, controlled test of other startup applications, or broader hardware sample. Further tests should involve multiple boots, audio playback and switching, sleep/wake, and service/module version comparisons. The final workaround added one scheduled task and left drivers and audio endpoints unchanged.

## Reproducing the recorded measures

Use the CSV and calculate rates per row using the formulas:

- Handles/sec = (end_handles - start_handles) / elapsed_seconds
- Private MiB/min = (end_private_mib - start_private_mib) × 60 / elapsed_seconds

Use the exact timestamp span, including one-second clock drift in some readings; empty cells represent missing data. Two monitoring windows separated by a short gap can be summarized as a single aggregate interval only when the PID and intervention did not change. The README uses extra precision for small rates.

## Second boot and packaged script checks

During the December 15 follow-up, the original login task returned 0 with no missed runs. The THX process and task both recorded a start approximately 117 seconds after Windows boot. The configured 90-second delay is relative to login. The audio PID stayed the same across all three tests below. Gaps between tests are excluded.

| Test | Seconds | Handles | Working set (MiB) | Private (MiB) |
|---|---:|---:|---:|---:|
| Standard console | 120.01 | 46,516 to 46,512 | 28.88 to 28.66 | 52.38 to 52.14 |
| Elevated console | 30.01 | 46,540 to 46,540 | 28.99 to 28.97 | 52.45 to 52.42 |
| CSV export | 30.00 | 46,552 to 46,552 | 28.94 to 28.88 | 52.39 to 52.33 |

The original 13-row CSV covers the first investigation. These follow-up measurements are recorded separately here. A standard console could sample memory and handles but could not retrieve the task details, service start time or module list. The elevated diagnostic returned all three, including RZTHXHPAPO.dll. All seven exported samples matched the console when read back.

Windows PowerShell 5.1 parsed all four scripts and the embedded task action. The evidence checks passed. Both installer and uninstaller refused the existing manually created task during dry runs because its description lacked their marker.

A separate local test harness used in-memory copies of the reviewed scripts. It substituted a unique task name, a limited interactive principal and an action that immediately exits successfully. Registration with the default 90-second delay, duplicate rejection, explicit update to 120 seconds, removal and repeated removal all passed. The original task definition and THX service process ID remained unchanged. The harness is excluded from this distribution. This test did not run the packaged SYSTEM action at login. No GitHub Actions result was available during this review.
