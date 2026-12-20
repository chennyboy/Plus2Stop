# Why Plus2Stop uses Flutter and Rust

**Recommendation — keep the split.** Flutter owns the desktop workflow and displays pixels. Rust owns the image pipeline, from decoding through export. They can evolve independently because the [worker protocol](PROTOCOL.md) is small, and the same rendering code serves both the interactive preview and the output file.

## What happens when you move Exposure

1. The [inspector](../lib/inspector/controls.dart) updates a recipe. The [Studio](../lib/main.dart) keeps a draft during the drag and records the finished adjustment in history.
2. [Preview](../lib/preview.dart) submits the latest state to a long-lived [worker](../lib/engine.dart). Pending intermediate states can be discarded when the pointer moves faster than rendering.
3. Rust reads the source, reuses cached pixels when it can, and applies the [development operations](../engine/src/develop.rs). It writes a JSON header with dimensions and histogram data followed by binary RGBA pixels. Flutter draws the result, crop handles and other overlays.
4. [Export](../lib/delivery.dart) queues the source path and an edit snapshot. The worker renders at the requested size, embeds a color profile and writes a new file. The original stays intact.

## What the libraries do

The [Flutter manifest](../pubspec.yaml) and [Rust manifest](../engine/Cargo.toml) describe the direct dependencies. [pubspec.lock](../pubspec.lock) and [Cargo.lock](../engine/Cargo.lock) pin the resolved versions.

| Component | Library and responsibility |
| --- | --- |
| Interface | Flutter and Dart for layout, painting, gestures and state. `lucide_icons_flutter` provides the toolbar and panel icons. |
| Desktop integration | `window_manager` for window controls, `desktop_drop` for drops, and `file_picker` for native file and directory dialogs. `path` handles filesystem paths. `path_provider` is declared, while [Vault](../lib/backup.dart) selects the catalog home using environment variables. |
| Catalog and edits | Dart `sqlite3` opens [library.sqlite](../lib/library/catalog.dart) for current photo records and [history.sqlite](../lib/edits.dart) for history, versions, Looks and export jobs. `crypto` supports file and record checks. |
| RAW development | [Rawler 0.8.0](../engine/src/source/raw.rs) decodes sensor data and performs calibration, demosaicing, white balance and active-area cropping. Plus2Stop skips Rawler's final sRGB encoding, keeps linear floating-point samples and applies orientation and its own recipe. Embedded JPEGs are for fast browsing. |
| Other inputs | [image, tiff and kamadak-exif](../engine/src/source.rs) handle raster decoding, TIFF profile extraction and metadata. |
| Processing | Plus2Stop implements its own geometry, curves, mixer, masks, detail and highlight treatment. `rayon` parallelizes CPU work. [moxcms](../engine/src/source/color.rs) handles supported ICC transforms and output profiles. |
| Output | [image](../engine/src/sink.rs) encodes JPEG, PNG and TIFF. `bytemuck` exposes typed samples as bytes and `tempfile` stages output before it is persisted without overwriting. |
| Worker interface | [serde and serde_json](../engine/src/main.rs) implement the local request and response format. `anyhow` adds error context and `sha2` checks original file identity. |

## Trade-offs worth measuring

The separate worker keeps heavy CPU work off the UI thread, isolates decoder failures and makes headless tests possible. It also costs memory when preview, comparison and export workers hold separate copies of a large image. An uncompressed 24 MP float RGB frame alone takes about 288 MB. Sending a 1600 × 1067 RGBA preview moves roughly 6.8 MB before any display upload.

The [Windows measurements](../engine/README.md#reproduce-the-measurements) show a warm exposure median of 4.3 ms and a full edit median of 9.3 ms on one JPEG workload. They exclude Flutter display work. Measure the full interaction on representative Macs and Windows machines before investing in shared textures, a GPU implementation or a different UI toolkit. Check worker shutdown and idle memory separately.

Photo quality depends on the decoder, camera profiles, processing choices and color pipeline. Compare Rawler with LibRaw on problematic cameras and evaluate the default RAW exposure and highlight treatment. The working preview is sRGB, including when exporting Display P3. Monitor-aware proofing remains open. See the [prioritized tasks](../TODO.md) for the evaluation plan.
