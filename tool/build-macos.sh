#!/bin/bash
# Build and smoke-test the local macOS app. All test files are temporary.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get --enforce-lockfile
flutter build macos --release --no-pub

app="$PWD/build/macos/Build/Products/Release/Plus2Stop.app"
worker="$app/Contents/MacOS/plus2stop_engine"
test -x "$worker"
codesign --verify --strict --deep "$app"

# Exercise a real read, RGBA transfer and export using the bundled helper.
python3 - "$worker" "$PWD/docs/plus2stop.png" <<'PY'
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile

worker, fixture = map(Path, sys.argv[1:])
with tempfile.TemporaryDirectory() as temp:
    destination = Path(temp) / "proof.png"
    digest = hashlib.sha256(fixture.read_bytes()).hexdigest()
    commands = [
        {"op": "render", "size": 64, "recipe": {"exposure": 0.5}},
        {"op": "export", "size": 64, "output": str(destination)},
    ]
    data = "".join(json.dumps(dict(c, path=str(fixture), expected=digest)) + "\n"
                   for c in commands)
    reply = io.BytesIO(subprocess.check_output([worker], input=data.encode(), timeout=60))
    for command in commands:
        header = json.loads(reply.readline())
        if header.get("error") or header.get("width") != 64 or header.get("height") != 64:
            raise SystemExit(f"Worker {command['op']} failed: {header}")
        if command["op"] == "render":
            size = 64 * 64 * 4
            if header.get("bytes") != size or len(reply.read(size)) != size:
                raise SystemExit("Incomplete RGBA preview")
    if reply.read() or not destination.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
        raise SystemExit("Unexpected export response")
PY
echo "Verified $app"
