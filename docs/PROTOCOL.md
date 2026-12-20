# Engine contract v1

The Flutter [client](../lib/engine.dart) starts `plus2stop_engine` on macOS or `plus2stop_engine.exe` on Windows as a local child process. There is no listener or remote API. Interactive preview, thumbnails and exports can use separate workers. Keep the worker alive between requests to reuse caches. Close stdin for orderly shutdown and drain stderr independently.

## Framing

Send one UTF-8 JSON object per line (up to 1 MiB including the newline). Read one UTF-8 JSON header line, then exactly `bytes` bytes of binary data, or zero if the field is absent. There is no delimiter after the binary payload. Responses are in request order. Reserve stdout for the protocol. A failed operation returns an `error` string instead of image data; malformed input must not corrupt the next frame.

All operations take an absolute `path`. Paths may contain non-ASCII characters. Use `fingerprint: true` to request a full-file `sha256` and `expected` to guard subsequent reads against a changed source. The [worker](../engine/src/main.rs) verifies originals without modifying them. See [image behavior](../engine/README.md#image-behavior) for cache, profile and memory limits.

## Operations

| `op` | Request fields beyond `path` | Successful response |
| --- | --- | --- |
| `identify` | Optional `expected` | `sha256`, no body |
| `thumb` | `size` (default 384), optional `recipe` | Original oriented `width` and `height`, optional camera metadata, JPEG body. Omitting the recipe allows an embedded preview; `{}` forces development. |
| `render` | `size`, `recipe`, optional `region` and `warnings` | Output `width`, `height`, RGB histogram (256 bins each) and tightly packed premultiplied RGBA8 sRGB pixels |
| `proof` | Required `expected`, `size` from 1 to 320, `recipe` | RGBA8 preview with its own geometry cache for the Looks browser |
| `neutral` | Normalized `point: [x, y]` and `recipe` | `temperature`, `tint`, `limited` and valid sample `count` from a native patch before creative edits |
| `export` | Absolute `output`, `size`, `recipe`, optional JPEG `quality` (default 94) and `profile` (`srgb` or `p3`) | Output dimensions, no body. Extension selects JPEG, PNG or 16-bit TIFF. Never replace an existing file. |

For render and export, `size` bounds the long edge without upscaling; zero means full size. For example, send these as separate lines, consuming each response before reading the next header:

```jsonl
{"op":"identify","path":"C:/fixtures/photo.ARW"}
{"op":"render","path":"C:/fixtures/photo.ARW","size":1600,"recipe":{"exposure":0.5}}
{"op":"export","path":"C:/fixtures/photo.ARW","output":"C:/fixtures/print.tif","size":0,"profile":"p3","recipe":{"exposure":0.5}}
```

## Recipes

Missing adjustments use defaults. The authoritative fields and validation are in [develop.rs](../engine/src/develop.rs). Use the [worker tests](../engine/tests/worker.rs) for executable examples.

- Exposure is in EV (−5 to +5). Contrast, highlights, shadows, whites, blacks, temperature, tint, vibrance, saturation, clarity and vignette range from −100 to 100. Sharpen, denoise and grain use 0–100.
- `turns` counts clockwise quarter turns, `flip` is horizontal before rotation, and `crop` is `[left, top, right, bottom]` normalized after orientation. The default crop is `[0, 0, 1, 1]`.
- `curve`, `red`, `green` and `blue` contain sorted `[x, y]` points in the unit square. `hue`, `sat` and `lum` each have eight adjustments in red, orange, yellow, green, aqua, blue, violet, magenta order.
- `masks` contains radial, linear or brush masks with normalized geometry, feather, inversion and local corrections. Brush `points` and `breaks` describe separate strokes. Coordinates follow the final crop.
- `look` is one creative snapshot: `id`, `name`, `version` (1), `amount` (0–100) and `settings`. A neutral print uses three nonnegative `mono` weights totaling 100 inside `settings`. A Look must not contain another Look, a crop or masks.
