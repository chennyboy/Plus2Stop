# Plus2Stop 0.6.1 · Windows x64 preview

Extract the whole folder to a writable local drive and open **plus2stop.exe**. Do not move the EXE out of its folder. This is an unsigned local build for evaluation, not a public installer. Keep your existing catalog and original files backed up.

1. Drop a photo or a folder into Library, or press **Ctrl+I**. Import references the files where they are; it doesn't copy them. Folder imports include subfolders. Keep those drives connected. If you move a file, open it in Develop and choose **Locate original**.
2. Use **0–5** to rate, **P** to pick, **X** to reject, **U** to clear. **D** opens Develop. **G** returns to the grid. **?** lists shortcuts.
3. Press **L** to see looks rendered on your photo. Adjust light and color, edit the tone curve and mixer, or use the crop and mask tools. Double-click a slider to reset it. Drag a brush on the image to add strokes. Choose an effect on that mask to see the result.
4. **B** compares with the original, **Tab** hides panels, **H** shows history. Use **Ctrl+Z / Ctrl+Y** to step backward or forward. Create named versions to compare directions without copying the original. Edits save locally without a Save button.
5. **Ctrl+C** copies the global treatment. Use **Ctrl+V** on a selection in Library; individual crops and masks are preserved. **Ctrl+Shift+E** exports the current photo in Develop or the selection in Library. Choose a new JPEG, PNG or 16-bit TIFF. Existing files aren't replaced.

**Last import** shows newly added files from your last batch, even after reopening. A duplicate-only pass leaves it intact. **Ctrl+Z** in Library reverses recent rating and flag changes, including multi-selection; in Develop it undoes adjustments.

**Closing while working:** complete numeric values are saved even if the field still has focus. If importing or exporting, choose **Finish and close** to finish the current file, stop importing and leave remaining deliveries paused. Choose **Keep working** to continue. Reopen the queue and select **Resume** when the correct drives are available. Don't force quit while a file is being written.

## Working with Looks

In Develop press **L**. Collapse Black & White to see the ten groups, or search by name, group or tag. Hover a thumbnail or use arrows to preview. Leave the image or press **Esc** to cancel, **Enter** or click to apply. Stars, Recents and My Looks live in your catalog. **Amount** blends from the underlying edit (0%) to the treatment (100%). Switching looks replaces the treatment; **Remove look** keeps the corrections underneath, including later manual work. **B** compares against the original, not against a previous look.

**Save look** saves the applied treatment and its strength, not the photo's other adjustments. With no treatment, it saves your global controls as a custom treatment. Use Versions for a complete snapshot. To transfer the look alone, **Ctrl+C** on the edited photo, select destinations in Library, **Ctrl+Shift+V**, select only **Look only**, and apply. Don't open treated catalogs or sidecars in older builds: they don't understand this versioned layer.

## Comparing a shoot

- Select two or more photos with Ctrl or Shift, then press **Q**. With a single selection, **Q** compares against the other photos in the current view. The active photo becomes the reference. **← →** cycle the candidate, **S** swaps the pair, and **Tab** changes the active side. Use **Z** or the mouse wheel to inspect focus. **L** unlinks or re-links zoom and pan. Linked views match pixel scale and relative center, not image features.
- Rate or flag either side directly. The comparison set stays fixed while you judge it, even if rating changes a live view. Press **D** to edit the active side (clears filters if necessary), or **Q** / **Esc** to close. Two high-resolution photos require more memory than one.
- **Ctrl+Shift+V** after copying edits lets you choose groups to sync. Multi-photo paste asks automatically. Merge leaves omitted values alone. Reset missing values replaces each selected group, including default values. Lens settings are opt-in. Crop, orientation and masks never transfer.

## Faster culling and precision controls

- Toggle **A** to advance after a single rating or flag. Turn it off to stay on a photo. In Library, combine space-separated filters like `camera:sony ext:arw date:2017-10 -tag:reject`. Also try `folder:travel lens:55mm iso:100` or plain words. Save active filters, album and sort with **+** beside Smart views. Membership updates as you work.
- **C** opens Crop. Set straighten angle, radial distortion, horizontal/vertical perspective and scale. These are manual corrections, not a lens database. They fill the frame before cropping. Correct geometry before painting masks; masks stay relative to the final crop.
- **W** then click a gray midtone for white balance. The engine reads up to 11×11 native pixels before creative edits and warns if it must limit the adjustment. **J** marks near-black opaque output in blue (all channels ≤1) and clipped output in red (any channel 255), not sensor saturation. Warnings do not affect histogram, exports or saved recipes.
- Expand Tone curve and switch between Luma, Red, Green and Blue. Right-click a point to remove it. Detail & effects includes Color noise smoothing and, for sensor files, RAW hue. Raising RAW hue shifts from independent channel compression to a shared highlight gain, retaining ratios in saturated highlights. It cannot recreate missing detail.

## Inspection and portable edits

**Z** or double-click for actual pixels, **F** for Fit. Pan on the photo or the locator; middle-drag works while masking. Hold **\\** in Edit to peek at the original.

**Ctrl+S** reviews portable edits for the current photo. Save a `.plus2stop.json` next to it, then move both together. Open the photo and press **Ctrl+S** again to choose the catalog or sidecar, or to recover from the last `.bak`. The JSON carries the recipe (including masks), stars, flag and tags, not albums, versions or history. It's an explicit snapshot, not automatic sync. The original's entire byte content must match. Corrupt or foreign sidecars are never silently accepted or overwritten. If interrupted during a save, close all windows, back up the files and remove only the adjacent `.plus2stop.json.lock` before trying again.

## Export queue

Choose **sRGB** (default) for sharing, or **Display P3** for color-managed viewers. Each file embeds the chosen ICC profile. The canvas and clipping overlay stay sRGB. Set a custom long edge (blank for original size), JPEG quality, filename suffix, optional sequence numbers and collision policy. Add multiple batches while editing. Open the queue beside the keyboard button to pause after the current file, cancel pending photos, retry errors, or open a finished folder. Export uses the recipe and source path at enqueue time, but reads the file when processing. Keep the original in place and unchanged. Pending work reopens paused. Interrupted files are marked for review, not automatically duplicated. Queue records are stored in history.sqlite; clearing completed records does not delete the outputs.

## Storage and recovery

Press **F8** for Catalog care. Finish importing and pause the queue before backing up. **Back up now** makes a timestamped folder in `Backups` under the catalog home. **Back up to another drive** is safer if this drive fails. Keep the entire folder together, including both databases and the manifest. It includes history, edits, albums and queue, **not your original files or sidecars**. Back those up separately. A backup may contain sensitive filenames and paths. Older versions do not honor the new catalog lock; close them first.

Restore only trusted backups. Restore checks the copies, opens a separate recovered catalog and rebuilds previews. The previous catalog stays in place; F8 → Return to previous catalog switches back without merging. For manual recovery launch `plus2stop.exe --recover`. Check pending deliveries before resuming: they reference the original source and destination paths.

**Check files** rereads every original. Locate accepts a moved file only when the complete SHA-256 matches. Older entries lack fingerprints. Confirm their identity while the authentic file is still available at its original path; if moved, restore the original path first. For pre-0.5 catalogs choose **F8 → Check files** and review each unverified photo. Use **Record identity** only if you recognize the file currently at that path; there is no older fingerprint to check it against. Until confirmed, the app keeps the cached preview but blocks full rendering, portable edits and delivery. Legacy jobs without fingerprints can't be resumed. Check the destination before queuing a new export. Relinking does not move sidecars or retarget old queued jobs.

**Upgrading from LumaForge:** If there is no Plus2Stop folder, the app continues using `%LOCALAPPDATA%\LumaForge` in place. `PLUS2STOP_HOME` overrides `LUMAFORGE_HOME`; both override the default. Existing `.lumaforge.json` snapshots and backups remain usable. If both sidecar names exist, the Plus2Stop file takes precedence. Close the older app before opening Plus2Stop.

Exit the app before backing up your entire catalog directory (normally `%LOCALAPPDATA%\Plus2Stop`), including **library.sqlite** (current edits, flags, ratings and organization), **history.sqlite** (versions, history and looks), and thumbnails. Back up the original photos separately. Restore both databases together. Set `PLUS2STOP_HOME` before launch to isolate an evaluation catalog. Use one window per catalog. This build does not read darktable databases or reproduce XMP edit histories.

## Limits

SDR workflow with sRGB preview. No monitor-specific proofing, HDR output, automatic lens profiles, tethering, panorama stitching or plug-in compatibility. Camera and compression support vary; an embedded thumbnail is not proof that the full sensor file can be developed. Full resolution can take several GiB of RAM. Keep originals for metadata, camera profiles and future editing. The preview and full-resolution export can differ in fine detail. See ENGINE.md in the portable folder for camera tests, measurements and third-party notices. Don't redistribute this local build without reviewing dependency licenses, source and relinking obligations.
