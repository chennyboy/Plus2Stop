<img src="docs/plus2stop.png" width="80" alt="+2">

# Plus2Stop

**+2STOP · Windows x64 preview · Experimental macOS 12+ target**

Plus2Stop is a desktop darkroom for sorting a shoot, developing RAW photos and exporting finished images. It references your originals in place and saves edits separately. The Flutter interface, SQLite catalog and Rust image engine run on your computer. No account, server or darktable installation is required.

[First session](docs/START.md) · [Screen designs](docs/DESIGN.md) · [Architecture and libraries](docs/ARCHITECTURE.md) · [Build and test](CONTRIBUTING.md) · [What changed](CHANGELOG.md) · [To-do list](TODO.md)

![Develop with a large preview, RGB histogram, Edit controls and filmstrip](docs/screenshots/desktop-edit.png)

See [Home, Library, Compare and the other workspaces](docs/DESIGN.md#screen-previews) with a sample catalog. The previous [Windows release report](docs/STUDIO.md) covers version 0.6.1.

## Start here

**On macOS**, follow the [Mac setup](CONTRIBUTING.md#macos) and run `./tool/build-macos.sh` to build and check a local app including the Rust engine. The [Apple Silicon release checks](docs/DESIGN.md#verification-on-21-december-2026) cover startup, rendering and export.

**On Windows**, follow the [Windows setup](CONTRIBUTING.md#windows) and run `build\windows\x64\runner\Release\plus2stop.exe`. Keep the app, `plus2stop_engine.exe`, DLLs and `data` folder together. For a portable build, `./tool/package.ps1` creates `dist/Plus2Stop-0.6.1-win64.zip` locally. Extract the entire ZIP before starting the app.

## From import to delivery

Use **Command** for **Ctrl** shortcuts on Mac.

1. **Cull.** Drop a folder on Home or press **Ctrl+I**. Open Library with **G**. Rate with **0–5**, flag with **P** or **X**, and press **Q** to compare two candidates with linked zoom and pan.
2. **Develop.** Press **D** to adjust light, RGB curves, color, geometry and masks. Use **Z** for actual pixels and **B** to compare with the original.
3. **Try a Look.** Press **L** and use the arrows to audition 100 treatments in ten groups, including 16 neutral black-and-white prints. **Enter** applies one; **Esc** cancels. Change Amount or remove the Look without losing manual corrections.
4. **Export.** Press **Ctrl+Shift+E** to queue JPEG, PNG or 16-bit TIFF in sRGB or Display P3. Existing files are never replaced. The canvas stays sRGB.

![Library grid with collections, filters and selection actions](docs/screenshots/desktop-library.png)

## Keep your work safe

- **F8** opens Catalog care. Catalog backups include edits and history, **not original photos or sidecars**. Back those up separately. **Ctrl+S** saves or reviews a portable `.plus2stop.json` snapshot.
- Use 0.6.0 or later for photos with Looks. Earlier builds do not understand that layer. Plus2Stop does not import darktable databases or reproduce XMP edit histories.
- New catalogs default to `%LOCALAPPDATA%\Plus2Stop` on Windows and `~/Library/Application Support/Plus2Stop` on macOS. [Upgrading from LumaForge](docs/START.md#storage-and-recovery) keeps existing catalogs and sidecars in place. For testing, [use a separate catalog](CONTRIBUTING.md#run-in-isolation). Never open the same catalog in two builds.

## Validation and limits

The [0.6.1 checks](docs/STUDIO.md) cover 48 Flutter tests, 19 Rust tests including two opt-in fixture tests and nine camera samples. [See the full collection](docs/screenshots/looks-all.jpg).

This is an evaluation build. Some Windows processes [take longer than six seconds to exit](docs/NATIVE-CLOSE.md) after the window disappears. Camera support depends on the sensor and compression. Large images can use several GiB of RAM. There is no monitor-specific proofing, HDR output, automatic lens database or tethering.

## Repository map

| Path | Contents |
| --- | --- |
| [lib/](lib/) | Flutter application, Library, Develop, Looks, catalog and export queue |
| [engine/](engine/README.md) | Rust decoding, processing, color management and output |
| [windows/](windows/) | Native window, lifecycle and CMake packaging |
| [macos/](macos/) | AppKit window, Xcode project and Rust worker packaging |
| [test/](test/) · [engine/tests/](engine/tests/) | Desktop and image-worker regression tests |
| [tool/](tool/) | Local packaging, Windows automation, proofs and benchmarks |
| [docs/](docs/) | User guide, QA reports, screenshots and [worker protocol](docs/PROTOCOL.md) |

## License

No project-wide redistribution license has been selected. Review [third-party obligations](engine/README.md) before sharing source or binaries.
