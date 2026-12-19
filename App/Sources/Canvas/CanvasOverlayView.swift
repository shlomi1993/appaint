import AppKit
import AppaintCore

/// Screen-space overlay on top of the scroll view: pixel grid, selection marching ants, handles,
/// shape and text frames, and the canvas resize preview. It ignores mouse events.
final class CanvasOverlayView: NSView {
    weak var canvas: CanvasView?
    weak var model: EditorModel?
    private var antPhase: CGFloat = 0
    private var antTimer: Timer?

    /// Pointer position (canvas coordinates) for the brush-size preview while the size changes.
    var brushPreviewPoint: CGPoint?
    /// Shows a size preview circle in the middle of the canvas until this time.
    var sizePreviewUntil: Date?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        antTimer?.invalidate()
        guard window != nil else { return }
        antTimer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model?.editor.selectionOutline != nil || self.model?.editor.marquee != nil else { return }
                self.antPhase = (self.antPhase + 1).truncatingRemainder(dividingBy: 8)
                self.needsDisplay = true
            }
        }
        RunLoop.main.add(antTimer!, forMode: .common)
    }

    /// Maps canvas coordinates to this view.
    private func toView(_ p: CGPoint) -> CGPoint {
        guard let canvas else { return p }
        return convert(canvas.canvasToView(p), from: canvas)
    }

    private var transform: CGAffineTransform {
        guard let canvas else { return .identity }
        let origin = convert(CGPoint(x: CanvasView.margin, y: CanvasView.margin), from: canvas)
        return CGAffineTransform(translationX: origin.x, y: origin.y).scaledBy(x: canvas.zoom, y: canvas.zoom)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let canvas, let model, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let editor = model.editor
        let zoom = canvas.zoom
        var t = transform
        let canvasRect = CGRect(origin: .zero, size: model.document.size.cgSize).applying(t)

        ctx.saveGState()
        ctx.clip(to: canvasRect.intersection(bounds))
        if model.showGrid { drawGrid(ctx, canvasRect: canvasRect, zoom: zoom) }
        ctx.restoreGState()

        // Selection outline.
        if let path = editor.selectionOutline, let p = path.copy(using: &t) {
            drawAnts(ctx, p)
        }
        if let m = editor.marquee {
            drawAnts(ctx, CGPath(rect: m.applying(t), transform: nil))
        }
        if editor.lasso.count > 1 {
            let p = CGMutablePath()
            p.addLines(between: editor.lasso.map { $0.applying(t) })
            drawAnts(ctx, p)
        }

        // Shape frame.
        if let edit = editor.shapeEdit {
            let s = edit.spec
            if edit.phase == .editing, s.kind.isBoxShape {
                var st = s.transform.concatenating(t)
                if let frame = CGPath(rect: s.rect.standardized, transform: nil).copy(using: &st) {
                    drawDashed(ctx, frame)
                }
                if let rot = editor.handlePositions().first(where: { $0.0 == .rotate }) {
                    let top = CGPoint(x: s.rect.standardized.midX, y: s.rect.standardized.minY).applying(s.transform)
                    let line = CGMutablePath()
                    line.move(to: top.applying(t))
                    line.addLine(to: rot.1.applying(t))
                    drawDashed(ctx, line)
                }
            }
        }

        // Text box frame.
        if let text = editor.textEdit {
            drawDashed(ctx, CGPath(rect: text.rect.applying(t).insetBy(dx: -1, dy: -1), transform: nil))
        }

        // Handles.
        for (h, p) in editor.handlePositions() {
            drawHandle(ctx, at: p.applying(t), round: h == .rotate || h == .start || h == .end)
        }

        // Canvas resize handles and preview.
        if editor.shapeEdit == nil && editor.textEdit == nil {
            for (_, p) in canvas.canvasHandlePositions() {
                drawHandle(ctx, at: convert(p, from: canvas), round: false, size: 6)
            }
        }
        if let size = canvas.canvasResizePreview {
            drawDashed(ctx, CGPath(rect: CGRect(origin: .zero, size: size.cgSize).applying(t), transform: nil))
        }

        // Brush size preview (while dragging the size slider).
        if let until = sizePreviewUntil, until > Date(), model.tool.usesSize {
            let d = CGFloat(editor.currentSize) * zoom
            let c = CGPoint(x: canvasRect.midX, y: canvasRect.midY)
            let r = CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(3)
            ctx.strokeEllipse(in: r)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: r)
        }
    }

    private func drawGrid(_ ctx: CGContext, canvasRect: CGRect, zoom: CGFloat) {
        // Smallest cell (in pixels) that stays at least 8 points apart on screen.
        let steps: [CGFloat] = [1, 2, 5, 10, 25, 50, 100, 250, 500]
        let cell = steps.first { $0 * zoom >= 8 } ?? 1000
        let spacing = cell * zoom
        let visible = canvasRect.intersection(bounds)
        guard !visible.isEmpty else { return }
        let scale = window?.backingScaleFactor ?? 2
        ctx.setLineWidth(1 / scale)
        ctx.setStrokeColor(NSColor(white: 0.5, alpha: 0.45).cgColor)
        var x = canvasRect.minX + (((visible.minX - canvasRect.minX) / spacing).rounded(.down)) * spacing
        while x <= visible.maxX {
            ctx.move(to: CGPoint(x: x, y: visible.minY))
            ctx.addLine(to: CGPoint(x: x, y: visible.maxY))
            x += spacing
        }
        var y = canvasRect.minY + (((visible.minY - canvasRect.minY) / spacing).rounded(.down)) * spacing
        while y <= visible.maxY {
            ctx.move(to: CGPoint(x: visible.minX, y: y))
            ctx.addLine(to: CGPoint(x: visible.maxX, y: y))
            y += spacing
        }
        ctx.strokePath()
    }

    private func drawAnts(_ ctx: CGContext, _ path: CGPath) {
        ctx.saveGState()
        ctx.setLineWidth(1)
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.white.cgColor)
        ctx.strokePath()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineDash(phase: antPhase, lengths: [4, 4])
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawDashed(_ ctx: CGContext, _ path: CGPath) {
        ctx.saveGState()
        ctx.setLineWidth(1)
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        ctx.strokePath()
        ctx.addPath(path)
        ctx.setStrokeColor(NSColor.controlAccentColor.cgColor)
        ctx.setLineDash(phase: 0, lengths: [3, 3])
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawHandle(_ ctx: CGContext, at p: CGPoint, round: Bool, size: CGFloat = 7) {
        let r = CGRect(x: (p.x - size / 2).rounded() + 0.5, y: (p.y - size / 2).rounded() + 0.5, width: size, height: size)
        ctx.saveGState()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.setStrokeColor(NSColor(white: 0.25, alpha: 1).cgColor)
        ctx.setLineWidth(1)
        if round {
            ctx.fillEllipse(in: r)
            ctx.strokeEllipse(in: r)
        } else {
            ctx.fill(r)
            ctx.stroke(r)
        }
        ctx.restoreGState()
    }
}

/// Horizontal or vertical ruler in canvas pixels.
final class RulerView: NSView {
    enum Orientation { case horizontal, vertical }
    let orientation: Orientation
    weak var canvas: CanvasView?
    static let thickness: CGFloat = 20

    init(orientation: Orientation) {
        self.orientation = orientation
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.ruler)
        setAccessibilityLabel(orientation == .horizontal ? "Horizontal ruler" : "Vertical ruler")
        setAccessibilityIdentifier(orientation == .horizontal ? "ruler.horizontal" : "ruler.vertical")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        guard let canvas, let model = canvas.model else { return }
        let zoom = canvas.zoom
        let origin = convert(CGPoint(x: CanvasView.margin, y: CanvasView.margin), from: canvas)
        let steps: [Int] = [1, 2, 5, 10, 25, 50, 100, 250, 500, 1000, 2500]
        let major = steps.first { CGFloat($0) * zoom >= 60 } ?? 5000
        let minor = steps.last { $0 < major && CGFloat($0) * zoom >= 6 && major % $0 == 0 } ?? major
        let length = orientation == .horizontal ? model.document.size.width : model.document.size.height
        let start = orientation == .horizontal ? origin.x : origin.y
        let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: NSColor.secondaryLabelColor]
        NSColor.tertiaryLabelColor.setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1
        var v = 0
        while v <= length {
            let pos = (start + CGFloat(v) * zoom).rounded() + 0.5
            let isMajor = v % major == 0
            let tick: CGFloat = isMajor ? Self.thickness : Self.thickness * 0.3
            if orientation == .horizontal {
                if pos >= dirtyRect.minX - 40 && pos <= dirtyRect.maxX {
                    path.move(to: CGPoint(x: pos, y: Self.thickness - tick))
                    path.line(to: CGPoint(x: pos, y: Self.thickness))
                    if isMajor { ("\(v)" as NSString).draw(at: CGPoint(x: pos + 2, y: 1), withAttributes: attrs) }
                }
            } else if pos >= dirtyRect.minY - 40 && pos <= dirtyRect.maxY {
                path.move(to: CGPoint(x: Self.thickness - tick, y: pos))
                path.line(to: CGPoint(x: Self.thickness, y: pos))
                if isMajor { ("\(v)" as NSString).draw(at: CGPoint(x: 2, y: pos + 1), withAttributes: attrs) }
            }
            v += minor
        }
        path.stroke()
        NSColor.separatorColor.setFill()
        if orientation == .horizontal {
            NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
        } else {
            NSRect(x: bounds.maxX - 1, y: 0, width: 1, height: bounds.height).fill()
        }
    }
}

/// Cursors for each tool, built from SF Symbols and simple drawings (no copied artwork).
enum CursorFactory {
    private static var cache: [String: NSCursor] = [:]

    static func cursor(for hint: CursorHint, zoom: CGFloat) -> NSCursor {
        switch hint {
        case .crosshair: return .crosshair
        case .move: return symbol("arrow.up.and.down.and.arrow.left.and.right", hotSpot: .center)
        case .resize(let h): return resize(h)
        case .rotate: return symbol("arrow.clockwise", hotSpot: .center)
        case .text: return .iBeam
        case .picker: return symbol("eyedropper", hotSpot: .bottomLeft)
        case .fill: return symbol("drop.fill", hotSpot: .bottomLeft)
        case .zoom: return symbol("plus.magnifyingglass", hotSpot: .center)
        case .pencil: return symbol("pencil", hotSpot: .bottomLeft)
        case .brush(let d, let square): return outline(diameter: d * zoom, square: square)
        }
    }

    static func resize(_ h: Handle) -> NSCursor {
        switch h {
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        case .topLeft, .bottomRight: return symbol("arrow.up.left.and.arrow.down.right", hotSpot: .center)
        case .topRight, .bottomLeft: return symbol("arrow.up.right.and.arrow.down.left", hotSpot: .center)
        case .rotate: return symbol("arrow.clockwise", hotSpot: .center)
        case .start, .end: return .crosshair
        }
    }

    enum HotSpot { case center, bottomLeft }

    private static func symbol(_ name: String, hotSpot: HotSpot) -> NSCursor {
        if let c = cache[name] { return c }
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
            return .crosshair
        }
        let size = NSSize(width: sym.size.width + 4, height: sym.size.height + 4)
        let img = NSImage(size: size, flipped: false) { rect in
            // White halo so the cursor shows on dark and light pixels.
            for dx in [-1.0, 1.0] {
                for dy in [-1.0, 1.0] {
                    let tinted = sym.tinted(.white)
                    tinted.draw(in: rect.insetBy(dx: 2, dy: 2).offsetBy(dx: dx, dy: dy))
                }
            }
            sym.tinted(.black).draw(in: rect.insetBy(dx: 2, dy: 2))
            return true
        }
        let spot = hotSpot == .center ? NSPoint(x: size.width / 2, y: size.height / 2) : NSPoint(x: 2, y: size.height - 2)
        let c = NSCursor(image: img, hotSpot: spot)
        cache[name] = c
        return c
    }

    private static func outline(diameter: CGFloat, square: Bool) -> NSCursor {
        let d = max(4, min(256, diameter.rounded()))
        let key = "outline-\(d)-\(square)"
        if let c = cache[key] { return c }
        let side = d + 4
        let img = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let r = NSRect(x: 2, y: 2, width: d, height: d)
            let path = square ? NSBezierPath(rect: r) : NSBezierPath(ovalIn: r)
            NSColor.white.setStroke()
            path.lineWidth = 2.5
            path.stroke()
            NSColor.black.setStroke()
            path.lineWidth = 1
            path.stroke()
            if d >= 12 {
                let cross = NSBezierPath()
                cross.move(to: NSPoint(x: side / 2 - 2, y: side / 2))
                cross.line(to: NSPoint(x: side / 2 + 2, y: side / 2))
                cross.move(to: NSPoint(x: side / 2, y: side / 2 - 2))
                cross.line(to: NSPoint(x: side / 2, y: side / 2 + 2))
                cross.stroke()
            }
            return true
        }
        let c = NSCursor(image: img, hotSpot: NSPoint(x: side / 2, y: side / 2))
        if cache.count > 200 { cache.removeAll() }
        cache[key] = c
        return c
    }
}

extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        let img = NSImage(size: size, flipped: false) { rect in
            self.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        return img
    }
}
