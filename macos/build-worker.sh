#!/bin/bash
# Xcode runs this in the Runner target before signing the application.
set -euo pipefail
export PATH="$PATH:${CARGO_HOME:-$HOME/.cargo}/bin:$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin"
if ! command -v cargo >/dev/null; then
  echo 'error: Install the Rust toolchain before building Plus2Stop.' >&2
  exit 1
fi

engine="$PROJECT_DIR/../engine"
target="$engine/target"
out="$TARGET_BUILD_DIR/$EXECUTABLE_FOLDER_PATH/plus2stop_engine"
mkdir -p "$(dirname "$out")"
host="$(rustc -vV | sed -n 's/^host: //p')"
slices=()
for arch in $ARCHS; do
  case "$arch" in
    arm64) triple=aarch64-apple-darwin ;;
    x86_64) triple=x86_64-apple-darwin ;;
    *) echo "error: Unsupported worker architecture $arch" >&2; exit 1 ;;
  esac
  if [[ "$triple" == "$host" ]]; then
    # Keep the native test worker in the same place as cargo build --release.
    cargo build --manifest-path "$engine/Cargo.toml" --locked --release --target-dir "$target"
    slices+=("$target/release/plus2stop_engine")
  else
    cargo build --manifest-path "$engine/Cargo.toml" --locked --release --target-dir "$target" --target "$triple"
    slices+=("$target/$triple/release/plus2stop_engine")
  fi
done

if [[ ${#slices[@]} -eq 1 ]]; then
  /usr/bin/install -m 755 "${slices[0]}" "$out"
else
  /usr/bin/lipo -create "${slices[@]}" -output "$out"
fi
if [[ "${CODE_SIGNING_ALLOWED:-YES}" != NO ]]; then
  /usr/bin/codesign --force --sign "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$out"
fi
