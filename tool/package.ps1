# Local Windows x64 package. Run with pwsh from any directory.
param([string]$RuntimeDirectory,[switch]$NoPub)
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
  $buildArgs = @('build','windows','--release')
  if ($NoPub) { $buildArgs += '--no-pub' }
  flutter @buildArgs
  if ($LASTEXITCODE) {throw 'Release build failed'}
  $version=((Get-Content pubspec.yaml | Where-Object {$_ -match '^version:'}) -split '\s+')[1].Split('+')[0]
  $name="Plus2Stop-$version-win64"
  $out=Join-Path $PWD "dist/$name"
  $stage=Join-Path $PWD ('dist/build-'+[guid]::NewGuid())
  New-Item -ItemType Directory -Path $stage -Force | Out-Null
  $release='build/windows/x64/runner/Release'
  Copy-Item "$release/data" $stage -Recurse
  Copy-Item "$release/plus2stop.exe","$release/plus2stop_engine.exe","$release/*.dll" $stage
  if (!$RuntimeDirectory) {
    $RuntimeDirectory=(Get-Item "$env:ProgramFiles\Microsoft Visual Studio\*\*\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" | Sort-Object FullName -Descending | Select-Object -First 1).FullName
  }
  if (!$RuntimeDirectory) {throw 'Specify -RuntimeDirectory pointing to the x64 Visual C++ redistributable directory.'}
  Copy-Item "$RuntimeDirectory/*.dll" $stage
  foreach ($file in 'plus2stop.exe','plus2stop_engine.exe','flutter_windows.dll','data/app.so','data/icudtl.dat','msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll') {
    if (!(Test-Path "$stage/$file" -PathType Leaf)) {throw "Missing $file"}
  }
  Copy-Item docs/START.md $stage
  Copy-Item engine/README.md "$stage/ENGINE.md"
  cargo metadata --manifest-path engine/Cargo.toml --locked --offline --format-version 1 --filter-platform x86_64-pc-windows-msvc | ConvertFrom-Json | Select-Object -ExpandProperty packages | Sort-Object name | ForEach-Object {"$($_.name) $($_.version)  $($_.license)  $($_.repository)"} | Set-Content "$stage/Rust-dependencies.txt"
  if ($LASTEXITCODE) { throw 'Dependency manifest unavailable' }
  if (Test-Path $out) {Move-Item $out "$out-previous-$([guid]::NewGuid())"}
  Move-Item $stage $out
  Compress-Archive -Force -Path $out -DestinationPath "$out.zip"
  $digest=(Get-FileHash "$out.zip" -Algorithm SHA256).Hash
  "$digest  $name.zip" | Set-Content -Encoding ascii "$out.zip.sha256"
  Get-Item "$out.zip" | Select-Object FullName,Length
  Write-Output $digest
} finally {Pop-Location}
