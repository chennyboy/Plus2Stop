# Studio 0.5 · Windows reliability checks

Local preview only. Windows x64, Flutter desktop and an isolated native worker. No public release. [Operating notes](START.md) cover the backup layout, rollback, source checks and color profiles.

## Extracted Windows build

`LumaForge-0.5.0-win64.zip` · 19,394,698 bytes · SHA-256 `50267B5FC7A73A1BA9445146742632D97A8F5B8187FEAE175B7073AF66B8DA88`

`./tool/verify.ps1 -Deliver` checked the archive digest, extracted it to a fresh directory and drove only that copy, using a new catalog and disposable copies of nine RAW files. The first two complete runs each used three launches (import, reopen, `--recover`), which exited cleanly with empty stderr. The script checked the five-star sidecar and temperature (+22), the exported 6000 × 4000 Sony JPEG and its embedded ICC red primary (X = 0.51495). All nine source hashes were unchanged. The worker count fell from two after delivery to one in Develop and zero on return to Library. A repeat run caught comparison screenshots with both images still loading. The capture script now waits for image content on both sides before zooming and checks for regenerated thumbnails after the catalog switch.

One additional attempt timed out waiting six seconds for the first window to close after successful export. The harness terminated only its disposable instance. Both databases passed read-only SQLite integrity checks afterward, the export was marked finished and all nine original hashes matched. The cause of the timeout was not established. The harness now logs shutdown durations, warns after six seconds and fails after twenty. The final rerun passed, with clean exits in 1,746 ms, 216 ms and 183 ms and no stderr. Both comparison frames loaded and both panes reached 100% zoom. The 36 files in the portable folder also matched the extracted ZIP by SHA-256.

From **Last import**, F8 checked all nine originals with no issues. After restore, `active-catalog.json` pointed to a new `Recovered-*` folder with the original home as previous. Independent read-only SQLite checks on the original catalog, snapshot and recovered copy found nine photos, three rated, one edited, five history snapshots and one export in each. Both backup hashes matched the manifest. The recovered entries matched the source fixtures by SHA-256 and all nine thumbnails existed under the new catalog, not the old cache.

Dialog screenshots are omitted because they can display local file paths.

## Recovery drill

`flutter test tool/backup_bench.dart` uses a temporary on-disk catalog with 50,000 synthetic photos and 5,000 exposure edits, without media or thumbnail data. Five Flutter test VM runs on this machine gave the following timings. Each total includes the preceding phase; do not add them.

| Phase | Runs (ms) | Median (ms) |
| --- | --- | ---: |
| Snapshot, synchronous portion | 50, 55, 50, 40, 68 | 50 |
| Snapshot, through sealing both copies | 266, 492, 205, 184, 216 | 216 |
| Restore, through copy and verification | 270, 345, 201, 189, 201 | 201 |
| Restore, including catalog reopen and count checks | 649, 5093, 416, 389, 413 | 416 |

Snapshotting temporarily blocks the UI thread. Reopening varied considerably, including one 5.09 s outlier. These timings exclude rebuilding previews and do not predict external drive performance.

`test/backup_test.dart` verifies committed WAL pages, edit history, named versions, stars, tags, album membership, saved searches, source fingerprints and a paused job across restore. It checks switch-back, a corrupt history file, an invalid catalog pointer and a missing database. Copies are independent; no automatic merges or deletion of old catalogs. Keep copies of the original photos and sidecars separately. The checksums detect damage; they do not authenticate untrusted backups.

`test/workflow_test.dart` moves a real test file, puts a valid but different file at the old path and checks that import, relinking and a restarted queued export refuse it. It then reconnects the authentic bytes. Older catalog entries require manual review at their existing path before their identity can be recorded. Relinking is one photo at a time. An in-progress import can leave individual imported photos without a completed Last import view.

## Render and output

The native test `profile_conversion_is_not_just_a_tag` checks the stored code values of a red patch change when exported to Display P3, then reimports the tagged JPEG, PNG and 16-bit TIFF. Each preview channel returned within 3 levels of the original 8-bit patch. This is an interoperability check, not a display calibration or color chart accuracy measurement. The preview remains sRGB. Processing is not guaranteed to preserve every out-of-gamut value.

The packaged worker passed `./tool/raw-check.ps1 -Worker dist/LumaForge-0.5.0-win64/luma_engine.exe` with one NEF, RW2, ORF, CR2, CR3, DNG, ARW, PEF and RAF each. This checked sensor frames, histograms, corrected output, inspection tiles and repeatability, not general support for all files with those extensions.

Release checks: 38 Flutter tests and 17 Rust tests passed, including the opt-in JPEG and real sensor cases. Flutter analysis, Clippy with warnings denied, Dart formatting and Rust formatting passed.

With four Rayon threads, the Sony 6000 × 4000 ARW worker test measured 824 ms for the first 1600 px sensor preview. Median round-trip for 15 native 1280 × 900 pans was 24.90 ms versus 395.42 ms for 15 whole 5200 px overviews. Full-size TIFF took 540 ms. These protocol benchmarks omit UI composition and catalog fingerprinting. Results vary with contention. Run `cargo test --manifest-path engine/Cargo.toml -j 3 --release --locked --offline -- --include-ignored --nocapture --test-threads=1` with `LUMA_JPEGS` and `LUMA_RAW_SAMPLE` set to the JPEG directory and Sony ARW respectively.
