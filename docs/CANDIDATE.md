# Studio 0.5.1 · Windows release candidate

Unsigned local Windows x64 build. [Getting started](START.md) · [Earlier backup and delivery tests](RELIABILITY.md). Not a public release.

## What happened at close

The six-second delay in 0.5 wasn't instrumented; its exact cause is unknown. The same workflow on 0.5 closed normally on three further deliveries. Rather than change the timeout, this build removes dependence on a final display frame, commits an active adjustment (including a focused number field), pauses dispatch before the confirmation dialog, and lets pending writes finish before closing either store. It waits for worker exits including launches still in progress and workers owned by the comparison view.

Two different problems showed up while testing:

- An intermediate build hung for over 20 seconds on closing with an exposure entry still focused. `ImageWorker._terminate` threw `Bad state: StreamSink is bound to a stream` during `stdin.close()`, preventing shutdown from completing. The fix terminates only the no-longer-needed worker, waits for the pending flush to settle, then closes its pipe. Publishing is drained before this step. The automated worker test covers active, starting and queued requests.
- Some slow exits were **after** catalog and worker cleanup. For example, on one intermediate preview close, workers were gone after 99 ms but process exit took 15,378 ms, including 6,389 ms in Flutter controller teardown. A migration reopen similarly took 17,448 ms end-to-end, including 9,918 ms in that destructor. The cause of this native variability isn't established. The candidate explicitly releases the catalog lock once stores and workers close, rather than waiting on process teardown. It does not force-terminate the app or put a time limit on a photographer's export.

## Package checks

`LumaForge-0.5.1-win64.zip` · 19,403,480 bytes · SHA-256 `DA27064F9086F70B296756ADFA0DB3AFC6277A3FB3914CDA4454FBF30B182078`

- 40 Flutter tests, 15 default Rust tests and two opt-in release tests (sample JPEGs and Sony sensor) passed. Static analysis, format check and Clippy with warnings denied passed.
- The extracted ZIP delivered a 6000 × 4000 JPEG with embedded Display P3 (ICC red X 0.51495), a five-star sidecar with temperature +22, and nine unchanged original hashes. The run restored into a fresh catalog, rebuilt nine previews, and opened `--recover`. The Library had zero remaining native workers after linked 100% comparison.
- The 940 × 630 desktop widget test switches views during a live slider drag and checks the persisted recipe on reopen. The missing-original panel uses a live heading, cached image, selectable path and distinct next steps for disconnected, changed and pre-fingerprint files. Muted interface text is lighter, and the queue surfaces active work and errors before completed jobs.

## Extracted archive · desktop results

All 36 packaged files matched the ZIP extraction by SHA-256. The nine-camera run exited in 409, 236 and 133 ms (import/delivery, reopen/restore, `--recover`). Independent SQLite checks on the original and recovered homes found nine photos, three rated, five history snapshots and a finished delivery in each. Both database pairs passed integrity checks; all nine thumbnail paths existed and source fingerprints matched the fixture copies.

**Open limit:** all 30 stress cases exited normally with zero workers left and intact SQLite stores, but two exceeded the six-second process-exit criterion. Across the 12 post-delivery cases, median process exit was 212.5 ms and the catalog was released within 164 ms. This does not establish a guaranteed exit bound. Do not treat this as a public release sign-off.

The [first 15-close series](qa/051-close.csv) **failed its strict six-second process-exit check once**. Five post-delivery closes took 209–264 ms. One minimized post-delivery close took 7,156 ms. Its [trace](qa/051-slow-close.csv) records workers stopped and the catalog released by 164 ms, with zero workers at the six-second warning. The controller destructor took 1,969 ms; roughly 4.9 seconds elapsed after that. No force quit, stderr, database error, unexpected job or lost edit occurred.

The [repeat series](qa/051-repeat.csv) included a separate PowerShell process probing the one-byte lock. It found the lock held before close and [acquired it before process exit in all 15 cases](qa/051-lock.csv), in 60–136 ms after completed deliveries. One visible post-delivery close took 8,401 ms; the independent probe acquired the lock at 136 ms. Its [trace](qa/051-slow-repeat.csv) shows the Flutter controller was already gone about 1.27 seconds after the request. The remaining native delay cannot be attributed to unfinished photo processing. Both timing failures remain visible; the test does not waive them.

- Closing during a live export completed exactly one more JPEG, left five jobs paused through restart, and produced no duplicates. Closing during import retained the completed portion of the batch (18 and 24 of 80 inputs respectively), verified after reopening. Three consecutive closes with unsubmitted exposure entries preserved +1, +3 and +2 respectively. Both comparison workers were gone after close.
- With the RAW disconnected, Develop retained a cached image and rating. A JPEG placed at the same path triggered a different warning without changing the stored identity. Restoring the original bytes and choosing **Try again** returned to the edited RAW.
- Migration used the actual 0.4 Windows app to create a rated, edited catalog. The extracted candidate required confirmation, reopened Develop immediately after review and retained the exact SHA-256, five-star rating, +22 temperature and history on restart. A separate automated test checked that unverified legacy jobs can't silently export from a replacement file.

Dialog screenshots are omitted because they can display local file paths.

## Reproduce locally

From PowerShell in this checkout, with local Sony ARW and other camera fixtures, SQLite CLI, the previous 0.4 build and the Flutter/Rust toolchains:

```powershell
$env:RAYON_NUM_THREADS=3; $env:CARGO_BUILD_JOBS=3
./tool/package.ps1
./tool/verify.ps1 -Deliver
$exe = Read-Host 'Full extracted EXE path printed by verify'
./tool/capture.ps1 -Bin $exe -Source local/cameras -CloseChecks 6 -Out local/close-check
./tool/capture.ps1 -Bin $exe -Source local/cameras -CloseChecks 1 -LegacyBin dist/LumaForge-0.4.0-win64/lumaforge.exe -Out local/upgrade-check
```

The harness messages only the window it launches, makes a unique `LUMAFORGE_HOME` and copies the RAW. `close.csv` measures elapsed wait; `timing.csv` uses Windows process exit time and the opt-in lock-release trace. Timings for import/export include the automated confirmation. The 0.5.1 harness warned at six seconds and terminated only its disposable instance at twenty. The [0.5.2 observer](NATIVE-CLOSE.md) keeps the six-second test but never terminates the app. It checks SQLite integrity on both stores, export counts, history, rating, source hash and surviving children. No user catalog is needed.
