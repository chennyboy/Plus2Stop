# Working on Plus2Stop locally

Clone the public source and work from its root:

```powershell
git clone https://github.com/chennyboy/Plus2Stop.git
cd Plus2Stop
git status -sb
```

## Build and test

### macOS

Use Flutter with desktop support (development SDK 3.41.6, Dart 3.11.4), a selected Xcode installation including the macOS SDK, CocoaPods, a native stable Rust toolchain with Cargo, and Python 3. The first build needs access to pub.dev, crates.io and the Flutter and CocoaPods dependencies. Run from the repository root.

```sh
./tool/build-macos.sh
flutter analyze --no-pub
flutter test --no-pub --concurrency=1
cargo test --locked --manifest-path engine/Cargo.toml
```

The [build script](tool/build-macos.sh) enforces the Dart lockfile and builds the release app for the host architecture. An [Xcode build phase](macos/build-worker.sh) builds the locked Rust worker and signs the copy in `Contents/MacOS`. The script verifies the app signature, asks the bundled worker to render a 64 × 64 RGBA preview of the project icon, and checks a PNG export in a temporary directory. Run the build before the Flutter tests so they can use the native worker in `engine/target/release`.

The result is `build/macos/Build/Products/Release/Plus2Stop.app`. This is an ad hoc signed, unsandboxed build for local evaluation. It targets macOS 12 or newer and has no Developer ID signature or notarization. Keep the bundle intact. Verify drag and drop, Finder reveal, recovery and both window close and Command-Q with a temporary catalog before using personal photos.

### Windows

Use Windows x64, PowerShell 7, Flutter with Windows desktop support and Dart compatible with [pubspec.yaml](pubspec.yaml), Visual Studio's Desktop development with C++ workload and Windows SDK, and Rust MSVC with Cargo, rustfmt and Clippy. Dependency downloads may be needed on the first build. Keep `pubspec.lock` and `engine/Cargo.lock` under version control.

```powershell
$env:CARGO_BUILD_JOBS = '2'
$env:RAYON_NUM_THREADS = '2'
flutter pub get
cargo build --release --manifest-path engine/Cargo.toml --locked
flutter analyze --no-pub
flutter test --no-pub --concurrency=1
cargo fmt --manifest-path engine/Cargo.toml --check
cargo test --manifest-path engine/Cargo.toml --locked
cargo clippy --manifest-path engine/Cargo.toml --locked --all-targets -- -D warnings
flutter build windows --release --no-pub
```

[Windows CMake](windows/CMakeLists.txt) builds the locked Rust worker and installs it alongside the app. The two ignored Rust tests require [local image fixtures](engine/README.md#reproduce-the-measurements); run them separately. Check [the worker protocol](docs/PROTOCOL.md) when changing rendering or recipe handling.

## Run in isolation

On Mac, run the executable directly to pass a fresh catalog directory to that process.

```sh
PLUS2STOP_HOME="$(mktemp -d)" build/macos/Build/Products/Release/Plus2Stop.app/Contents/MacOS/Plus2Stop
```

In a new PowerShell session, use a disposable catalog and copies of non-sensitive photos. The variable below applies to that shell and its child processes; close the shell after testing.

```powershell
$env:PLUS2STOP_HOME = Join-Path $env:TEMP ("Plus2Stop-" + [guid]::NewGuid())
& .\build\windows\x64\runner\Release\plus2stop.exe
```

Keep camera fixtures in `local/cameras/` and JPEG fixtures in `samples/`. Do not commit personal photos, sidecars, catalogs, backups, logs, generated binaries or credentials. Review any screenshot for visible names and paths. Check `git diff --check` and `git status -sb` before committing.

## Package and verify on Windows

Run `./tool/package.ps1 -NoPub` after fetching dependencies. It builds the app and creates a folder, ZIP and SHA-256 file under `dist/`. Use `-RuntimeDirectory` if the script cannot locate the x64 Visual C++ redistributable. Preserve existing artifacts first if you need a specific ZIP: packaging replaces the same-version archive.

For a full acceptance run, use the [documented camera set](engine/README.md), including the 6000 × 4000 Sony ARW. The sample files are not in Git. Use only disposable test copies. The archive check in `tool/verify.ps1` calls `tool/capture.ps1` with coordinates and color probes calibrated for version 0.6.1. Use the second command only for that historical build until the probes are updated.

```powershell
./tool/raw-check.ps1 -Worker dist/Plus2Stop-0.6.1-win64/plus2stop_engine.exe
./tool/verify.ps1 -Deliver
```

The archive check extracts into a temporary folder, copies its fixtures, exercises the running app and compares source hashes. Keep generated captures in `local/`. Record the exact artifact, changes, test results and remaining limitations in [docs/](docs/). Check process exit rather than window disappearance when testing [shutdown](docs/NATIVE-CLOSE.md).

## Back up the repository

To save committed history for all local branches and tags, run this from the project root with a clean working tree. Use a fresh filename for each snapshot.

```powershell
New-Item -ItemType Directory -Force dist | Out-Null
$bundle = "dist/Plus2Stop-$(git rev-parse --short HEAD).bundle"
git bundle create $bundle --branches --tags HEAD
git bundle verify $bundle
```

Copy the bundle to a different drive for protection against disk failure. To recover into a **new** folder from the same shell:

```powershell
git clone --branch main $bundle ..\Plus2Stop-restored
git -C ..\Plus2Stop-restored fsck --full
```

A bundle holds committed source, documentation and tracked screenshots. It does not save uncommitted edits, local Git settings, ignored build outputs, camera fixtures or the application's photo catalog. For **photo and edit backups**, follow [Storage and recovery](docs/START.md#storage-and-recovery) instead.
