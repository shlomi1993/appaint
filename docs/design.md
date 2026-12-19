# Appaint design

## 1. Architecture

```mermaid
flowchart TB
  subgraph App["Appaint (macOS app target, SwiftUI + AppKit)"]
    Shell["AppaintApp<br/>DocumentGroup + Commands + Settings"]
    Doc["PaintDocument<br/>ReferenceFileDocument"]
    Chrome["SwiftUI chrome<br/>Toolbar · Status bar · Layers panel · Dialogs"]
    Canvas["CanvasView (AppKit)<br/>NSScrollView · tile CALayers · overlay"]
    Ctl["EditorController<br/>(ObservableObject, UI state, tool dispatch)"]
  end
  subgraph Core["AppaintCore (Swift package: Foundation, CoreGraphics, CoreText, ImageIO only)"]
    Model["Document · Layer · Bitmap · Selection"]
    Hist["History (commands, memory-bounded)"]
    Tools["Tools: Pencil · Brushes · Eraser · Fill · Picker · Shapes · Text · Selection"]
    Raster["Rasterizers: BrushEngine · ShapeGeometry · TextRenderer · FloodFill"]
    Ops["ImageOps: resize · skew · rotate · flip · crop · canvas resize"]
    Comp["Compositor (dirty-rect, source-over)"]
    IO["ImageCodec (ImageIO)"]
  end
  Shell --> Doc --> Ctl
  Chrome <--> Ctl
  Canvas <--> Ctl
  Ctl --> Model & Hist & Tools & Ops & IO
  Tools --> Raster --> Model
  Comp --> Model
  Canvas --> Comp
```

### Modules

| Module | Contents | Depends on |
|--------|----------|------------|
| `AppaintCore` (Swift package at `Packages/AppaintCore`) | Pixel model, layers, selection, history, tools, rasterizers, image operations, codecs, compositor. No AppKit/SwiftUI. 100% unit-testable with `swift test`. | Foundation, CoreGraphics, CoreText, ImageIO, UniformTypeIdentifiers |
| `Appaint` (app target) | SwiftUI app shell, document type, commands, toolbar, status bar, layers panel, dialogs, AppKit canvas, pasteboard, drag and drop, printing, Vision background removal. | AppaintCore, SwiftUI, AppKit, Vision |
| `AppaintUITests` | XCUITest flows. | — |

### Build system

XcodeGen generates `Appaint.xcodeproj` from `project.yml`. The generated project **is committed**,
so `xcodebuild` works on a clean clone with no extra tools; regenerating needs only
`xcodegen generate`. A plain hand-written project would be fragile to review and merge; Tuist is
heavier and adds a Swift-based manifest toolchain. The core package also builds and tests on its
own with `swift test`, which is fast and gives easy coverage numbers.

## 2. Data model

```
Document
 ├─ size: PixelSize (width, height)
 ├─ layers: [Layer]            // index 0 = bottom
 ├─ activeLayerID: UUID
 ├─ selection: Selection?
 └─ floating: FloatingImage?   // lifted selection, paste, shape or text preview

Layer (final class)
 ├─ id: UUID, name: String
 ├─ isVisible: Bool, opacity: Double (0…1)
 ├─ blendMode: .normal          // only normal, per the mission
 └─ bitmap: Bitmap

Bitmap (final class)
 ├─ width, height
 ├─ pixels: UnsafeMutablePointer<UInt32>  // RGBA8 premultiplied, sRGB, row-major, no padding
 └─ context: CGContext           // over the same memory, origin top-left (flipped CTM)
```

- Pixel format: bytes R, G, B, A in memory (`premultipliedLast | byteOrder32Big`), so a `UInt32`
  read on little-endian Apple Silicon is `0xAABBGGRR`. Colors are `RGBA8` structs; conversions
  live in one place.
- `Selection`: a `CGPath` in canvas coordinates (rectangle or free-form polygon, even-odd fill), a
  cached 8-bit coverage `Mask` the size of its bounding box, and an `inverted` flag. Pixel ops
  consult the mask.
- `FloatingImage`: a `Bitmap` with its source rectangle and its current destination rectangle
  (scaled when resized by handles). The compositor draws it directly above the active layer, so it
  is visible in the right z-order before it is committed.

## 3. Tools

```swift
protocol Tool: AnyObject {
    var kind: ToolKind { get }
    func begin(_ e: PointerEvent, in ctx: ToolContext)
    func drag(_ e: PointerEvent, in ctx: ToolContext)
    func end(_ e: PointerEvent, in ctx: ToolContext)
    func cancel(in ctx: ToolContext)      // Esc
    func commit(in ctx: ToolContext)      // tool change, click outside
}
```

- `PointerEvent`: canvas-space point (`Double`), pressure, button (primary/secondary), modifiers
  (shift, option, command), timestamp, click count.
- `ToolContext`: the `Document`, `History`, `ToolSettings` (colors, size, brush, shape, outline,
  fill, text style, transparent selection), and an invalidation callback that reports dirty
  canvas rectangles to the view.
- Stroke tools (pencil, brushes, eraser) use `StrokeSession`: at `begin` it copies the active layer
  into a reusable backup buffer and clears a scratch buffer; dabs go to the scratch buffer; each
  event recomposites `backup ⊕ scratch × opacity` (or `backup × (1 − scratch.alpha)` for the
  eraser) inside the dirty rect; `end` records one `PixelPatch` for the stroke's bounds.
- Shape and text tools hold editable state (`ShapeEdit`, `TextEdit`) and render previews into the
  `floating` slot; they commit a `PixelPatch` when committed.

## 4. History

```swift
protocol HistoryCommand: AnyObject {
    var name: String { get }      // "Brush Stroke", "Add Layer", …
    var byteCost: Int { get }
    func undo(_ doc: Document)
    func redo(_ doc: Document)
}
```

| Command | Stores |
|---------|--------|
| `PixelPatch` | layer id, rect, the other state's pixels (swap = undo = redo) |
| `LayerStructureChange` | full `[Layer]` arrays before/after (references, layers are immutable once replaced), active index |
| `LayerPropertyChange` | layer id, old/new name, visibility, opacity |
| `CanvasChange` | the old and new layer arrays and sizes (resize, skew, rotate, crop, canvas resize) |
| `Composite` | ordered list of sub-commands (e.g. paste that also grows the canvas) |

`History` keeps an undo stack and a redo stack, evicting the oldest undo entries when the total
`byteCost` exceeds the budget (default 1 GiB, set in Settings). The app bridges each push to the
window's `UndoManager` so the Edit menu, dirty dot and autosave behave natively.

## 5. Rendering

```
CanvasScrollView (NSScrollView, centering clip view)
 └─ CanvasView (documentView, flipped, layer-backed)
      ├─ shadowLayer        drop shadow around the canvas
      ├─ checkerLayer       transparency checkerboard (screen-space pattern)
      ├─ tilesLayer         256×256 tiles, contents = CGImage of the composite
      │                     magnificationFilter = .nearest when zoom ≥ 1
      └─ OverlayView        pixel grid (zoom ≥ 400%), marching ants, shape/selection
                            handles, canvas resize handles, brush cursor, text editor
```

- `CanvasView.frame = canvasSize × zoom + 2 × margin`; the centering clip view keeps the canvas
  centered when it is smaller than the viewport.
- Dirty rectangles from tools → `Compositor.update(rect)` → mark tiles → re-create those tiles'
  `CGImage`s → set `contents` inside a `CATransaction` with actions disabled.
- Zoom range 12.5%–1600%; presets 12.5, 25, 50, 100, 200, 300, 400, 500, 600, 700, 800, 1200,
  1600 (Paint's presets, extended). Zoom keeps the point under the cursor fixed.
- Rulers: custom horizontal and vertical ruler views in canvas pixels.

## 6. UI layout

```
┌──────────────────────────────────────────────────────────────────────────────────────┐
│ ● ● ●   Untitled — Edited                                                            │  title bar (native)
├──────────────────────────────────────────────────────────────────────────────────────┤
│ [Select▾] │ [Crop][Resize][Rotate▾] │ ✎ 🪣 A │ [Brush▾] │ ⬭▭△…  Outline▾ │ [≡▾] │ ●● ○○○○○○○○○○ 🎨 │ [Layers] │
│ Selection │        Image            │ ⌫ ⦿ 🔍│ Brushes  │  Fill▾   Shapes │ Size │       Colors       │          │  toolbar (captions)
├──────────────────────────────────────────────────────────────────────────────────────┤
│ ┃ ruler                                                                  │ Layers    │
│ ┃      ┌──────────────────────────────┐                                  │ ┌───────┐ │
│ ┃  ║   │                              │□                                 │ │ L2  👁 │ │
│ ┃  ║   │        canvas (white)        │                                  │ ├───────┤ │
│ ┃  ║   │                              │□                                 │ │ L1  👁 │ │
│ ┃      └──────────────────────────────┘□                                 │ └───────┘ │
│ size slider (brush tools)                                                │ [+] opacity│
├──────────────────────────────────────────────────────────────────────────────────────┤
│ ⌖ 120, 45px   ⬚ 30 × 20px   ▭ 1152 × 648px   💾 12.3KB        [100% ▾] − ───●─── + ⤢ │  status bar
└──────────────────────────────────────────────────────────────────────────────────────┘
```

- Chrome uses system materials and colors (`windowBackgroundColor`, `controlBackgroundColor`,
  `.bar` material), so light and dark mode follow the system or the Settings override.
- Every control has an accessibility label, the toolbar groups are accessibility containers named
  after their captions, and all controls are reachable with Tab (full keyboard access).

## 7. File I/O

- Writable/readable types: PNG (default), JPEG, BMP, GIF, TIFF, HEIC through ImageIO.
- Saving flattens visible layers. Saving to JPEG or BMP composites over white (no alpha).
- Export… (⌥⇧⌘S) offers format and JPEG quality, independent of the document's file.
- Opening an image creates a single "Background" layer at the image's pixel size (converted to
  sRGB premultiplied RGBA8).

## 8. Milestones

Each milestone ends with a building app and a commit (merged to `main`).

1. **M1 Scaffold**: repo hygiene, package, XcodeGen project, empty document window, CI, lint.
2. **M2 Core model**: Bitmap, Layer, Document, Compositor, History, ImageCodec + tests.
3. **M3 Canvas**: tiled canvas view, zoom/pan/pinch, checkerboard, status bar, pencil, eraser, undo.
4. **M4 Tools**: fill, picker, magnifier, brushes, size slider, colors & palette & Edit Colors.
5. **M5 Selection & clipboard**: selections, floating moves, resize, pasteboard, drag and drop.
6. **M6 Shapes & text**: 23 shapes with outline/fill styles and editing handles, text tool.
7. **M7 Image & layers**: image operations, dialogs, layers panel.
8. **M8 Polish**: settings, about, accessibility, rulers/grid, print, export, background removal.
9. **M9 Verification**: UI tests, golden images, performance, screenshots, parity report, release script.
