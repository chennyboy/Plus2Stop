# Plus2Stop desktop interface

Start on Home, browse a shoot in Library, then open a photo with or without its editing controls. The **+2** mark takes you home from any workspace. The previews below show the implemented Flutter interface.

## Window and navigation

On macOS the title bar is blank. AppKit owns the close, minimise and zoom controls at the top left, dragging and full-screen transitions. The app draws its logo in the toolbar below. The windows keep their application name for the Window menu and accessibility tools. On Windows the app draws a separate title and window controls.

The 56-point toolbar keeps the logo aligned with the 60-point navigation rail. Home and Library share the same destinations. Opening a photo replaces those destinations with viewing controls on the left and editing tools on the right. Press **G** to return to the grid. The selection, rating and flag follow the photo.

## Screen previews

These are captures of Flutter content at 1440 × 900. The operating system draws the window frame separately. The sample catalog uses generated photography, illustrative metadata and real edits rendered by the bundled Rust worker.

| [First launch](screenshots/desktop-empty.png) | [Home](screenshots/desktop-home.png) |
| --- | --- |
| ![Choose photos or import a folder](screenshots/desktop-empty.png) | ![Resume an edit or browse recent imports](screenshots/desktop-home.png) |
| [Add photos](screenshots/desktop-import.png) | [Library](screenshots/desktop-library.png) |
| ![Import source choices](screenshots/desktop-import.png) | ![Library collections, filters, selection and ratings](screenshots/desktop-library.png) |
| [Photo view](screenshots/desktop-photo.png) | [Edit](screenshots/desktop-edit.png) |
| ![Photo, rating controls and filmstrip](screenshots/desktop-photo.png) | ![RGB histogram and full-width adjustment tracks](screenshots/desktop-edit.png) |
| [Crop](screenshots/desktop-crop.png) | [Masks](screenshots/desktop-mask.png) |
| ![Crop frame and geometry tools](screenshots/desktop-crop.png) | ![Mask selection and local adjustment tools](screenshots/desktop-mask.png) |
| [Looks](screenshots/desktop-looks.png) | [Before and after](screenshots/desktop-split.png) |
| ![Live look previews](screenshots/desktop-looks.png) | ![Compare the edit with its original](screenshots/desktop-split.png) |
| [Compare photos](screenshots/desktop-compare.png) | [Export](screenshots/desktop-export.png) |
| ![Reference and candidate with linked inspection](screenshots/desktop-compare.png) | ![Filename preview, destination, format and sizing](screenshots/desktop-export.png) |

## How the workspaces behave

- **Home** offers direct file and folder import for an empty catalog. With photos present, Recent shows up to 24 imports or edits. Continue editing opens the latest saved adjustment. A local macOS given name personalises the greeting when available. The welcome area can be collapsed.
- **Library** keeps collections, albums, saved searches and tags alongside a resizable grid. Search, filters and sorting stay above the grid. The selection bar groups ratings, comparison, organisation, thumbnail controls and Edit. The selection outline and check mark distinguish the active image without relying on colour alone.
- **Photo** opens from a recent photo or a double-click in Library. Flags and ratings sit above the filmstrip. **D** opens the inspector. **F6** hides the panels and **Esc** brings them back.
- **Edit** keeps the photograph on a near-black canvas. Light and Color show full-width tracks and right-aligned values. The tool rail switches between Looks, Edit, Crop, Masks, History, Versions and Photo info. Crop cancellation restores the starting geometry and associated mask positions.
- **Review** uses **B** for an original/edit split on one photo and **Q** for two different photos. Compare has a distinct active side, linked zoom, independent ratings and a candidate filmstrip.
- **Delivery** previews output name, size, format and profile. The export queue records progress and per-file outcomes. Catalog care, backup, restore, sidecar review and selective paste use scrollable dialogs with actions kept in reach.

## Accessibility and layout

| Element | Behaviour |
| --- | --- |
| Navigation | Tab and Shift+Tab move focus. Space activates a focused control. Text entry takes precedence over photo shortcuts. |
| Image controls | Lucide icons have tooltips. Rail buttons have 44-point targets and explicit accessible names. Photo descriptions include position, flags and rating. |
| Adjustments | Sliders expose values and increment actions. A numeric field supports precise entry, arrow-key steps and larger steps with Shift. |
| Feedback | Amber marks selections and primary actions. Pale blue distinguishes keyboard focus. Ratings, check marks and active labels convey state alongside colour. |
| Scaling | Compact windows collapse secondary labels. Large text can stack controls or move them into scrollable sections. The minimum window is 940 × 630. |

Body text and button labels use 13 logical pixels, secondary text uses 12, and dialog titles use 18. System text scaling still applies. The smaller type leaves the existing pointer targets and keyboard focus outlines intact.

The shared [theme](../lib/theme.dart) defines the photo surround `#020203`, workspace `#0E0E0F`, panels `#202022`, primary text `#F6F6F6`, secondary text `#C2C2C5`, amber `#F9B955` and keyboard focus `#A5D4FF`.

## Verification on 21 December 2026

The Apple Silicon release built with Xcode. The app and embedded worker passed strict signature verification and the worker rendered and exported a test image. A separately identified copy of the app used a disposable catalog to check the untitled native window, accessibility labels, Continue editing, Library, comparison and delivery. The queue finished a 1536 × 1024 JPEG with zero failures. The native close control ended the test session.

Static analysis reported no issues. The Flutter test engine ran 65 tests across 15 suites, including the 940 × 630 workflow. The Rust release suite passed 17 tests. Two opt-in tests require [external camera and JPEG samples](../engine/README.md#reproduce-the-measurements). Full VoiceOver testing, a real RAW shoot and Windows release verification remain separate checks.

See the [first-session guide](START.md), [architecture notes](ARCHITECTURE.md) and [Mac build instructions](../CONTRIBUTING.md#macos).
