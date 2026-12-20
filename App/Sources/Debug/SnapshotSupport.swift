import AppKit
import AppaintCore

/// Launch-argument hooks for automated screenshots (used by scripts/screenshots.sh):
///
/// - `-AppaintDemo YES` draws a sample picture with the real tools.
/// - `-AppaintSnapshot <name>` renders the front window to `<container tmp>/<name>.png` after
///   launch and then quits.
/// - `-theme light|dark` forces the appearance (it's the Settings key).
///
/// The snapshot renders the window's layer tree, so it doesn't need Screen Recording permission.
@MainActor
enum SnapshotSupport {
    static var demoRequested: Bool { UserDefaults.standard.bool(forKey: "AppaintDemo") }
    static var snapshotName: String? { UserDefaults.standard.string(forKey: "AppaintSnapshot") }

    /// True for scripted runs (demo, snapshot, UI tests): they must not leave documents or
    /// window state behind, or the next launch would ask to keep or reopen them.
    nonisolated static var isAutomatedRun: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: "AppaintDemo") || d.string(forKey: "AppaintSnapshot") != nil
            || ProcessInfo.processInfo.arguments.contains("-AppaintUITesting")
    }

    /// True when the UI tests launched the app.
    nonisolated static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-AppaintUITesting") }

    /// Discards every open document without saving, then quits.
    static func discardDocumentsAndQuit() {
        for document in NSDocumentController.shared.documents {
            document.updateChangeCount(.changeCleared)
            document.close()
        }
        NSApp.terminate(nil)
    }

    static func scheduleIfRequested(model: EditorModel) {
        guard demoRequested || snapshotName != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            if demoRequested { drawDemo(model) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if let name = snapshotName, let window = model.canvas?.window {
                    model.canvas?.flushTiles()
                    capture(window, name: name)
                    discardDocumentsAndQuit()
                }
            }
        }
    }

    static func capture(_ window: NSWindow, name: String) {
        guard let frameView = window.contentView?.superview else { return }
        frameView.layoutSubtreeIfNeeded()
        frameView.displayIfNeeded()
        let scale = window.backingScaleFactor
        let size = frameView.bounds.size
        guard
            let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext
        window.backgroundColor.setFill()
        NSRect(origin: .zero, size: size).fill()
        if let layer = frameView.layer {
            layer.render(in: cg)
        }
        NSGraphicsContext.restoreGraphicsState()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        NSLog("AppaintSnapshot wrote %@", url.path)
    }

    /// Paints a sample picture through the same Editor API the canvas uses.
    static func drawDemo(_ model: EditorModel) {
        let e = model.editor
        func stroke(_ tool: ToolKind, _ pts: [CGPoint], button: PointerButton = .primary) {
            e.setTool(tool)
            e.pointerDown(PointerEvent(pts[0], button: button))
            for p in pts.dropFirst() { e.pointerDragged(PointerEvent(p, button: button)) }
            e.pointerUp(PointerEvent(pts.last!, button: button))
        }
        func wave(y: Double, x0: Double = 60, x1: Double = 520, amp: Double = 14) -> [CGPoint] {
            stride(from: x0, through: x1, by: 4).map { CGPoint(x: $0, y: y + sin($0 / 40) * amp) }
        }
        // Sky and grass.
        e.settings.primary = RGBA8(hex: 0x99D9EA)
        e.setTool(.fill)
        e.pointerDown(PointerEvent(CGPoint(x: 5, y: 5)))
        e.pointerUp(PointerEvent(CGPoint(x: 5, y: 5)))
        e.settings.primary = RGBA8(hex: 0x22B14C)
        e.selectShape(.rectangle)
        e.settings.fill = .solid
        e.settings.secondary = RGBA8(hex: 0x22B14C)
        stroke(.shape, [CGPoint(x: -5, y: 470), CGPoint(x: 1160, y: 660)])
        e.commitPending()
        // Sun.
        e.settings.primary = RGBA8(hex: 0xFF7F27)
        e.settings.secondary = RGBA8(hex: 0xFFC90E)
        e.settings.shapeSize = 5
        e.selectShape(.oval)
        stroke(.shape, [CGPoint(x: 900, y: 60), CGPoint(x: 1040, y: 200)], button: .primary)
        e.commitPending()
        // House.
        e.settings.primary = RGBA8(hex: 0x880015)
        e.settings.secondary = RGBA8(hex: 0xB97A57)
        e.settings.shapeSize = 4
        e.selectShape(.rectangle)
        stroke(.shape, [CGPoint(x: 640, y: 300), CGPoint(x: 840, y: 480)])
        e.commitPending()
        e.settings.secondary = RGBA8(hex: 0xED1C24)
        e.selectShape(.triangle)
        stroke(.shape, [CGPoint(x: 615, y: 190), CGPoint(x: 865, y: 302)])
        e.commitPending()
        e.settings.fill = .none
        // Stars and a heart.
        e.settings.primary = RGBA8(hex: 0xFFF200)
        e.settings.fill = .solid
        e.settings.secondary = RGBA8(hex: 0xFFF200)
        e.settings.shapeSize = 1
        e.selectShape(.fivePointStar)
        stroke(.shape, [CGPoint(x: 360, y: 40), CGPoint(x: 420, y: 100)])
        e.commitPending()
        e.settings.primary = RGBA8(hex: 0xED1C24)
        e.settings.secondary = RGBA8(hex: 0xFFAEC9)
        e.settings.shapeSize = 3
        e.selectShape(.heart)
        stroke(.shape, [CGPoint(x: 470, y: 50), CGPoint(x: 540, y: 115)])
        e.commitPending()
        e.settings.fill = .none
        // Brush samples on a new layer.
        e.addLayer()
        let brushes: [(BrushKind, UInt32)] = [
            (.brush, 0x3F48CC), (.calligraphyBrush, 0xA349A4), (.calligraphyPen, 0x000000), (.airbrush, 0xED1C24),
            (.oilBrush, 0xFF7F27), (.crayon, 0x00A2E8), (.marker, 0xFFC90E), (.naturalPencil, 0x7F7F7F), (.watercolor, 0x22B14C),
        ]
        for (i, (b, c)) in brushes.enumerated() {
            e.settings.primary = RGBA8(hex: c)
            e.settings.brushSize = 14
            e.selectBrush(b)
            stroke(.brush, wave(y: 170 + Double(i) * 34, x0: 50, x1: 330, amp: 8))
        }
        // Text.
        e.settings.primary = RGBA8(hex: 0x000000)
        e.settings.textStyle.pointSize = 28
        e.settings.textStyle.bold = true
        e.setTool(.text)
        e.pointerDown(PointerEvent(CGPoint(x: 380, y: 520)))
        e.pointerDragged(PointerEvent(CGPoint(x: 760, y: 580)))
        e.pointerUp(PointerEvent(CGPoint(x: 760, y: 580)))
        e.updateText("Hello from Appaint")
        e.commitPending()
        // Leave an editable shape and a brush tool selected, with the layers panel open.
        e.settings.primary = RGBA8(hex: 0x3F48CC)
        e.settings.shapeSize = 3
        e.selectShape(.sixPointStar)
        e.pointerDown(PointerEvent(CGPoint(x: 940, y: 300)))
        e.pointerDragged(PointerEvent(CGPoint(x: 1060, y: 420)))
        e.pointerUp(PointerEvent(CGPoint(x: 1060, y: 420)))
        model.showLayers = true
        // Fit after the layers panel has taken its space.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { model.zoomToFit() }
    }
}
