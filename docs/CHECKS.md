# LumaForge 0.1 — release checks

**Target:** Local Windows x64 build. The UI and native worker run as separate processes. This is a working photography application, not a mockup or a database migration tool.

## What was exercised

- `flutter analyze` clean. `flutter test` ran 26 tests after building the native worker. The integrated window test covers Library, Develop, Looks, Crop, Compare, Mask, five-star rating, selecting 16-bit TIFF, returning to the grid and reopening the local database. The release worker integration test actually exports JPEG, PNG and TIFF, checks a Unicode path and a broken file, verifies original bytes remain equal, and moves and relinks the original. Catalog tests exercise per-photo batch editing and duplicate-path rejection. Grid virtualization is exercised with 1,000 catalog entries, **not** 1,000 RAW decodes.
- `cargo clippy --manifest-path engine/Cargo.toml --all-targets --release --locked -- -D warnings` clean. Rust release tests: ten standard tests plus two data-dependent cases with `LUMA_RAW_SAMPLE` pointing to a camera file and `LUMA_JPEGS` pointing to a folder of 15 JPEGs. The nine separately checked RAW inputs are listed in the [worker notes](../engine/README.md). These are sample camera and compression combinations, not blanket format support.
- Desktop captures are from Win32 `PrintWindow` on the running release app, not designer exports. [Library](screenshots/library.png), [framing](screenshots/crop.png), [comparison](screenshots/compare.png), [RAW looks](screenshots/raw-looks.png), [RAW comparison](screenshots/raw-compare.png) and [restored state](screenshots/raw-reopened.png) show iteration builds. The JPEG scenes are Unsplash samples; camera fixtures are from the CC0 subset of raw.pixls.us. No full original inputs or catalogs are in the repository.

## Design and reliability changes made during verification

1. Render each look on the active image instead of showing generic swatches. Keep the split comparison aligned to the current geometry and label both halves. Background thumbnail work must not replace a later edit or a newly linked image.
2. Keep separate brush passes independent. The initial continuous path painted a connecting line when the pointer lifted. The recipe now marks each new stroke and the painter and engine agree on empty brushes.
3. Treat moved files as recoverable. A relink decodes the replacement before changing the catalog identity. If the thumbnail cache was interrupted, startup can reconstruct it from the committed recipe. An offline source retains its last preview.
4. A 940 × 630 integrated window test found a 9 px overflow with wide test glyphs. Flexible editor tabs and tighter padding fix it. The same test exposed a pending four-minute deadline during rapid shutdown. Disposing the image worker now cancels its pending request. The test passed three consecutive runs before the whole suite passed.

## Portable smoke test

Run `./tool/package.ps1`, verify the SHA-256, unpack into a separate directory, and pass the extracted EXE to `./tool/capture.ps1 -Bin <exe> -Source <camera-folder> -Choose '*.ARW' -Width 1440 -Height 878 -Extra`. The reference set contains one ARW, CR2, CR3, DNG, NEF, ORF, PEF, RAF and RW2. The first launch imports nine photos and applies **Golden hour** to the Sony. The second launch reopens that image against the same isolated test catalog. Inspect the database for nine preview files, rating 5 and temperature +22 on the edited photo, and check stderr from both runs. This verifies extraction and relaunch on the development PC, not a clean OS install.

![Extracted release: library, crop, split preview, restored edit](screenshots/package-check.png)
