# Studio 0.5.2 · Windows process-exit diagnostics

This is an unsigned **diagnostic** package, not a new editing engine. It keeps the [0.5.1 write-drain, catalog lock and worker cleanup](CANDIDATE.md) and adds opt-in native timestamps without skipping shutdown steps. The 0.5.1 package is unchanged.

## Extracted build

`LumaForge-0.5.2-win64.zip` · 19,403,582 bytes · SHA-256 `E44E0F483962FBA8E5FDA41C78C6480C44E0315FC766DD8A68329B84EF0AD159`. All 36 files matched the staged package by SHA-256. The native photo worker matches 0.5.1 byte for byte. Static analysis passed, as did 40 Flutter tests and 17 Rust tests including the two opt-in release fixture tests.

**Result: the six-second process-exit check still fails.** Of 30 closes, 28 met the limit. Across 12 completed deliveries, median Windows exit was 223.5 ms. All six minimized cases took 197–1,109 ms. Four visible cases met the limit; two exceeded it. After completed delivery, catalog release took at most 126 ms and Windows reported the window hidden by 207 ms. These are observed maxima, not promises.

The two failures reached the same visible test case but stalled at different stages. Across all 30 launches the interval from controller destruction **ending** to the `atexit` marker was at most 5 ms, including at most 1 ms for COM. Neither extending the timeout nor bypassing controller or runtime cleanup would fix the underlying wait. The measurements do not identify a particular plug-in, DLL, driver or competing workload. The [earlier 0.5.1 delay](qa/051-slow-repeat.csv) had no post-controller markers and cannot be assigned retroactively. No teardown order or renderer setting was changed.

### Run A

- [Visible delivery 5](qa/052a-delivery-5.csv) **failed** the six-second check. The catalog was released at 126 ms and independently available at 132 ms. The window lost its visible style by 207 ms, but its handle persisted until the 6,699 ms sample. Flutter controller destruction took 6,489 ms (205–6,694 ms). The message loop ended at 6,696 ms, COM took 1 ms and the exit callback ran at 6,698 ms. Windows recorded exit at 6,787 ms and the observer saw the process signal at 6,802 ms. This was not a script delay.
- Minimized delivery 4 shows a different interval. The exit callback ran at 245 ms, but process exit was at 1,109 ms (864 ms later). The gap after an `atexit` callback is outside the runner's message loop and COM cleanup. It does not identify an individual module.
- [Lifecycle timings](qa/052a-native.csv) · [Windows timestamps](qa/052a-events.csv) · [Lock probe](qa/052a-lock.csv) · [Queue and workers](qa/052a-close.csv)

### Run B

- [Visible delivery 5](qa/052b-delivery-5.csv) also **failed**. The catalog was released at 93 ms and independently available at 121 ms. The window was hidden by 168 ms. Controller destruction took 484 ms (157–641 ms), the loop ended at 643 ms, COM took 1 ms, and the runner returned at 645 ms. The callback ran at 646 ms and the HWND was gone by the 657 ms sample. Windows recorded exit at 6,384 ms, **5,738 ms after the callback**. The process signaled at 6,402 ms; the script recorded 6,405 ms.
- [Lifecycle timings](qa/052b-native.csv) · [Windows timestamps](qa/052b-events.csv) · [Lock probe](qa/052b-lock.csv) · [Queue and workers](qa/052b-close.csv)

### Data safety

All 30 instances exited normally without stderr, surviving workers, damaged stores or changed RAW bytes. The independent lock probe succeeded before exit in every case. No photo workers were left at the six-second warnings in [A](qa/052a-workers.csv) or [B](qa/052b-workers.csv). Closing during export finished one more image in each run and kept five jobs paused over restart. Focused exposure values +1, +3 and +2 persisted, and reopening retained the completed imports (10 and 27 of 80). The observer reports waits; it does not terminate the app.

### Separate nine-camera workflow (tracing off)

A fresh extraction delivered a 6,000 × 4,000 Display P3 JPEG (ICC red X 0.51495), wrote a five-star +22 temperature sidecar, restored the backup and opened `--recover`. All nine source hashes were unchanged. Both database pairs passed SQLite integrity checks. Each catalog had nine photos, nine valid thumbnail paths, three rated photos, five snapshots and one finished delivery. The original cache contained 13 JPEGs including four not referenced by current rows; the recovered cache contained nine.

The [three ordinary harness waits](qa/052-workflow.txt) were 198, **6,169** and 142 ms. The second (after restore) exceeded the same six-second limit. It is an additional warning outside the 30 instrumented cases, not a passing timing test or a trace of the responsible stage.

## What each clock measures

- **Time zero** is posting `WM_CLOSE` to the launched window. A dedicated observer thread samples that HWND independently of the automation clicks, lock probe, worker census and log reading. `Mode` describes the window when close was requested. The active-delivery prompt restores a minimized window for confirmation.
- **HiddenMs / GoneMs** are the first observation that Windows no longer reports the window visible / no longer reports that HWND owned by the launched PID. A minimized window still has the visible style. These are upper bounds from sampling (4 ms requested wait, subject to scheduling), not measurements of the last composited pixel. If exit beats the next sample, the process signal is the upper bound.
- **LeaseMs** follows the last durable write, store closure and worker shutdown. A separate process also attempts the same one-byte exclusive file lock, before and during shutdown. Neither lock release nor window disappearance counts as a process exit.
- **DestroyMs / EngineStartMs / EngineEndMs / NcDestroyMs** mark `WM_DESTROY`, Flutter controller destruction and `WM_NCDESTROY`; **QuitMs** marks leaving the message loop. **ComStartMs / ComEndMs** surround `CoUninitialize`. **ReturnMs** is the last local destructor in `wWinMain`, after the window and project. **CrtMs** is an `atexit` callback after return, *not* proof that all module cleanup has finished.
- **ExitMs** uses `GetProcessTimes` on the exact child handle, cross-checked against .NET `ExitTime`. **SignalMs** uses `WaitForSingleObject` on that handle and a monotonic stopwatch. The latter includes observer scheduling delay. The older `close.csv` queue summary labels this observed signal time `ExitMs`; use `native.csv` to distinguish the two. `events.csv` also records script elapsed time, which can include diagnostics and is not used as the exit timestamp. Windows wall-clock markers are rounded down to milliseconds; tiny cross-clock discrepancies are expected.
- The strict check fails when either native exit or observed signal takes **over 6,000 ms**, even if the lock and window are gone. Import and export include automated confirmation and the remaining write. At 20 seconds the harness reports failure without terminating the app. It does not change driver settings, force unloads or substitute an early return for teardown.

## Reproduce

On a configured Windows checkout with dependencies already present, the SQLite CLI and a disposable Sony ARW in `local/cameras`:

```powershell
$env:RAYON_NUM_THREADS=2; $env:CARGO_BUILD_JOBS=2; $env:CARGO_NET_OFFLINE='true'
./tool/package.ps1 -NoPub
./tool/verify.ps1 -Deliver
$exe = Read-Host 'Full extracted EXE path printed by verify'
./tool/capture.ps1 -Bin $exe -Source local/cameras -CloseChecks 6 -Out local/native-run
```

`-CloseChecks` enables `LUMAFORGE_CLOSE_TRACE` only for the isolated test launches. It creates a new catalog, copies the fixture, alternates ordinary and minimized post-delivery closes, and includes the queue-and-wait path every third pass. It also covers a pending export, missing and substituted files, preview loading, three focused numeric edits, an active import, and comparison. The six-second result is evaluated after the integrity checks so an outlier doesn't discard the remaining cases.
