# The original prompt

Appaint was built by Claude Code from the prompt below, given verbatim. Two choices the prompt
left open were answered during the work: the license is MIT, and the git flow is feature
branches merged locally into `main` and pushed, without pull requests.

---

# Mission

Build **Appaint**, a native macOS raster paint app that is as close as legally and technically possible to the modern Microsoft Paint in Windows 11 (the 2023+ version with layers, transparency, dark mode and the compact toolbar). The repo is https://github.com/shlomi1993/Appaint and is currently empty. Own the whole job: research, design, implementation, testing, and documentation. Work autonomously, and ask me only if you hit a decision that is truly mine to make and can't be undone.

# Constraints and defaults

- Platform: macOS 14+ on Apple Silicon (my machine is an M2 Pro MacBook Pro). Universal binary is a nice-to-have.
- Language and UI: Swift 5.9+ with SwiftUI for app chrome (menus, toolbar, panels, dialogs). Use AppKit (NSView / Core Graphics / Metal if needed) for the canvas. Do not use Electron, web views, or Catalyst.
- Build system: a Swift Package plus an Xcode project generated reproducibly (XcodeGen or Tuist), or a plain Xcode project. Pick one, justify it briefly in the README, and make `xcodebuild` work from the command line with no manual steps.
- No third-party dependencies unless clearly justified.
- Legal: do NOT copy Microsoft's icons, bitmaps, fonts, or sounds. Use SF Symbols or original vector icons and an original app icon. Imitate the layout, behavior, and feel, not the assets. Name the app "Appaint" and do not use Microsoft trademarks in the UI.
- Do not add anything AI-generative (Cocreator, Image Creator), cloud features, or phone import. Everything else below is in scope.

# Phase 1: Research (write findings to `docs/research.md`)

1. Use web search to document modern Windows 11 Paint precisely: window layout, menu bar (File, Edit, View), the toolbar groups (Selection, Image, Tools, Brushes, Shapes, Size, Colors, Layers), status bar contents, keyboard shortcuts, tool behaviors, and default values (default canvas size, default brush size, default colors, zoom steps). Find official Microsoft support pages and reputable reviews. Record the source URLs.
2. Capture where macOS conventions should win over Windows ones, such as Command instead of Control, the standard app menu, native open and save panels, full-screen, tabs, and trackpad pinch to zoom. Rule: keep Paint's visual layout and tool behavior, but follow macOS conventions for system integration.
3. Survey the best approaches on macOS for a bitmap canvas with layers: the data model, undo and redo, flood fill algorithms, antialiased brush stamping, pressure-sensitive input (trackpad force and Apple Pencil/tablet via NSEvent pressure), and zoom with crisp pixel rendering. Recommend one architecture and note the trade-offs.
4. End the research doc with a feature checklist (must, should, could) that Phase 2 will turn into a task list.

# Phase 2: Design (write to `docs/design.md`)

- Architecture diagram and module breakdown. Suggested separation: `AppaintCore` (document model, layers, tools, history, file I/O, no UI imports) and `Appaint` (UI). Core must be fully unit-testable.
- Data model: Document → Layers (bitmap, opacity, visibility, name, blend mode normal only) → pixel buffers (RGBA, premultiplied, sRGB). Selection model. Tool protocol. Command-based undo and redo with memory-bounded history.
- Rendering plan: canvas view with zoom up to 1000% or more using nearest-neighbor when zoomed in, a pixel grid option, rulers option, a checkerboard background for transparency, and smooth pan and scroll.
- UI mockup description (ASCII or Mermaid is fine) matching Paint's layout. Support light and dark mode, following the system appearance.
- Define milestones so each one produces a running, committed app.

# Phase 3: Implementation

Aim for parity with Windows 11 Paint on these areas.

**Canvas and document**
- New, Open, Save, Save As, Export, and Print. Formats: PNG (default), JPEG (with quality), BMP, GIF, TIFF, and HEIC. Open the same formats. Warn before discarding unsaved changes. Use the standard macOS document title bar with the dirty indicator. Recent files.
- Canvas resize by dragging handles, plus an Image Properties / Resize and Skew dialog (by percentage or pixels, with an aspect ratio lock, and skew angles), flip and rotate (90° left or right, 180°, horizontal, vertical), and crop to selection.
- Default new canvas is about 1152×648 on a white background, as in modern Paint. Verify this in your research.

**Tools** (each with Paint-accurate behavior and cursor)
- Selection: rectangular and free-form, Select All, invert selection, transparent selection toggle, delete, move, copy, cut, paste, drag with Option to duplicate, and resize handles.
- Pencil, Fill (flood fill with tolerance-free classic behavior, correct on antialiased edges), Text (font, size, bold, italic, underline, color, background fill option, editable until committed), Eraser (size options; erases to transparent on layers other than the background, if that matches Paint), Color Picker, and Magnifier (zoom).
- Brushes: Brush, Calligraphy brush, Calligraphy pen, Airbrush, Oil brush, Crayon, Marker, Natural pencil, Watercolor brush. Make each look distinct, antialiased, and performant. Support pressure where available.
- Shapes: line, curve, oval, rectangle, rounded rectangle, polygon, triangle, right triangle, diamond, pentagon, hexagon, arrows, four-, five-, and six-point stars, and others in Paint's gallery, plus callouts and heart, lightning, if feasible. Each shape stays editable (move, resize, rotate handles) until committed. Outline options (solid, crayon, marker, oil, natural pencil, watercolor) and fill options (none, solid, and so on). Hold Shift for constrained proportions, such as a square, circle, or 45° lines.
- Size selector for stroke width with a preview.
- Colors: two-slot foreground and background (primary and secondary) with left-click and right-click painting, the standard Paint palette, custom color slots, an Edit Colors dialog (hue and saturation picker, brightness, RGB and hex entry; native NSColorPanel is acceptable if it is a close fit, but a custom dialog is preferred), and an eyedropper.
- Layers panel: add, delete, duplicate, reorder by drag, rename, show or hide, opacity slider, merge down, flatten on export.
- Background removal is a stretch goal. If done, use Apple's Vision framework (subject lift) and describe it as such.

**View and status bar**
- Zoom in and out (slider, buttons, Command plus and minus, pinch, Command-scroll), fit to window, 100%. Show or hide rulers, gridlines, and the status bar. Full screen. The status bar shows cursor position, selection size, canvas size, file size, and zoom.

**Editing**
- Unlimited-feeling undo and redo (Command-Z / Shift-Command-Z) across every operation, including layer and canvas changes. Cut, copy, paste to and from the system pasteboard (images in and out). Drag and drop images onto the window to open or paste them.

**Polish**
- Native menu bar with correct shortcuts, a Settings window (default canvas size, theme override), a proper About panel, accessibility labels on all controls, VoiceOver-friendly toolbar, and Keyboard navigation. Sandboxed, signed locally for development (ad hoc), hardened runtime.
- Performance goals: painting stays at 60 fps on a 4000×3000 canvas with 5 layers on an M-series Mac. Flood fill on a 4000×3000 canvas completes in under 300 ms. No UI hitches on undo.

# Phase 4: Testing and verification (do not skip)

1. **Unit tests** (XCTest or Swift Testing) for AppaintCore: flood fill correctness, layer compositing math, selection operations, undo and redo invertibility (apply then undo yields a byte-identical buffer), resize and rotate and flip correctness, file round-trips for every format, and shape rasterization on small known cases. Aim for at least 85% coverage of AppaintCore and report the number.
2. **UI tests** (XCUITest) for core flows: launch, draw a stroke, change colors, fill, add a layer, undo and redo, save, reopen, and compare to a golden image.
3. **Snapshot or golden-image tests** for each brush and shape, with a tolerance, so regressions are visible.
4. **Performance tests** using `measure {}` for the budgets above.
5. **Manual visual verification:** build and launch the app, take screenshots in light and dark mode (use `screencapture` and, if it is available, computer-use or AppleScript automation), and compare them against screenshots of real Windows 11 Paint found in your research. Write a short gap report in `docs/parity.md`: what matches, what differs, and why.
6. Run the build and the whole test suite from the command line (`xcodebuild test`) and fix everything until it is green. Run `swift-format` or SwiftLint with a committed config and keep it clean.
7. Add GitHub Actions CI on a macOS runner that builds and runs the tests on every push and pull request.

# Process rules

- Maintain a task list. Work in small milestones. Make a commit after each one, in Conventional Commits style, with a clear message. Work on feature branches and merge to `main` through PRs if you can; otherwise commit to `main` in small steps. Never force-push.
- Do not commit secrets, build products, DerivedData, or `.DS_Store`. Add a proper `.gitignore`.
- When a requirement is ambiguous, choose the behavior of the real Windows 11 Paint, state your choice in the docs, and move on.
- If something is infeasible, don't silently drop it. Record it in `docs/parity.md` with the reason and a proposed alternative.
- Before declaring done, re-read this whole prompt and tick off each requirement against the running app, not just against the code.

# Deliverables

- Working, buildable app in the repo. `README.md` with a screenshot, features, build and run instructions, keyboard shortcuts, and known limitations. `LICENSE` (ask me which one; default to MIT if I don't answer). `docs/research.md`, `docs/design.md`, `docs/parity.md`. A release build instruction or script that produces a `.app` zip (and optionally a DMG) for the GitHub Releases page.
- A final summary: what was built, test results with coverage, performance numbers, the parity gaps, and suggested next steps.
