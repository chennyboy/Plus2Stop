# Plus2Stop to-do list

Keep Flutter for the desktop interface and Rust for image processing. Use the measurements below to decide where to change the renderer or the [worker protocol](docs/PROTOCOL.md).

## First — establish image quality and performance baselines

- [ ] **Benchmark RAW development.** Start with the [nine camera samples](engine/README.md#reproduce-the-measurements) and add calibrated color charts, skin tones, high-ISO scenes and bright highlights. Compare with Lightroom, darktable and RawTherapee. Record the settings and separate default rendering differences from measured color error. [#2](https://github.com/chennyboy/Plus2Stop/issues/2)
- [ ] **Compare Rawler and LibRaw.** Test the same files across camera models and compression modes. Record decode failures, time, peak memory and image differences. Document whether to keep Rawler alone or add another decoder. [#3](https://github.com/chennyboy/Plus2Stop/issues/3)
- [ ] **Check the default RAW treatment.** Compare the current +1 EV and highlight compression with a neutral baseline. Check for clipped highlights and hue shifts, then add regression tests for the chosen behavior. [#4](https://github.com/chennyboy/Plus2Stop/issues/4)
- [ ] **Measure interactive latency.** Time slider drags, brush strokes, Look previews and 1:1 pans from input to Flutter frame submission. Separate queue time, Rust processing, pixel transfer and Flutter display work. Report median and p95 for cold and warm runs alongside the [existing measurements](docs/STUDIO.md). [#5](https://github.com/chennyboy/Plus2Stop/issues/5)
- [ ] **Measure memory across workers.** Track peak app and worker memory while comparing large RAW files, generating thumbnails and exporting. Check how much memory is released when returning to Library. [#6](https://github.com/chennyboy/Plus2Stop/issues/6)

## Next — improve the editing experience

- [ ] **Implement monitor-aware color management.** Use the active display profile and verify sRGB and Display P3 previews against a color-managed reference. Test switching monitors and falling back to sRGB when a profile is unavailable. [#7](https://github.com/chennyboy/Plus2Stop/issues/7)
- [ ] **Reduce preview transfer costs if profiling warrants it.** Compare the current binary pipe with shared memory or shared GPU textures. Check latency, memory use and recovery after a worker crash before changing the protocol. [#8](https://github.com/chennyboy/Plus2Stop/issues/8)
- [ ] **Accelerate expensive image operations if profiling warrants it.** Prototype GPU processing for the slowest measured operation, such as denoising or local adjustments. Compare output and timings against Rust’s CPU path and retain a CPU fallback. [#9](https://github.com/chennyboy/Plus2Stop/issues/9)
- [ ] **Evaluate automatic lens corrections.** Test lens identification and correction profiles for distortion and vignetting. Preserve manual controls for lenses without a matching profile. [#10](https://github.com/chennyboy/Plus2Stop/issues/10)

## Documentation and distribution

- [x] **Document the architecture decision.** [Architecture and libraries](docs/ARCHITECTURE.md) covers Flutter, Rust, worker processes, Rawler and Plus2Stop's own processing.
- [ ] **Review licensing before distribution.** Choose a project license and check third-party notices, including Rawler’s LGPL-2.1 terms. Document how the distributed worker will meet applicable source and relinking requirements. [#11](https://github.com/chennyboy/Plus2Stop/issues/11)

## Desktop redesign and macOS support

- [x] **Design and implement the desktop workspaces.** [Screen plans and Flutter previews](docs/DESIGN.md) cover Home, Library, photo viewing, editing, comparison and delivery. Added Lucide controls, keyboard focus indicators and collapsible panels.
- [x] **Add the macOS target.** Supply the Flutter runner, Xcode worker build phase, platform paths, Finder actions, Command shortcuts and trackpad gestures.
- [x] **Verify the Apple Silicon release.** Built with the locked packages, checked app startup, signatures, render and export, and passed all three native workflow tests.
- [x] **Verify the redesigned Mac window.** Checked the untitled native bar, resumed editing from Home and confirmed a JPEG export through the queue in a separate sample catalog.
- [ ] **Exercise the Mac desktop workflow on a real shoot.** Use a disposable catalog to check Finder drag and drop, RAW edits, comparison, export, backup and recovery, and quitting while a job is running. [#12](https://github.com/chennyboy/Plus2Stop/issues/12)
- [ ] **Refresh Windows visual QA.** Recalibrate the 0.6.1 position and color tests in `tool/capture.ps1` against the new controls. Repeat the packaged workflow and timings. [#13](https://github.com/chennyboy/Plus2Stop/issues/13)
