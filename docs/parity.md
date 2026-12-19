# Appaint parity report

How closely Appaint matches Windows 11 Paint, what differs on purpose, and what is missing.
The reference is Paint as described in [research.md](research.md) (version 11.25xx, 2023–2026,
with layers, transparency and dark mode).

## How this was checked

- **Automated, in the running app**: 15 XCUITest flows drive the real app with the mouse and
  keyboard: launch layout, colors, drawing, fill, layers, undo and redo, save, close and reopen
  with a golden-image comparison of the saved PNG, zoom, rulers, status bar, rotate, crop,
  Resize and Skew, canvas resize handles, text formatting, eraser strength, Edit Colors,
  pasteboard, Export, Print, Settings, About, and Remove Background.
- **Automated, in the engine**: 141 unit, golden-image and performance tests for `AppaintCore`,
  with 96.3% line coverage (88.3% of regions, 92.8% of functions).
- **Visual**: light and dark screenshots ([light](screenshots/appaint-light.png),
  [dark](screenshots/appaint-dark.png)) compared with the layout, groups, captions and palette
  documented in research.md. No Windows machine was available, so there was no pixel-level
  side-by-side with real Paint screenshots. That comparison relied on the published sources
  listed in research.md.

## Requirements checklist

✅ done and verified in the running app or by tests · ⚠️ done with a documented difference ·
❌ missing

| Area | Status | Notes |
|------|--------|-------|
| Window layout: title bar with Save/Undo/Redo, captioned toolbar groups, centered canvas, layers panel, status bar | ✅ | Same group order: Selection, Image, Tools, (Text or Eraser when active), Brushes, Shapes, Size, Colors, Layers |
| New canvas 1152 × 648 white; default size in Settings | ✅ | |
| Open, Save, Save As: PNG, JPEG, BMP, GIF, TIFF, HEIC | ✅ | Round trips are byte-exact for PNG, TIFF, BMP and GIF; JPEG and HEIC are within compression error |
| Export with format and JPEG quality; Import to Canvas | ✅ | |
| Print | ✅ | The macOS print panel includes the preview, so there is no separate Print Preview |
| Unsaved-changes handling | ⚠️ | macOS document model, see [Documents](#documents) |
| Canvas resize handles, Image Properties, Resize and Skew | ✅ | |
| Rotate 90° left and right, 180°, flip H/V, crop to selection | ✅ | Apply to the selection when there is one, as in Paint |
| Rectangle and free-form selection, select all, invert, delete, move, nudge, resize handles, transparent selection | ✅ | |
| Duplicate while dragging a selection | ⚠️ | ⌥-drag instead of Ctrl-drag (macOS convention) |
| Cut, copy, paste, Copy Visible Layers via the system pasteboard | ✅ | Paste grows the canvas when the image is larger, as in Paint |
| Pencil, fill, text, eraser, color picker, magnifier | ✅ | |
| 9 brushes, antialiased, pressure-aware | ✅ | Each has a golden image; tablet pressure is read from NSEvent, trackpad force is opt-in in Settings |
| 23 shapes, editable until committed, 7 outline and 7 fill styles, Shift constrain, rotation | ✅ | Each shape and style has a golden image |
| Size presets 1/3/5/8 and 1–248 slider with preview | ✅ | |
| Color 1 and 2, palette, 10 custom slots, Edit Colors, color picker | ✅ | Control-click also selects color 2 |
| Layers: add, delete, duplicate, reorder, rename, hide, opacity, merge down, flatten | ✅ | |
| Zoom (slider, buttons, presets, keyboard, pinch, ⌘-scroll), fit, actual size | ✅ | Range 12.5%–1600%, wider than Paint's 800% |
| Rulers, gridlines, status bar toggle, full screen | ✅ | Full screen is the system's (green button or ⌃⌘F) |
| Status bar: cursor, selection size, canvas size, file size, zoom | ✅ | |
| Undo and redo for everything, memory-bounded | ✅ | 1 GiB by default, adjustable in Settings; the oldest steps are dropped first |
| Drag and drop images | ⚠️ | Dropping on the canvas pastes. Dropping on the Dock icon opens a document. Not covered by UI tests, because XCUITest can't drag files in from Finder |
| Light and dark mode, theme override | ✅ | |
| Menu bar with macOS shortcuts, About panel, Settings window | ✅ | |
| Accessibility labels, VoiceOver | ✅ | Every toolbar control, the canvas (size and layers), rulers, status bar readings and layer rows have labels |
| App Sandbox, hardened runtime, ad hoc signing | ✅ | Verified with `codesign` in the release script |
| Universal binary | ✅ | arm64 and x86_64 |
| Remove Background (Vision subject lift) | ✅ | On device; macOS 14 or later |
| Adjustable eraser strength (Paint 2026) | ✅ | |
| Layered project format (Paint's `.paint`, 2025) | ❌ | See [Missing](#missing) |
| Canvas background tile (Ctrl+Shift+B / Ctrl+Shift+H, 2024) | ❌ | See [Missing](#missing) |
| Set as desktop background, thumbnail window | ❌ | See [Missing](#missing) |
| Cocreator, Image Creator, generative fill and erase, sticker generator, sign-in, phone import | — | Excluded by the project's scope |

## Deliberate differences

### Platform conventions

macOS shortcuts replace Windows ones where the two conflict (full table in
[research.md §3](research.md#3-where-macos-conventions-win)):

- ⌘ instead of Ctrl; ⇧⌘Z redo (⌘Y also works); ⇧⌘S Save As.
- ⌘E Image Properties as in Paint, but Resize and Skew is ⇧⌘R, because ⌘W must close the window.
- Brush size is [ and ], because ⌘+ and ⌘− zoom on macOS.
- Gridlines are ⌘' (Keynote and Pages use it for guides; ⌘G is Find Next).
- ⌥-drag duplicates a selection (Finder and Keynote convention) instead of Ctrl-drag.
- Control-click paints with color 2 for trackpads without a secondary click.
- Single-key tool shortcuts (P, B, T, E, I, Z, S, X) are the same as Paint's.

### Documents

Appaint uses the standard macOS document model, like Preview and TextEdit:

- The title bar shows "Edited" instead of an asterisk. Rename, Move To and Revert To are in the
  title menu.
- Closing a never-saved document asks whether to keep or delete it, instead of Paint's "Save
  changes to Untitled?" dialog.
- Saved documents are autosaved in place, and earlier versions are available from File > Revert
  To. Paint keeps no versions.

### Editing behavior

Where Paint's behavior is ambiguous or differs between builds, Appaint follows the current
build:

- The eraser always erases to transparency, on every layer, as Paint has since layers arrived in
  2023. Older Paint versions painted color 2 instead.
- Moving a selection leaves a transparent hole. With Transparent selection on, pixels in color 2
  are left behind instead of being carried along.
- Growing the canvas fills the new area of the bottom layer with color 2. Other layers stay
  transparent.
- Esc commits the floating selection or shape and deselects. While a marquee or lasso is still
  being dragged, Esc cancels it.
- The curve commits after its second bend. The polygon commits on a double-click or a click on
  its first point.
- The color picker returns to the previous tool after picking, as in Paint.
- At 100% zoom one image pixel is one point, so it covers 2 × 2 physical pixels on a Retina
  display. The canvas stays sharp (nearest-neighbor) from 100% up.
- Zoom goes up to 1600%, past Paint's 800%.

### Assets

The icons are SF Symbols plus original vector previews. The app icon is original. The default
text font is Helvetica Neue, because Paint's Segoe UI belongs to Microsoft. The layout,
behavior and feel follow Paint; no assets are copied.

## Missing

| Feature | Why | Alternative |
|---------|-----|-------------|
| Layered project file (Paint's `.paint`) | It's a proprietary, undocumented format, and the brief asked for standard image formats. A custom format would need its own versioning and migration story | Keep layers while working; saving flattens. TIFF could hold layers in a future version |
| Canvas background tile and its shortcuts | Added to Paint in 2024 and found late; not yet implemented | Put a fill on the bottom layer, or hide it to work on transparency |
| Set as desktop background | Changing the desktop picture from the App Sandbox needs extra entitlements and still wouldn't work for every display and Space setup | Save the image, then choose it in System Settings > Wallpaper |
| Thumbnail window (View > Thumbnail) | Rarely used; the layers panel thumbnails cover most of its use | Zoom to fit (⌘9) |
| Collapsing toolbar groups into menus on narrow windows | Paint collapses groups; Appaint's toolbar scrolls horizontally instead | Widen the window, or use the Tools and Image menus |

## Performance

Measured on an M2 Pro in an optimized build (`swift test -c release`), on a 4000 × 3000 canvas
with five layers that all have content:

| Budget | Target | Measured |
|--------|--------|----------|
| Painting: one pointer event (stroke plus recomposite of the dirty area) | under 16.7 ms (60 fps) | 0.7–1.3 ms, depending on the brush |
| Flood fill of the whole canvas | under 300 ms | 32 ms |
| Undo of a full-canvas fill | no hitch | 12 ms |
| Full recomposite of five layers | — | 10 ms |
| PNG encode | — | 74 ms |

Screen updates are coalesced to the display refresh with `CADisplayLink`, and only dirty
256 × 256 tiles are re-uploaded. Frame timing of the full app was not profiled with Instruments.
The engine numbers above leave a wide margin within each frame.

## Known risks

- Golden images depend on Core Graphics antialiasing. The comparisons allow small differences
  (8 levels per channel on 0.2% of pixels for engine goldens), and the goldens pass on both
  macOS 15 (CI) and the development Mac. A future macOS that changes rasterization may require
  re-recording them.
- UI tests need macOS automation permission and drive the real mouse, so they can't run while
  someone is using the machine.
