# Studio field checks · Windows x64

## Plus2Stop 0.6.1 · Windows preview

The [Plus2Stop interface](screenshots/plus2stop.jpg) uses the +2STOP wordmark. All 48 Flutter tests and 19 Rust tests (including the two fixture tests) passed. The packaged worker rendered nine camera formats. The extracted `Plus2Stop-0.6.1-win64.zip` (local SHA-256 `EDC066B2D8273A903B65C19BFE8579E1E5817BACFCB2A34C078A1661D918DC38`) passed the sidecar, export, [comparison](screenshots/plus2stop-survey.jpg), backup, restore and recovery checks. All nine original hashes matched. A 6000 × 4000 Display P3 Silver print JPEG had equal RGB in 384 samples. The upgrade checks cover catalog selection, older backup manifests, and portable sidecar conflict and recovery behavior.

The sections below document earlier LumaForge builds. Filenames, checksums, environment variables and commands refer to those versions, not the renamed package. Use the [current build and verification instructions](../CONTRIBUTING.md) with this source.

## Studio 0.6.0 · Grouped Looks

**Develop → L** opens the browser. Collapse the current heading to see all ten groups; type a name or tag to search across groups. Hover or use arrows to audition the current photo, leave the image or press Esc to cancel, click or press Enter to apply. **B** compares with the original. **Amount** blends from manual corrections alone to the full print in linear light. A finished drag creates one undo step. Removing a print keeps manual work, including edits made after applying it. Star a favorite or save a named variant with its amount. Versions capture the entire edit; custom Looks do not store this photo's crop, lens work or masks. To copy only the treatment, use Ctrl+C, select the other photos, then Ctrl+Shift+V. Deselect everything except **Look only** before applying.

![Black & White on the current photo](screenshots/looks-browser.jpg)

The 100 built-ins include **Black & White 16**, Portrait 12, Film 12, Cinematic 10, Landscape 10, Everyday 8, Travel & Street 8, Golden Hour 8, Night 8 and Vintage & Toned 8. Favorites, Recents and My Looks are catalog views, not extra presets. The six older names remain searchable. Existing manual recipes, history and saved versions are not rewritten. A newly applied layer stores its own ID, name, version, settings and amount, not a pointer into a mutable catalog. The sidecar contains this layer but does not transfer stars, recents or custom collections. Do not edit a treated photo with earlier builds that lack layer support.

![Silver print at 0%, 50% and 100%](screenshots/looks-amount.jpg)

### Art checks

[First 25 for review](screenshots/looks-first.jpg) · [Final labeled collection](screenshots/looks-all.jpg) · [Portrait patch sheet](screenshots/looks-skin.jpg) · [Synthetic night](screenshots/looks-night.jpg) · [Scene statistics](qa/060-art.csv)

Rendered all 100 settings on five JPEG scenes, Sony ARW, Canon CR3, a low-key composite and a warm-patch/color/gray chart. All 144 full-strength neutral prints had equal R, G and B at every sampled **image pixel** in the 256-edge render. Channel weighting comes before tone mapping: Red Filter Sky suppresses blue, Soft Skin favors warm colors. Tinted prints live in Vintage & Toned. The patches and simulated low light are stress tests, **not a real portrait or night shoot**. No personal portrait files were used; check skin rendition and noise at 1:1 before delivery.

The review measured absolute channel difference on every 13th pixel, averaging each of 4,950 pairs equally across the seven photographs (8-bit levels). Closest mean difference: Print 400 vs Clean Color, 3.57; Platinum vs Alabaster, 8.76; Clean Color vs Market Color, 6.83. This catches duplicate outputs, not all perceptual similarities. Retuning the toe of Golden hour reduced pixels with all three channels below 3 from 19.39% to 0.16% on the low-key fixture. Reducing the Hard Noir shoulder reduced all-channel values above 252 on the forest scene from 7.25% to 0%. Strong treatments can still lose detail (Push Two on the low-key composite: 11.24% near black); dial Amount back to taste.

Reproduce with **local fixtures only**: `./tool/look_charts.ps1`, `dart tool/look_proofs.dart <paths...>` using the filenames in the CSV, `python tool/look_review.py`, then `./tool/look_sheet.ps1 -Scene 1493246507139-91e8fad9978e.jpg -Columns 10 -Width 190 -Out local/all.jpg`. The proof tool writes `local/proofs/`, using the same native worker for RGBA analysis and printed thumbnails. Run from a clean proof directory. Contact sheets are reduced for comparison, not color-managed print targets.

#### Supplemental 0.6.0 check: real portraits and city lights

Four public-domain photographs, separate from the nine scenes above: NASA’s [Mae Jemison](https://commons.wikimedia.org/wiki/File:Mae_Carol_Jemison.jpg) and [Sally Ride](https://commons.wikimedia.org/wiki/File:Sally_Ride_in_1984.jpg), Pete Souza’s [Barack Obama](https://commons.wikimedia.org/wiki/File:President_Barack_Obama.jpg) (960-pixel-wide Commons JPEGs), and Carol M. Highsmith’s [Las Vegas at night](https://www.loc.gov/resource/highsm.04649/) (Library of Congress, 1024 × 683 JPEG). Sources and sheets remain ignored under `local/looks-real/`, not bundled or committed.

`tool/look_proofs.dart` used the release catalog and a worker matching the extracted ZIP worker by SHA-256 (`1E825BD8AD66FEBAEBD84297A05DF50729ACA355EF4FD7C59385D04CFB4204FB`). All 400 full-strength renders completed. All 64 B&W proofs had equal RGB at every pixel at a 256-pixel long edge. Visually reviewed 12 Portrait and 16 B&W treatments per portrait plus all eight Night treatments on Las Vegas, then compared selected 1:1 crops to untreated renders.

- **Portraits:** Window Light preserved eye detail; Candlelight pushed already warm skin toward orange. Graphite accentuated texture and bright teeth. Red Filter Sky darkened Ride’s blue suit substantially: whole-frame near-black pixels rose from 1.01% to 6.41% (all channels below 3). Soft Skin retained more shadow detail.
- **Night:** Nocturne held the building lights apart. After Hours made sky noise more visible; Starlight deepened shadows (0% to 1.48% near black). The bright fountain was already clipped in the source. Reduce Amount when preserving dark detail matters.

No blocking rendering defect was apparent. This checks appearance on four web JPEGs, not calibrated skin accuracy or high-ISO RAW noise performance.

### Delivery and responsiveness

**Windows x64 evaluation build** `LumaForge-0.6.0-win64.zip` · 19,458,256 bytes · SHA-256 `6A19A845573FDBF802C9094D79DE7C6472527884A9E5DC34E11A9FBFBB2F0107`. The 36 extracted files matched the staged package by SHA-256. The ZIP is unsigned and local, not a public release.

`./tool/verify.ps1 -Deliver` ran on disposable copies of nine cameras' files. The Sony ARW produced a 6000 × 4000 Display P3 JPEG (ICC red X 0.51495); all 384 samples had equal RGB, with green spanning 18–235. The five-star sidecar preserved Silver print v1, 100%, weights 24/68/8. The run also exercised comparison, backup, restore and recovery startup. All nine input hashes stayed unchanged.

[RAW restart frames](screenshots/looks-restart.jpg), in reading order: audition, cancel and star, reopen the applied favorite, adjust to 50%. Both isolated catalogs (RAW and JPEG) recorded Original → Silver print 100% → Amount 50%. Neither audition nor starring added a history step. Subsequent RAW angle, balance and curve edits kept the layer at 50%.

**Regression checks.** 46 Flutter tests, 8 Rust unit tests, 9 worker tests and both opt-in release tests (public JPEGs and real sensor) passed. Flutter analysis, formatting and Clippy with warnings denied passed. `tool/look_compat.dart` compared the extracted worker with 0.5.2: four legacy recipes each on the Sony ARW and mountain JPEG matched byte for byte at 1024 pixels. Zero strength and removal returned those same pixels. A 76% Hard Noir proof matched a normal render at 224 pixels in all eight cases.

`tool/raw-check.ps1` used the packaged worker on NEF, RW2, ORF, CR2, CR3, DNG, ARW, PEF and RAF. All nine sensor responses passed byte count, histogram and repeat-render hash checks. Cold 1600-edge renders took 747–1,972 ms; corrected renders 326–1,101 ms; native 1280 × 900 tiles 208–279 ms; repeat corrected renders 82–124 ms. These worker timings do not measure the UI.

**Windows exit remains a separate issue.** The delivery harness observed process exit after 236, 2,472 and 1,841 ms on RAW and 216 and 3,101 ms on JPEG. An earlier JPEG preflight took **6,609 ms**, exceeding six seconds. These five final observations are not a repeat of the [strict shutdown diagnostic](NATIVE-CLOSE.md), which remains unchanged. Neither a responsive canvas nor window disappearance proves process exit.

| Extracted app, 1440 × 878, two Rayon threads | First proof | Three keyboard Fit auditions | Reopen drawer | First proof after app restart |
|---|---:|---:|---:|---:|
| Sony 6000 × 4000 ARW | 255 ms | 250 / 210 / 136 ms | 25 ms | 89 ms |
| Mountain 1800 × 1200 JPEG | 46 ms | 63 / 37 / 57 ms | 36 ms | 535 ms |

[Timing traces](qa/060-looks.csv) show 14 proofs rendered per first drawer, not 100. Reopening used 14 hits and no further renders, with 1,869,056 cached bytes. Before the Fit change the first recorded canvas took 2,869 ms on RAW and 124 ms on JPEG, versus 250 and 63 ms here. Load varied, and the earlier trace could include superseded requests; these observations are not a controlled speedup. The first RAW proof itself was slower (154 → 255 ms).

**How to read the timings.** `tool/capture.ps1 -Extra -Looks` enables `LUMAFORGE_LOOK_TRACE` on the test instance. Proof time starts when opening the drawer. Canvas time starts when asking for a candidate; the arrow-key test does not include the 85 ms pointer delay. Both stop at Flutter frame submission, not monitor scanout. Separate screenshot checks require texture in the first tile, a colored or neutral canvas as appropriate, and a gold star where expected. These are individual local runs, not latency guarantees.

Fit auditions use a 960-pixel long edge and keep one projection separate from the 2048-pixel committed overview. The projection costs at most 10.55 MiB of pixel data. Applying a Look still renders the normal overview; inspection uses native tiles and export uses the requested dimensions. The 6 MiB thumbnail cache budget is for decoded RGBA pixels, not the whole app or the camera decode. The shared worker accepts one proof at a time and prioritizes the canvas between proofs.

## Studio 0.4 · Windows x64

`dist/LumaForge-0.4.0-win64.zip` · 19,329,947 bytes · SHA-256 `6C1FA86E74E017DBA490D9DFA58FD44BD46E5434FE4DF4D856CB68D7060528FC`.

**Photo comparison.** In the extracted app, held the Sony ARW as reference, advanced to a Panasonic RW2, rated the candidate five stars, checked [both at Fit](screenshots/survey.jpg) and [linked at 100%](screenshots/linked.jpg), then swapped, returned to Develop and auto-advanced through Unrated. The screenshots are reduced for this page. Linking matches physical scale and normalized center, not subject alignment. The delivery check read a 6000×4000 JPEG, verified the sidecar rating and temperature, and rehashed all nine input files unchanged.

**Worker memory.** Run `./tool/verify.ps1 -Version 0.3.0 -Deliver` and `./tool/verify.ps1 -Version 0.4.0 -Deliver` from this checkout with the archives and nine camera fixtures under `local/cameras`. Use `$env:RAYON_NUM_THREADS=4`. Each run uses its own catalog and source copies; inspect the printed capture folder and `workers.csv`. These are snapshots of summed working sets for `luma_engine.exe` children only, not peak or total app memory. The 0.4 run includes comparison before returning to Library; 0.3 had no pair mode.

| Stage | 0.3 workers / MiB | 0.4 workers / MiB |
|---|---:|---:|
| Export queue after JPEG delivery | 4 / 1,107.5 | 2 / 612.3 |
| 3.5 seconds later | 4 / 1,107.4 | 1 / 322.6 |
| Comparing two photos | — | 2 / 523.8 |
| Back in Library after culling | 2 / 613.9 | 0 / 0 |

The settled decrease was 784.8 MiB (71%). A second fresh 0.4 extraction measured 612.4, 322.7, 815.5 and 0 MiB at the same stages. The pair sample included three children that time; two panes do not limit the total to two processes. Background thumbnail and import workers have five-second idle timers. Both launches exited cleanly and the PNG hashes for Fit, linked zoom, swap, Develop return, Library return and culling matched the reviewed run.

Releasing caches trades memory for a new worker start and decode on the next request. An earlier build lost the capture window after swapping; the cause was not established. A separate `tool/capture.ps1 -StressPairs -Width 1120 -Height 750` run on the final build with two copies of the same ARW exercised five compare/zoom/swap/fit/close cycles. All five Library return frames had the same PNG hash and zero child workers. The capture script checks the window and process; visual content still needs manual review.

**Selective paste.** `flutter test --no-pub -r expanded tool/transfer_bench.dart` writes two history checkpoints for each of 500 previously unedited photos. Single local Windows Flutter test run: 2,726 ms with individual transactions → 34 ms with grouped history writes (~80×). The test reads all 1,000 checkpoints back after timing and verifies that exposure did not leak through the selection. It measures history writes, not UI, the separate catalog save, or thumbnail regeneration. Failed batches roll back history including the old redo branches (`test/edits_test.dart`).

**Validation.** 35 Flutter tests (including 940×630 interactive settings transfer and compact 800px pair comparison), 16 release Rust tests including local samples, Flutter analysis, Dart formatting, Rust formatting and Clippy with warnings denied. Repeated Sony timing on this shared desktop: old 5200 overview median 240.68 ms, 1280×900 native tile 17.99 ms over 15 requests each. The original inspection run below used the same workload, not necessarily the same machine load.

## Studio 0.3 · Windows x64

`dist/LumaForge-0.3.0-win64.zip` · SHA-256 `D9581188EE442BFFE239395A70B396CA6A1D17B3CADC115B11681D3B8471607C`. Re-run `tool/verify.ps1 -Version 0.3.0 -Deliver` with nine local cameras. Flutter: 31 tests passed, analysis clean. Includes the 0.2 exchange/export tests and exercises reopening, conflict review, [geometry](screenshots/optics.jpg), WB sample, [channel curves](screenshots/curves.jpg) and [grid culling](screenshots/cull.jpg). Full resolution and ZIP checks are automated; screenshots are manually reviewed.

`tool/raw-check.ps1` on nine files (NEF/RW2/ORF/CR2/CR3/DNG/ARW/PEF/RAF), 10–30 MP, release worker with four Rayon threads. One pass, shared Windows desktop. Cold 1600px sensor overview 315–938 ms (median 540); first corrected overview 162–294 ms (205); native 1280×900 corrected tile 61–126 ms (79); repeated corrected overview 27–98 ms (38). Recipe includes straighten, vertical perspective, distortion, exposure, temperature, red curve, chroma noise reduction and RAW hue. Every repeated overview matched its first edited RGBA digest and differed from the unedited version; RGB histogram counts checked. These are not color-accuracy or camera coverage guarantees.

## Indexed catalog · 50,000-record shoot

`flutter test --no-pub -r expanded tool/catalog_bench.dart` on Windows, Flutter test VM. Baseline at 2bd4cac vs copy-on-write view. Same local SQLite fixture, 50k distinct synthetic camera paths and metadata, sorted by filename, no filters. Four warm-ups then 40 operations near position 43k per group. Wall time includes SQLite updates and reading the visible length, **not** photo decoding or UI paint. Open (includes assertion) was 213 → 170 ms on these single runs. Timings are observations, not guarantees.

| Operation | Previous median / p95, µs | Indexed median / p95, µs |
|---|---:|---:|
| Select one | 191 / 315 | 36 / 84 |
| Set 4 stars + read unrated count | 25,270 / 34,317 | 31 / 69 |
| Replace thumbnail path | 14,895 / 17,214 | 22 / 54 |

The fast paths avoid re-sorting 50k records when membership and order are unaffected. A rating sort, rating filter or change in membership still requires a view rebuild. Startup still loads metadata strings and recipe JSON strings into RAM; this is not a claim of unbounded scalability.

## 0.2.0 · Windows x64

`dist/LumaForge-0.2.0-win64.zip` • 19,237,644 bytes • SHA-256 `a15f2161fb8dff8f79b63f084126f90ed6c344b847dccb9ca9707874b9d08b34`

`./tool/verify.ps1 -Deliver` checksum-verified and extracted the archive to a fresh directory, imported nine camera files, applied Golden hour, zoomed and panned with Compare, set five stars, saved a sidecar and queued a JPEG. Decoded the result at 6000×4000, verified rating and temperature in the JSON, and rehashed all nine originals unchanged. Two clean launches with a disposable catalog, no stderr. The first Flutter check caught a 27 px checkbox overflow; shortened its label, reran all 29 checks successfully and rebuilt before this ZIP run. The real worker integration test covers frozen crop/turn snapshots, restart, simulated interruption, resume, cancel, skip, retry, custom size and output collisions. Source paths are references, not file snapshots.

Dialog screenshots are omitted because they can display local file paths.

## Inspection

`Z` switches between Fit and actual sensor/output pixels, `F` fits. Double-click targets the pointer. Drag the locator or photo to pan; middle-drag pans even while masking. `B` splits aligned before and after images; hold `\` for a momentary original. Zoom percentages refer to physical display pixels after orientation and cropping, not the preview JPEG or a multiple of Fit.

The first view is a 2048 px long-edge overview (960 during slider drags). When this would be magnified, inspection requests a native-resolution region, plus 128 px overscan on each available side. The overview stays visible during movement. The worker pads the region for sharpening, denoise and both clarity passes, and keeps full-image coordinates for grain, vignette and masks. A 16 MP visible-region budget limits transfers at intermediate magnifications; the overview is used above this budget. The histogram describes the full overview, not just the visible crop. The sensor decode still resides in memory.

Windows release run at 150% display scale: imported nine camera files, applied Golden hour to Sony ARW, split, switched to actual pixels and jumped with the navigator. Both launches exited with empty stderr. The capture is reduced for documentation. Inspection showed a duplicate 100% readout, so the shortcut button now changes to Fit when zoomed.

![Actual pixels and panned comparison](screenshots/inspection.jpg)

### Measurements

`RAYON_NUM_THREADS=4`, Windows release worker, warm Sony ILCE-6000 ARW (6000 × 4000), 15 requests per mode with contrast, temperature, vibrance and vignette. Measured in `engine/tests/worker.rs::real_sensor`, running `cargo test -j 3 --manifest-path engine/Cargo.toml --release --locked -- --include-ignored --nocapture --test-threads=1` with `LUMA_RAW_SAMPLE` and `LUMA_JPEGS` set. Includes worker pipe round-trip and histogram validation; **not** screen latency or FPS.

| Requested image | Median | p95 |
| --- | ---: | ---: |
| Previous 5200 px overview path | 167.89 ms | 262.58 ms |
| Native 1280 × 900 changing regions | 11.80 ms | 13.38 ms |

The smaller transfer is 14.2× faster per request on this run. The old view re-used one scaled frame during pans; the new one requests more regions as needed. Cold sensor preview at 1600 took 489 ms; full 16-bit TIFF took 382 ms. The synthetic ROI regression compares against a full render within one code value, including transparency, orientation, crop, clarity, sharpen, denoise, masks and grain.
