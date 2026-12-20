# Plus2Stop changes

The [user guide](docs/START.md) describes the current controls and data formats. Versions through 0.6.0 were local LumaForge builds. Historical screenshots, filenames and measurements refer to those builds.

## Unreleased

- Added [Home](docs/DESIGN.md#screen-previews) with folder and file import, recent imports, recent edits and a shortcut to resume editing. Older catalogs list existing edits by import order until you change them.
- Reworked Library, photo viewing, editing, comparison and delivery around the +2 logo, Lucide controls, amber selection highlights and a larger photo canvas. Mac windows use the standard untitled AppKit bar.
- Added keyboard focus indicators and accessible names for photo controls. Tab moves through controls and F6 toggles panels.
- Added an experimental [macOS build](CONTRIBUTING.md#macos) with a bundled Rust worker, Finder integration, Command shortcuts and trackpad gestures. Verified the release on Apple Silicon with locked dependencies.

## 0.6.1 · Plus2Stop

- Introduced the +2STOP wordmark, +2 icon, `plus2stop.exe` and `plus2stop_engine.exe`.
- New installs use the Plus2Stop catalog directory, backups and `.plus2stop.json` files. Existing LumaForge catalogs, backup manifests and sidecars remain readable without a migration.

## 0.6.0 · Looks

- Browse 100 treatments in ten groups on the current image. Preview without adding history, adjust strength, star favorites, save custom Looks or transfer only the treatment.
- Store settings inside each applied Look, so changing the preset collection does not alter a saved edit. Do not edit these recipes with an older build.
- [Validation](docs/STUDIO.md): nine RAW camera samples, extracted-package delivery, 1:1 visual review on real portraits and night photography, and Fit-preview timings.

## 0.5.2 · Windows diagnostics

- Measured catalog release, worker shutdown, window disappearance and process exit separately. [Two of 30 measured exits exceeded six seconds](docs/NATIVE-CLOSE.md). This diagnostic did not resolve the delay.

## 0.5.1 · Closing and reopening

- Preserved focused numeric edits at close, fixed a worker pipe hang and paused pending exports during shutdown.
- Improved missing-original messages and legacy catalog migration. [Close and upgrade checks](docs/CANDIDATE.md).

## 0.5.0 · Catalog recovery and color

- Added verified catalog backups, recovery into a separate catalog and content checks when reconnecting files or exporting.
- Added Display P3 export, last import and undo for ratings and flags. [Recovery and color checks](docs/RELIABILITY.md).

## 0.4.0 · Compare

- Linked photo pairs at native resolution, enabled selective adjustment transfer and released idle worker caches. [Studio checks](docs/STUDIO.md).

## 0.3.0 · Library and corrections

- Added saved searches, auto-advance and indexed catalog updates, plus RGB curves, gray-point sampling, clipping warnings and manual optics controls.

## 0.2.0 · Inspection and delivery

- Added native-resolution image regions, aligned before/after, portable edit snapshots with conflict handling and a persistent export queue.

## 0.1.0 · First Windows build

- Integrated the Flutter Library and Develop views with the Rust renderer and local catalog. [Initial package and workflow checks](docs/CHECKS.md).
