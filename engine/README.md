# Plus2Stop image worker

Build from `engine/` with Rust and the platform SDK. Use Rust MSVC and the Windows SDK on Windows, or native Rust and Xcode on macOS. The [Mac app build](../CONTRIBUTING.md#macos) installs `target/release/plus2stop_engine` beside the client inside the bundle. The worker has no setup step, native image SDK, external camera database, network service or GPU requirement. Use one long-lived process per queue (interactive, thumbnail, export). Drain stdout as binary, stderr independently, and close stdin for shutdown. See the [v1 wire contract](../docs/PROTOCOL.md).

```powershell
cargo build --release --locked
cargo test --release --locked
cargo fmt --check
cargo clippy --release --locked --all-targets -- -D warnings
```

Package `target/release/plus2stop_engine.exe` alongside the client. Default MSVC build imports Windows system APIs, the Universal CRT and `VCRUNTIME140.dll`. For a standalone worker that needs only Windows system APIs, use this alternate build in a fresh PowerShell session (explicit target keeps host build scripts separate):

```powershell
$env:RUSTFLAGS = '-C target-feature=+crt-static'
cargo build --release --locked --target x86_64-pc-windows-msvc
cargo test --release --locked --target x86_64-pc-windows-msvc
# target/x86_64-pc-windows-msvc/release/plus2stop_engine.exe
```

Both builds passed the synthetic suite. `dumpbin /dependents` confirmed the alternate build has no runtime redistributable or image DLL imports. Before distribution, review third-party notices and source/relinking requirements, especially **rawler 0.8.0** (LGPL-2.1; see its packaged LICENSE). Retain the locked dependency sources and reproducible worker build inputs. This repository does not bundle samples or redistributables in the worker.

## Image behavior

* `thumb` without `recipe` prefers the camera's embedded preview. Passing `recipe`, even `{}`, selects sensor development. Thumbnail headers report original oriented dimensions, not requested crop or JPEG size. Optional metadata uses strings, e.g. `100`, `2.8`, `1/125`, `2017-01-22T14:18:36`; time is camera local, without an invented time zone.
* RAW render/export uses rawler sensor decoding, black and white levels, demosaicing, camera white balance, calibration and active crop. The default look adds 1 EV and a soft highlight shoulder after adjustment. It is not a camera JPEG emulation. Support depends on camera, firmware, compression and calibration, not extension alone. Unsupported sensors return errors rather than exporting an embedded preview.
* JPEG, PNG, WebP and TIFF honor orientation. Supported RGB ICC profiles are converted into linear sRGB; untagged integer rasters assume sRGB and untagged float rasters assume linear light. Unusable or non-RGB profiles fall back to those assumptions. This is not a CMYK proofing, HDR or monitor profiling pipeline. Only the still image/first frame is used.
* Immutable float32 RGB is transformed by flip, rotation, crop and coverage-weighted linear downsampling. Processing at the requested resolution includes detail, masks in list order, white balance, eight-band mixer, exposure, vibrance/saturation, luminance tone and spline curve, vignette and deterministic grain. Positive vignette darkens corners. Detail and grain are scale-dependent: inspect at full size for pixel-level judgments.
* A brush combines round-ended strokes using maximum coverage. `breaks` holds sorted starting indices of additional strokes. A single point is a dab; an empty brush has no effect. Radial and brush feather reduce the solid radius to `radius * (1 - feather)`. Coordinates reference the final crop. Linear masks run from zero to one across the specified segment.
* Render bytes are premultiplied RGBA8 for Flutter. Histograms count unassociated sRGB channels, one vote per pixel. Exports have an sRGB (default) or Display P3 (`profile: "p3"`) ICC profile but do not copy EXIF/GPS. P3 converts linear samples into D65 Display P3 primaries before output clamping and encoding. This cannot reconstruct earlier gamut clipping. The canvas is still sRGB. JPEG composites over white; PNG8 and TIFF16 preserve transparency. Outputs are flushed to a same-directory temporary file, synced and persisted without replacing existing files.
* `fingerprint: true` on import requests full-file SHA-256. A matching `expected` identity is required on subsequent guarded calls. `identify`, `thumb` and `export` verify from disk; repeated interactive requests can reuse the digest attached to a matching file stamp. Windows workers disallow concurrent write/delete while reading. For legacy entries a digest must first be established with user confirmation.
* Cache per worker: one decoded source (path, length, modification and creation times), one geometry result, and one prepared edit stage up to four megapixels. Exposure sweeps reuse expensive unchanged mask, detail and color operations. Rayon parallelizes the CPU passes; exposure and output are fused, with tiled local histograms. No wgpu dependency: the measured warm edit path is already below a 16.7 ms frame budget on the reference machine, before UI display. This is not a cross-device frame-rate guarantee.
* Bounds: 1 MiB JSON line, 256 masks, 32,768 brush points, 1,024 curve points, 1 GiB source file, 110 MP image and 65,535 px per dimension. Decoder-specific limits can be lower. These are not a memory sandbox: camera decoders may allocate before reporting dimensions. Float RGB costs 12 bytes/pixel per frame before alpha, intermediates, encoded buffers and decoder scratch. Large files and concurrent full-size requests can consume several GiB. Use local, trusted photos and restart a worker if a codec terminates it.

## Reproduce the measurements

Run the two opt-in integration tests separately. They exercise the binary via real stdin/stdout and create outputs in a disposable directory. The second checks metadata, JPEG thumbnail, edited sensor preview, full matching dimensions and more than 4,096 distinct TIFF16 sample values. Use an ordinary, well-exposed color image for that last assertion. No downloads occur during build or test.

```powershell
$env:PLUS2STOP_JPEGS = (Resolve-Path ../samples).Path
cargo test --release --locked public_samples -- --ignored --nocapture
$env:PLUS2STOP_RAW_SAMPLE = (Resolve-Path 'C:/fixtures/D7000.NEF').Path
cargo test --release --locked real_sensor -- --ignored --nocapture
```

Reference run: Windows x64, Ryzen 5 7600X (6 cores / 12 threads), rustc 1.94.1 MSVC, locked release build, default Rayon pool. Wall time includes JSON, worker computation, response transfer and export sync, not Flutter display. OS file caching was not reset. Cold means a different worker source, not cold storage. Warm sweeps vary exposure ±0.6 EV on `1509316785289-025f5b846b35.jpg` (1800×1192). The full stack includes mixer, detail, tone curve, grain and three masks; exact recipes are in [the test](tests/worker.rs). Times are observations, not CI thresholds.

| JPEG workload | n | median ms | p95 ms |
|---|---:|---:|---:|
| 384 px thumbnails, 15 public files | 15 | 31.5 | 67.7 |
| Cold 1600 px render | 15 | 33.4 | 58.6 |
| Warm exposure only, 1600 px | 31 | 4.3 | 4.9 |
| Warm basic controls, 1600 px | 31 | 7.0 | 7.5 |
| Warm full stack, 1600 px | 31 | 9.3 | 9.9 |
| Full stack, original size → JPEG / PNG / TIFF | 5 each | 56.6 / 25.8 / 26.8 | 84.2 / 26.0 / 31.8 |

Before fusion and prepared-frame reuse the same full-stack sweep measured 34.7 ms median; immediately after it measured 9.2 ms (3.76×). Changing a mask or detail setting invalidates that cache, so the warm figures should not be used for brush drawing or first-load performance.

Real camera fixtures: CC0 entries from [raw.pixls.us](https://raw.pixls.us/), identified below by repository number. Example: [D7000 NEF](https://raw.pixls.us/getfile.php/958/nice/Nikon%20-%20D7000%20-%2014bit%2014bit%20compressed%20%28Lossless%29%20%283%3A2%29.NEF), SHA-256 `639945753240005d80488c0462c01e73a7ab82c96d3d1cdb6661f02e1b3c1319`. Single run per file, fresh worker per row. Order: thumbnail → preview → EV adjustment → default full-size TIFF from cached sensor data. Times in ms. On the E-M5 the thumbnail fell back to full development, so the subsequent preview was already warm.

| ID | Camera | Pixels | Thumb 384 | Preview 1600 | TIFF16 |
|---:|---|---|---:|---:|---:|
| 958 | Nikon D7000 NEF | 4928×3264 | 112 | 271 | 147 |
| 1182 | Canon 5D II CR2 | 5616×3744 | 122 | 373 | 184 |
| 4515 | Canon EOS R CR3 | 6720×4480 | 128 | 495 | 268 |
| 1955 | Ricoh GR II DNG | 3936×2608 | 138 | 231 | 92 |
| 1971 | Sony ILCE-6000 ARW | 6000×4000 | 87 | 283 | 207 |
| 864 | Fujifilm X-T2 RAF | 6000×4000 | 77 | 396 | 212 |
| 2545 | Panasonic GX85 RW2 | 4592×3448 | 87 | 155 | 135 |
| 1084 | Olympus E-M5 ORF | 4608×3456 | 400 | 17 | 144 |
| 1480 | Pentax K-5 PEF | 4928×3264 | 61 | 261 | 138 |
