# Appaint research notes

This document records what modern Windows 11 Paint (the 2023+ version with layers,
transparency, dark mode and the compact toolbar) looks like and how it behaves, where macOS
conventions should override it, and how to build a layered bitmap editor on macOS.

Confidence markers used below:

- **[S]**: stated in a cited source.
- **[C]**: carried over from classic Paint (Windows 7–10) and visible in Windows 11 screenshots,
  but not spelled out in a text source I could read. Treated as correct unless contradicted.
- **[D]**: a decision made for Appaint where sources are silent. Each one picks the behavior of
  the real app as closely as I could determine it.

## 1. Sources

| # | Source | Used for |
|---|--------|----------|
| 1 | [Windows Insider blog, 2021-09-28: Redesigned Paint app for Windows 11](https://blogs.windows.com/windows-insider/2021/09/28/redesigned-paint-app-for-windows-11-begins-rolling-out-to-windows-insiders/) | Redesign: rounded corners, Mica, drop-down menus for brushes, stroke size, flip/rotate; new text toolbar |
| 2 | [Windows Insider blog, 2023-08-17: Small update with UI changes](https://blogs.windows.com/windows-insider/2023/08/17/small-update-for-the-paint-app-for-windows-11-rolling-out-with-ui-changes/) | Centered canvas, dark mode |
| 3 | [Windows Insider blog, 2023-09-18: Layers and transparency](https://blogs.windows.com/windows-insider/2023/09/18/paint-app-update-adding-support-for-layers-and-transparency-begins-rolling-out-to-windows-insiders/) | Layers panel, checkerboard, eraser erases to transparent, transparent PNG |
| 4 | [Windows Insider blog, 2024-03-13: Paint update](https://blogs.windows.com/windows-insider/2024/03/13/paint-update-begins-rolling-out-to-windows-insiders/) | Size slider for pencil/brushes/eraser, Background tile, Ctrl+Shift+B/H/C |
| 5 | [Windows Insider release notes: Paint](https://learn.microsoft.com/en-us/windows-insider/release-notes/apps/paint) | 2026 changes (eraser transparency, classic selection behavior restored, tools at canvas edges) |
| 6 | [XDA Developers: Windows 11 Paint deep dive](https://www.xda-developers.com/windows-11-paint/) (updated 2024-05-29) | Window layout, toolbar sections, layers strip, zoom controls, text toolbar |
| 7 | [ghacks, 2023-06-02: Paint with dark mode and zoom controls](https://www.ghacks.net/2023/06/02/microsoft-rolls-out-paint-app-for-windows-11-insiders-with-dark-mode-and-zoom-controls/) | Zoom drop-down 12.5%–800%, fit to window |
| 8 | [magpie.bearblog.dev: Keyboard shortcuts for Windows 11 MS Paint](https://magpie.bearblog.dev/keyboard-shortcuts-for-windows-11-ms-paint/) | Single-key tool shortcuts (P, E, B, I, T, Z, S), Ctrl+E, Ctrl+W, Ctrl+R |
| 9 | [TutorialTactic: MS Paint shortcut keys (updated 2026-06-12)](https://tutorialtactic.com/blog/paint-shortcut-keys/) | Full shortcut list verified against Windows 11 Paint |
| 10 | [The Windows Club: Reset Microsoft Paint](https://www.thewindowsclub.com/reset-microsoft-paint) (search snippet; page refuses automated fetches) | Default canvas 1152×648 white, stored in BMPWidth/BMPHeight |
| 11 | [Microsoft Q&A, 2026-02: canvas snapping to 1152×648](https://learn.microsoft.com/en-us/answers/a/12583870) | Confirms 1152×648 default |
| 12 | [WindowsLoop: Increase brush size in Paint](https://windowsloop.com/increase-brush-size-in-paint/) | Size slider 1–248 px, default 8 px |
| 13 | [Neowin: Better layers, brushes and more](https://www.neowin.net/news/better-layers-brushes-and-more-are-a-part-of-the-new-windows-11-paint-update/) | Layer operations |
| 14 | [Microsoft Support: Keyboard shortcuts in apps](https://support.microsoft.com/en-ie/help/17317) | Read; the current revision no longer has a Paint section |

The official keyboard-shortcut article (14) was read in full and no longer lists Paint, so the
shortcut table relies on sources 4, 8 and 9.

## 2. Windows 11 Paint, precisely

### 2.1 Window layout (top to bottom)

1. **Title bar + menu row.** A single slim row holds the menus **File**, **Edit**, **View**, plus
   quick buttons **Save**, **Undo**, **Redo** [S6]. (Sign-in and AI buttons sit at the right; out
   of scope.)
2. **Toolbar** (one row, groups separated by thin dividers, each group captioned underneath in
   small grey text) [S1, S6]. Left to right:
   - **Selection**: a large Select button with a drop-down: Rectangle, Free-form, Select all,
     Invert selection, Delete, Transparent selection [S6, C].
   - **Image**: Crop, Resize and skew, Rotate (drop-down: Rotate right 90°, Rotate left 90°,
     Rotate 180°, Flip vertical, Flip horizontal), plus Remove background (AI) [S6].
   - **Tools**: a 3×2 grid: Pencil, Fill, Text / Eraser, Color picker, Magnifier [S6, C].
   - **Brushes**: a large button showing the current brush, with a drop-down list that shows each
     brush's name and a sample stroke [S1, S6].
   - **Shapes**: a scrollable gallery of shapes, with **Outline** and **Fill** drop-downs beside it
     [S6].
   - **Size**: a drop-down of stroke widths labeled in pixels (1px, 3px, 5px, 8px) [S1, C]. Since
     2024 a vertical **size slider** also appears on the left of the canvas for pencil, brushes and
     eraser, previewing the size on canvas [S4].
   - **Colors**: two stacked circles (primary on top, secondary below), the palette of round
     swatches (two rows of standard colors and one row of custom slots), and an **Edit colors**
     button (rainbow wheel) [S6, C].
   - **Layers**: a button at the far right that toggles the Layers panel [S3, S6].
3. **Canvas area**: a neutral grey (light) or dark grey (dark mode) workspace with the canvas
   **centered** [S2, S6]; the canvas has drag handles on its right edge, bottom edge and bottom-
   right corner. Optional rulers along the top and left edges; optional gridlines.
4. **Layers panel**: a vertical strip on the right side with layer thumbnails; top of the strip is
   the topmost layer; **+** button adds a layer; right-click offers Duplicate, Merge down, Delete,
   Hide [S3, S6]. Since 2024 a **Background** tile at the bottom sets the canvas background color
   (Ctrl+Shift+B) and can be hidden (Ctrl+Shift+H) [S4].
5. **Status bar** (bottom): cursor position (px), selection size (px), canvas size (px), file size
   on disk, and on the right the zoom controls: zoom-level drop-down (12.5%–800%), zoom out button,
   a smooth slider, zoom in button, and a "fit to window" button [S6, S7, C].

### 2.2 Menus

- **File**: New, Open, Import to canvas (From a file), Recent, Save, Save as (PNG, JPEG, BMP, GIF,
  Other formats), Print (Print, Page setup, Print preview), Set as desktop background, Image
  properties, About Paint, Exit [S6, C].
- **Edit**: Undo, Redo, Cut, Copy, Copy visible layers (Ctrl+Shift+C), Paste, Select all, Invert
  selection, Delete [S4, S6, C].
- **View**: Zoom in, Zoom out, Fit to window, Actual size (100%), Rulers, Gridlines, Status bar,
  Full screen, Thumbnail [C].

### 2.3 Tools and behaviors

| Tool | Behavior | Confidence |
|------|----------|-----------|
| Pencil | Hard, aliased freehand line in primary (left button) or secondary (right button) color; width from Size | C |
| Fill | Classic exact-match flood fill of the contiguous region on the current layer with primary/secondary color; antialiased fringes are left untouched (no tolerance) | C |
| Text | Drag a box; a text toolbar appears with font, size, bold, italic, underline, strikethrough, alignment, and transparent/opaque background; text stays editable until you click outside | S6, C |
| Eraser | Erases to **transparent** ("truly erases the content instead of painting the area white"), revealing layers underneath; sizes from the slider; since 2026 adjustable eraser transparency | S3, S5 |
| Color picker | Click to set primary (left) or secondary (right) color from the canvas; reverts to the previous tool | C, S8 |
| Magnifier | Left click zooms in, right click zooms out | C |
| Selection | Rectangle or Free-form; drag to move; Ctrl+drag duplicates; arrow keys nudge 1 px; Esc cancels; Delete clears; handles resize; transparent selection drops the secondary color; selection outline hides while moving (2026 "classic selection behavior restored") | S5, S9, C |

**Brushes** (9) [C, matches the mission list]: Brush, Calligraphy brush, Calligraphy pen,
Airbrush, Oil brush, Crayon, Marker, Natural pencil, Watercolor brush.

**Shapes gallery** (23) [C]: Line, Curve, Oval, Rectangle, Rounded rectangle, Polygon, Triangle,
Right triangle, Diamond, Pentagon, Hexagon, Right arrow, Left arrow, Up arrow, Down arrow,
Four-point star, Five-point star, Six-point star, Rounded rectangular callout, Oval callout,
Cloud callout, Heart, Lightning.

- Outline: No outline, Solid color, Crayon, Marker, Oil, Natural pencil, Watercolor [C].
- Fill: No fill, Solid color, Crayon, Marker, Oil, Natural pencil, Watercolor [C]. Fill uses the
  secondary color, outline the primary [S6: "the bottom color is what you'll see in the fill
  color"].
- A drawn shape keeps a dashed bounding box with handles; it can be moved and resized (and in
  current builds rotated) until you click away or change tool [C].
- Shift constrains: square/circle/regular shape, lines at 45° increments [S9].
- Curve: drag a line, then click-drag up to two times to bend it [C].
- Polygon: drag the first edge, click to add vertices, double-click (or click the start point) to
  close [C].

### 2.4 Defaults

| Item | Value | Confidence |
|------|-------|-----------|
| New canvas | 1152 × 648 px, white | S10, S11 |
| Primary / secondary color | Black / White | C |
| Size presets | 1, 3, 5, 8 px | C, S1 |
| Default brush size | 8 px on the slider (presets start at 3 px for brushes in older builds) | S12 |
| Size slider range | 1–248 px | S12 |
| Zoom presets | 12.5%, 25%, 50%, 100%, 200%, 300%, 400%, 500%, 600%, 700%, 800% | S7 |
| Max zoom | 800% | S7 |
| Default zoom | Fit, capped at 100% | C |

**Standard palette** (20 colors, two rows) [C, unchanged since Windows 7 Paint]:

| Row 1 | Hex | Row 2 | Hex |
|------|-----|------|-----|
| Black | `#000000` | White | `#FFFFFF` |
| Gray-50% | `#7F7F7F` | Gray-25% | `#C3C3C3` |
| Dark red | `#880015` | Brown | `#B97A57` |
| Red | `#ED1C24` | Rose | `#FFAEC9` |
| Orange | `#FF7F27` | Gold | `#FFC90E` |
| Yellow | `#FFF200` | Light yellow | `#EFE4B0` |
| Green | `#22B14C` | Lime | `#B5E61D` |
| Turquoise | `#00A2E8` | Light turquoise | `#99D9EA` |
| Indigo | `#3F48CC` | Blue-gray | `#7092BE` |
| Purple | `#A349A4` | Lavender | `#C8BFE7` |

A third row holds 10 custom color slots, filled from left to right by Edit colors [C].

### 2.5 Dialogs

- **Image properties** (Ctrl+E): last saved, size on disk, resolution (DPI); units (Inches,
  Centimeters, Pixels); width and height; Default button [C, S8].
- **Resize and skew** (Ctrl+W): Resize by Percentage or Pixels, Horizontal and Vertical,
  Maintain aspect ratio; Skew (degrees) Horizontal and Vertical (−89…89) [C, S8].
- **Edit colors**: hue/saturation field, brightness slider, RGB/HSV fields and hex entry,
  "Add to custom colors" [C].

### 2.6 Keyboard shortcuts (Windows)

Sources: [S4, S8, S9].

| Action | Windows |
|--------|---------|
| New / Open / Save / Save as | Ctrl+N / Ctrl+O / Ctrl+S / F12 |
| Print | Ctrl+P |
| Undo / Redo | Ctrl+Z / Ctrl+Y |
| Cut / Copy / Paste / Select all | Ctrl+X / Ctrl+C / Ctrl+V / Ctrl+A |
| Copy visible layers | Ctrl+Shift+C |
| Delete selection / Cancel | Delete / Esc |
| Nudge selection | Arrow keys |
| Duplicate selection while dragging | Ctrl+drag |
| Image properties / Resize and skew | Ctrl+E / Ctrl+W |
| Zoom in / out | Ctrl+PgUp / Ctrl+PgDn, Ctrl+scroll |
| Rulers / Gridlines / Full screen | Ctrl+R / Ctrl+G / F11 |
| Size +1 / −1 | Ctrl+"+" / Ctrl+"−" |
| Bold / Italic / Underline (Text) | Ctrl+B / Ctrl+I / Ctrl+U |
| Background color / Hide background | Ctrl+Shift+B / Ctrl+Shift+H |
| Tools | P pencil, E eraser, B fill, I color picker, T text, Z zoom, S select (toggles rect/free-form) |

## 3. Where macOS conventions win

Rule: keep Paint's visual layout and tool behavior, but follow macOS conventions for system
integration.

| Topic | Windows Paint | Appaint |
|-------|---------------|---------|
| Modifier | Ctrl | ⌘ (Command) |
| Redo | Ctrl+Y | ⇧⌘Z (⌘Y also accepted as an alternate) |
| Save as | F12 | ⇧⌘S |
| Duplicate-drag | Ctrl+drag | ⌥-drag (Finder/Keynote convention) |
| Secondary color painting | Right mouse button | Right button **or** Control-click (no right button on many trackpads; two-finger click is right click) |
| Zoom in/out | Ctrl+PgUp/PgDn, Ctrl+scroll | ⌘+ / ⌘−, ⌘0 actual size, ⌘9 fit, ⌘-scroll, trackpad pinch |
| Brush size ±1 | Ctrl+"+"/"−" | ] / [ (because ⌘+/⌘− are zoom on macOS) |
| Rulers / Gridlines | Ctrl+R / Ctrl+G | ⌘R / ⌘' (Keynote/Pages use ⌘' for guides; ⌘G is Find Next) |
| Full screen | F11 | ⌃⌘F, green button |
| Image properties / Resize and skew | Ctrl+E / Ctrl+W | ⌘E / ⇧⌘R (⌘W must close the window on macOS) |
| App menu | File > About, Exit | Appaint menu: About, Settings… (⌘,), Hide, Quit (⌘Q) |
| Open/save | Custom pickers | Native NSOpenPanel / NSSavePanel; standard document title bar with dirty dot, proxy icon, Rename/Move To, Revert To |
| Windows | One window per instance | One window per document, native tabs, Window menu |
| Recent files | File > Recent | File > Open Recent (system-managed) |
| Help | F1 | Help menu with search |
| Single-key tool shortcuts | P, E, B, I, T, Z, S | Kept (they don't conflict with macOS) |

## 4. macOS architecture survey

### 4.1 Pixel storage and data model

| Option | Pros | Cons |
|--------|------|------|
| `CGContext` bitmap per layer, RGBA8 premultiplied sRGB | Core Graphics can draw antialiased paths, text and images straight into it; direct pointer access for custom algorithms; cheap `makeImage` | CPU rendering; must manage memory carefully |
| `CIImage` pipeline | Lazy, GPU | Mutation-heavy painting fights the immutable model; hard to unit test byte-exactly |
| Metal textures per layer | Fastest compositing and brushes | Much more code (shaders, readback for tools such as fill and picker, undo); harder to test |

**Recommendation:** one premultiplied RGBA8 sRGB buffer per layer, owned by a small `Bitmap`
class that also exposes a `CGContext` over the same memory. Tools draw with Core Graphics
(antialiased stamps, shapes, text) or write pixels directly (pencil, fill). A 4000×3000 layer is
48 MB, so 5 layers plus composite and scratch buffers stay under 400 MB.

### 4.2 Compositing and display

- Keep a **composite buffer** updated **only in dirty rectangles**: source-over with layer
  opacity, written as tight integer loops on `UInt32` pixels, parallelized over rows with
  `DispatchQueue.concurrentPerform` for large rectangles.
- Display the composite as a grid of **256×256 `CALayer` tiles** whose `contents` are small
  `CGImage`s. Only tiles touched by a dirty rectangle are re-uploaded, so a brush dab costs a few
  hundred KB of copying, independent of canvas size. Zoom just changes tile frames; the GPU
  scales them with `magnificationFilter = .nearest` for crisp pixels above 100% and trilinear
  filtering below.
- Draw the checkerboard, pixel grid, marching ants and handles in screen space in overlay layers
  so they stay sharp at any zoom.

Alternatives: drawing one big `CGImage` in `draw(_:)` re-copies the whole composite on every
change (48 MB per frame on a 4000×3000 canvas); a Metal view is faster but costs far more code.
Tiles hit the 60 fps budget with plain Core Animation.

### 4.3 Undo and redo

- Command pattern: each operation is a `HistoryCommand` that can `undo` and `redo`.
- Pixel edits store a **patch**: the rectangle the operation touched plus the old pixels. Undo
  swaps the stored pixels with the buffer's, and the same swap is redo, so apply-then-undo is
  byte-identical by construction.
- Structural edits (add/delete/reorder/merge layers, resize canvas, rotate) store the layers they
  replace.
- History is **bounded by memory** (default 1 GB) rather than step count; the oldest entries are
  dropped first.
- Bridge to `UndoManager` so the window's dirty dot, Edit menu titles and "Revert" behave
  natively.

### 4.4 Flood fill

- **Scanline fill with an explicit stack** (Smith 1979, Heckbert's "seed fill"): for each popped
  seed, extend left and right along the row, fill the span, and push seeds for runs in the rows
  above and below. Visits each pixel O(1) times and needs no recursion. Expected well under 100 ms
  for 12 M pixels in optimized Swift with unsafe pointers.
- Exact color match (Paint semantics). Comparing whole `UInt32` premultiplied pixels makes "match"
  a single integer compare. Antialiased edge pixels differ from the seed color, so they are left
  alone, which is what Paint does.
- Alternatives: queue-based 4-way fill (simpler, 3–4× slower); tolerance-based fill
  (Photoshop/Paint.NET) is not what Paint does.

### 4.5 Brush stamping

- Interpolate input points at a spacing of ~15–25% of the brush diameter, and stamp an
  antialiased dab (circle, ellipse, nib, textured or soft) at each step. Carry over the remaining
  distance between events so spacing stays even.
- Paint each stroke into a **scratch buffer** and composite `backup ⊕ scratch × opacity` into the
  layer in the dirty rect on each event. This stops translucent brushes (marker, watercolor) from
  darkening where a single stroke overlaps itself, and makes the whole stroke one undo patch.
- Textures (crayon, natural pencil) use a deterministic noise field indexed by canvas
  coordinates, so grain stays still under the brush.
- Airbrush emits random dots on a timer while the button is held, like Paint.

### 4.6 Pressure input

- `NSEvent.pressure` is valid for tablet events (`subtype == .tabletPoint`), for Apple Pencil
  through Sidecar, and for Force Touch trackpads (`pressureChange(with:)`, stage 1 = 0…1).
- Mouse clicks report 1.0, so pressure only scales size/opacity when the event comes from a
  tablet. Trackpad force is opt-in in Settings, because light clicks would otherwise produce
  hair-thin strokes.

### 4.7 Zoom, scrolling and rendering

- `NSScrollView` with a custom document view sized to `canvas × zoom + margin`, and a centering
  `NSClipView` subclass, so the canvas is centered when smaller than the viewport (as in Paint).
- Pinch (`magnify(with:)`) and ⌘-scroll zoom around the cursor; smooth zoom slider; preset steps.
- 1 image pixel = 1 point at 100% (macOS convention: Preview and Pixelmator do the same on
  Retina displays).

### 4.8 App shell

| Option | Notes |
|--------|-------|
| SwiftUI `DocumentGroup` + `ReferenceFileDocument` | Native document lifecycle (title bar, dirty dot, tabs, recent files, Save As/Duplicate, autosave), menus with `.commands`, SwiftUI chrome. Undo must be bridged to the window's `UndoManager`. |
| AppKit `NSDocument` + hosted SwiftUI | Most control, but menus and chrome would be AppKit, which goes against the SwiftUI-for-chrome requirement. |

**Recommendation:** SwiftUI `DocumentGroup` for the shell, SwiftUI for toolbar/panels/dialogs,
an `NSViewRepresentable` AppKit canvas, and `AppaintCore` with no UI imports (Foundation,
Core Graphics, Core Text, ImageIO only).

### 4.9 Trade-offs accepted

- CPU compositing instead of Metal: simpler and testable; the dirty-rect + tile design keeps it
  inside the 60 fps budget.
- The exact Windows look of icons and fonts is intentionally not copied (legal); SF Symbols and
  original vector icons are used.
- Formats: ImageIO covers PNG, JPEG, BMP, GIF, TIFF and HEIC for reading and writing. HEIC
  writing needs hardware support, which every Apple Silicon Mac has.

## 5. Feature checklist

### Must

- [ ] Document: New (1152×648 white), Open, Save, Save As, Export (PNG default, JPEG with quality, BMP, GIF, TIFF, HEIC), Print, unsaved-changes warning, dirty dot, Open Recent
- [ ] Canvas: drag-handle resize, Image Properties (⌘E), Resize and skew (⇧⌘R), rotate 90° L/R and 180°, flip H/V, crop to selection
- [ ] Selection: rectangle, free-form, select all, invert, delete, move, nudge, cut/copy/paste (system pasteboard), ⌥-drag duplicate, resize handles, transparent selection
- [ ] Tools: pencil, fill (exact match), text (font, size, B/I/U, color, background fill, editable until committed), eraser (to transparent), color picker, magnifier
- [ ] 9 brushes, distinct, antialiased, pressure-aware
- [ ] Shapes: the 23-shape gallery, editable (move/resize/rotate) until committed, outline and fill styles, Shift constrain
- [ ] Size presets + slider with preview
- [ ] Colors: primary/secondary, left/right click, standard palette, custom slots, Edit Colors dialog, eyedropper
- [ ] Layers: add, delete, duplicate, reorder by drag, rename, visibility, opacity, merge down, flatten on export
- [ ] View: zoom (slider, buttons, ⌘+/⌘−, pinch, ⌘-scroll), fit, 100%, rulers, gridlines, status bar toggle, full screen
- [ ] Status bar: cursor position, selection size, canvas size, file size, zoom
- [ ] Undo/redo for every operation, memory-bounded
- [ ] Drag and drop images onto the window (open, or paste into the canvas)
- [ ] Light and dark mode
- [ ] Native menu bar with shortcuts, About panel, Settings window
- [ ] Sandbox, hardened runtime, ad hoc signing

### Should

- [ ] Accessibility labels everywhere, VoiceOver-friendly toolbar, keyboard navigation
- [ ] Theme override in Settings, default canvas size in Settings
- [ ] Copy visible layers (⇧⌘C)
- [ ] Performance tests for the budgets
- [ ] Release script producing a zipped `.app` and DMG

### Could

- [ ] Background removal with Vision subject lift (macOS 14+)
- [ ] Layered project format (Windows Paint added `.paint` in 2025)
- [ ] Canvas background tile (Ctrl+Shift+B/H in Paint)
- [ ] Adjustable eraser transparency (2026)
- [ ] Universal binary (arm64 + x86_64)
