import CoreGraphics
import Foundation

/// Cursor the view should show over a canvas point.
public enum CursorHint: Equatable {
    case crosshair
    case move
    case resize(Handle)
    case rotate
    case text
    case picker
    case fill
    case zoom
    case pencil
    /// Brush or eraser outline of this diameter (canvas pixels); square for the eraser.
    case brush(diameter: Double, square: Bool)
}

extension Editor {
    /// Hit-test tolerance in canvas pixels (6 screen points).
    var tolerance: Double { 6 / max(0.01, viewScale) }

    // MARK: Pointer events

    public func pointerDown(_ e: PointerEvent) {
        switch tool {
        case .pencil, .brush, .eraser: beginStroke(e)
        case .fill: fill(at: e)
        case .colorPicker: drag = .picker
        case .magnifier:
            onZoomRequest?(e.button == .primary ? .zoomIn(at: e.location) : .zoomOut(at: e.location))
        case .select: selectDown(e)
        case .shape: shapeDown(e)
        case .text: textDown(e)
        }
    }

    public func pointerDragged(_ e: PointerEvent) {
        switch drag {
        case .stroke:
            if let s = stroke { invalidate(s.add(e.location, pressure: e.pressure)) }
        case .marquee(let start):
            var q = clampToCanvas(e.location)
            if e.shift { q = clampToCanvas(constrainToSquare(from: start, to: q)) }
            marquee = CGRect(x: min(start.x, q.x).rounded(), y: min(start.y, q.y).rounded(), width: 0, height: 0)
                .union(CGRect(x: max(start.x, q.x).rounded(), y: max(start.y, q.y).rounded(), width: 0, height: 0))
            overlayChanged()
        case .lasso:
            let q = clampToCanvas(e.location)
            if let last = lasso.last, last.distance(to: q) < 0.5 { return }
            lasso.append(q)
            overlayChanged()
        case .moveFloating(let start, let origin):
            guard let f = document.floating else { return }
            let old = f.frame
            let dx = Int((e.location.x - start.x).rounded()), dy = Int((e.location.y - start.y).rounded())
            f.frame = origin.offsetBy(dx: dx, dy: dy)
            if f.frame != old {
                invalidate(old.union(f.frame))
                overlayChanged()
            }
        case .resizeFloating(let h, let start):
            guard let f = document.floating else { return }
            let old = f.frame
            let r = Editor.resizedRect(start.cgRect, handle: h, to: e.location, keepAspect: e.shift)
            f.frame = PixelRect(
                x: Int(r.minX.rounded()), y: Int(r.minY.rounded()), width: max(1, Int(r.width.rounded())), height: max(1, Int(r.height.rounded())))
            if f.frame != old {
                invalidate(old.union(f.frame))
                overlayChanged()
            }
        case .shapeCreate(let start): shapeCreateDrag(start, e)
        case .shapeMove(let start, let spec):
            let dx = e.location.x - start.x, dy = e.location.y - start.y
            var s = spec
            s.rect = spec.rect.offsetBy(dx: dx.rounded(), dy: dy.rounded())
            s.points = spec.points.map { CGPoint(x: $0.x + dx.rounded(), y: $0.y + dy.rounded()) }
            updateShape(s)
        case .shapeHandle(let h, let spec):
            updateShape(Editor.adjustedSpec(spec, handle: h, to: e.location, shift: e.shift))
        case .curveBend(let n):
            guard var s = shapeEdit?.spec, s.points.count == 4 else { return }
            if n == 1 {
                s.points[1] = e.location
                s.points[2] = e.location
            } else {
                s.points[2] = e.location
            }
            updateShape(s)
        case .polygonEdge:
            guard var s = shapeEdit?.spec, s.points.count >= 2 else { return }
            let prev = s.points[s.points.count - 2]
            s.points[s.points.count - 1] = e.shift ? constrainTo45(from: prev, to: e.location) : e.location
            updateShape(s)
        case .textCreate(let start):
            textEdit?.rect = CGRect(
                x: min(start.x, e.location.x), y: min(start.y, e.location.y), width: abs(e.location.x - start.x), height: abs(e.location.y - start.y))
            overlayChanged()
        case .textMove(let start, let rect):
            textEdit?.rect = rect.offsetBy(dx: (e.location.x - start.x).rounded(), dy: (e.location.y - start.y).rounded())
            overlayChanged()
        case .textHandle(let h, let rect):
            var r = Editor.resizedRect(rect, handle: h, to: e.location, keepAspect: false)
            r.size.width = max(r.width, 16)
            r.size.height = max(r.height, 12)
            textEdit?.rect = r
            overlayChanged()
        case .picker, .none:
            break
        }
    }

    public func pointerUp(_ e: PointerEvent) {
        let state = drag
        drag = .none
        switch state {
        case .stroke:
            if let s = stroke { invalidate(s.add(e.location, pressure: e.pressure)) }
            endStroke()
        case .marquee:
            if let m = marquee, m.width >= 1, m.height >= 1 {
                document.selection = Selection.rectangle(PixelRect(enclosing: m), canvasSize: document.size)
            }
            marquee = nil
            overlayChanged()
        case .lasso:
            if lasso.count >= 3 {
                document.selection = Selection(shape: .freeform(lasso), canvasSize: document.size)
            }
            lasso = []
            overlayChanged()
        case .picker:
            if let c = sampleColor(at: e.pixel) {
                if e.button == .primary { settings.primary = c } else { settings.secondary = c }
            }
            // Paint returns to the previous tool after picking.
            let back = previousTool == .colorPicker ? .pencil : previousTool
            tool = back
            onChange?(.tool)
        case .shapeCreate:
            shapeCreateEnd(e)
        case .curveBend(let n):
            if n == 1 {
                shapeEdit?.phase = .curveBend(2)
            } else {
                commitShape()
            }
        case .textCreate:
            guard var t = textEdit else { return }
            let lineHeight = TextRenderer.fittingHeight("Ag", style: settings.textStyle, width: 1000)
            if t.rect.width < 8 || t.rect.height < 8 {
                t.rect = CGRect(x: t.rect.minX, y: t.rect.minY, width: max(t.rect.width, 200), height: max(t.rect.height, lineHeight + 4))
            }
            t.rect = t.rect.integral
            textEdit = t
            overlayChanged()
        default:
            break
        }
    }

    /// Airbrush timer.
    public func tick() {
        if let s = stroke { invalidate(s.tick()) }
    }

    public var isDragging: Bool {
        if case .none = drag { return false }
        return true
    }

    func clampToCanvas(_ p: CGPoint) -> CGPoint {
        CGPoint(x: max(0, min(CGFloat(document.size.width), p.x)), y: max(0, min(CGFloat(document.size.height), p.y)))
    }

    // MARK: Strokes

    var strokeLayer: Layer? { stroke.flatMap { s in document.layers.first { $0.bitmap === s.target } } }

    func beginStroke(_ e: PointerEvent) {
        commitPending()
        let layer = document.activeLayer
        let kind: StrokeKind
        switch tool {
        case .pencil:
            kind = .pencil
            strokeName = "Pencil"
        case .eraser:
            kind = .eraser
            strokeName = "Eraser"
        default:
            kind = .brush(settings.brush)
            strokeName = settings.brush.displayName
        }
        let color = e.button == .primary ? settings.primary : settings.secondary
        let style = StrokeStyle(
            kind: kind, color: color, size: settings.size(for: tool), usesPressure: e.isTablet || settings.trackpadPressure,
            eraserStrength: settings.eraserStrength)
        let session = StrokeSession(style: style, target: layer.bitmap, backup: freshBackupBuffer, scratch: scratch, seed: UInt64.random(in: 1...UInt64.max))
        stroke = session
        drag = .stroke
        invalidate(session.begin(at: e.location, pressure: e.pressure))
    }

    func endStroke() {
        guard let s = stroke else { return }
        let layer = strokeLayer
        let bounds = s.finish()
        stroke = nil
        if case .stroke = drag { drag = .none }
        if let layer { pushPatch(strokeName, layer: layer, rect: bounds, backup: s.backup) }
    }

    // MARK: Fill

    func fill(at e: PointerEvent) {
        commitPending()
        guard document.bounds.contains(e.pixel) else { return }
        let layer = document.activeLayer
        let backup = makeBackup(of: layer)
        let color = e.button == .primary ? settings.primary : settings.secondary
        let r = FloodFill.fill(layer.bitmap, from: e.pixel, with: color)
        guard !r.isEmpty else { return }
        pushPatch("Fill", layer: layer, rect: r, backup: backup)
        invalidate(r)
    }

    // MARK: Selection tool

    func selectDown(_ e: PointerEvent) {
        let p = e.location
        if let f = document.floating, f.origin == .selection || f.origin == .paste {
            if let h = boxHandle(at: p, rect: f.frame.cgRect) {
                drag = .resizeFloating(h, start: f.frame)
                return
            }
            if f.frame.cgRect.contains(p) {
                if e.option {
                    // Duplicate: leave a copy behind and keep moving the floating pixels.
                    document.activeLayer.bitmap.blend(f.presented, at: f.frame.origin)
                    liftRect = (liftRect ?? .zero).union(f.frame.intersection(document.bounds))
                }
                drag = .moveFloating(start: p, origin: f.frame)
                return
            }
            commitFloating()
        } else if let sel = document.selection {
            if let h = boxHandle(at: p, rect: sel.bounds.cgRect), sel.isRectangular {
                liftSelection(duplicate: e.option)
                if let f = document.floating { drag = .resizeFloating(h, start: f.frame) }
                return
            }
            if sel.contains(e.pixel) {
                liftSelection(duplicate: e.option)
                if let f = document.floating { drag = .moveFloating(start: p, origin: f.frame) }
                return
            }
        }
        if document.selection != nil {
            document.selection = nil
        }
        let start = clampToCanvas(p)
        switch settings.selectionMode {
        case .rectangle:
            drag = .marquee(start: CGPoint(x: start.x.rounded(), y: start.y.rounded()))
            marquee = CGRect(origin: start, size: .zero)
        case .freeform:
            drag = .lasso
            lasso = [start]
        }
        overlayChanged()
    }

    // MARK: Handles

    /// Positions of the handles of the current editable item, in canvas coordinates.
    public func handlePositions() -> [(Handle, CGPoint)] {
        if let edit = shapeEdit, edit.phase == .editing {
            let s = edit.spec
            if s.kind == .line {
                return s.points.count >= 2 ? [(.start, s.points[0]), (.end, s.points[1])] : []
            }
            guard s.kind.isBoxShape else { return [] }
            let r = s.rect.standardized
            let t = s.transform
            var out = Handle.boxHandles.map { h -> (Handle, CGPoint) in
                let u = h.unit!
                return (h, CGPoint(x: r.minX + u.x * r.width, y: r.minY + u.y * r.height).applying(t))
            }
            out.append((.rotate, CGPoint(x: r.midX, y: r.minY - 22 / max(0.01, viewScale)).applying(t)))
            return out
        }
        if let t = textEdit {
            return boxHandlePositions(t.rect)
        }
        if let f = document.floating, f.origin == .selection || f.origin == .paste {
            return boxHandlePositions(f.frame.cgRect)
        }
        if let sel = document.selection, sel.isRectangular, tool == .select {
            return boxHandlePositions(sel.bounds.cgRect)
        }
        return []
    }

    func boxHandlePositions(_ r: CGRect) -> [(Handle, CGPoint)] {
        Handle.boxHandles.map { h in (h, CGPoint(x: r.minX + h.unit!.x * r.width, y: r.minY + h.unit!.y * r.height)) }
    }

    /// The nearest handle of `rect` within reach of `p`. Reach shrinks on small rects so their middle still moves.
    func boxHandle(at p: CGPoint, rect: CGRect) -> Handle? {
        let reach = min(tolerance, max(1.5, min(rect.width, rect.height) / 4))
        guard let best = boxHandlePositions(rect).min(by: { $0.1.distance(to: p) < $1.1.distance(to: p) }) else { return nil }
        return best.1.distance(to: p) <= reach ? best.0 : nil
    }

    /// The handle under `p`, if any.
    public func handle(at p: CGPoint) -> Handle? {
        handlePositions().min { $0.1.distance(to: p) < $1.1.distance(to: p) }.flatMap { $0.1.distance(to: p) <= tolerance ? $0.0 : nil }
    }

    /// Rect after dragging handle `h` of `r` to `p` (unrotated).
    static func resizedRect(_ r: CGRect, handle h: Handle, to p: CGPoint, keepAspect: Bool) -> CGRect {
        var minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY
        switch h {
        case .left, .topLeft, .bottomLeft: minX = p.x
        case .right, .topRight, .bottomRight: maxX = p.x
        default: break
        }
        switch h {
        case .top, .topLeft, .topRight: minY = p.y
        case .bottom, .bottomLeft, .bottomRight: maxY = p.y
        default: break
        }
        if keepAspect, h.movesX && h.movesY, r.width > 0, r.height > 0 {
            let aspect = r.width / r.height
            let w = abs(maxX - minX), hgt = abs(maxY - minY)
            if w / aspect > hgt {
                let nh = w / aspect
                if h == .topLeft || h == .topRight { minY = maxY - nh } else { maxY = minY + nh }
            } else {
                let nw = hgt * aspect
                if h == .topLeft || h == .bottomLeft { minX = maxX - nw } else { maxX = minX + nw }
            }
        }
        return CGRect(x: min(minX, maxX), y: min(minY, maxY), width: abs(maxX - minX), height: abs(maxY - minY))
    }

    /// Spec after dragging a handle of an editable shape.
    static func adjustedSpec(_ spec: ShapeSpec, handle h: Handle, to p: CGPoint, shift: Bool) -> ShapeSpec {
        var s = spec
        switch h {
        case .start, .end:
            guard s.points.count >= 2 else { return s }
            let i = h == .start ? 0 : 1
            let other = s.points[1 - i]
            s.points[i] = shift ? constrainTo45(from: other, to: p) : p
        case .rotate:
            let c = spec.center
            var angle = atan2(p.y - c.y, p.x - c.x) + .pi / 2
            if shift { angle = (angle / (.pi / 12)).rounded() * (.pi / 12) }
            s.rotation = angle
        default:
            // Resize in the shape's rotated frame, keeping the opposite side fixed.
            let c = spec.center
            let theta = spec.rotation
            let local = CGPoint(x: p.x - c.x, y: p.y - c.y).applying(CGAffineTransform(rotationAngle: -theta))
            let lp = CGPoint(x: local.x + c.x, y: local.y + c.y)
            let nr = resizedRect(spec.rect.standardized, handle: h, to: lp, keepAspect: shift)
            let nc = CGPoint(x: nr.midX - c.x, y: nr.midY - c.y).applying(CGAffineTransform(rotationAngle: theta))
            s.rect = CGRect(x: c.x + nc.x - nr.width / 2, y: c.y + nc.y - nr.height / 2, width: nr.width, height: nr.height)
        }
        return s
    }

    // MARK: Shapes

    func applyStyle(to edit: inout ShapeEdit) {
        edit.spec.outline = settings.outline
        edit.spec.fill = settings.fill
        edit.spec.lineWidth = settings.shapeSize
        edit.spec.outlineColor = edit.swapped ? settings.secondary : settings.primary
        edit.spec.fillColor = edit.swapped ? settings.primary : settings.secondary
    }

    func shapeContains(_ p: CGPoint) -> Bool {
        guard let s = shapeEdit?.spec else { return false }
        if s.kind == .line, s.points.count >= 2 {
            return distance(p, toSegment: s.points[0], s.points[1]) <= max(tolerance, s.lineWidth / 2 + 2)
        }
        if !s.kind.isBoxShape {
            return s.path.boundingBoxOfPath.insetBy(dx: -tolerance, dy: -tolerance).contains(p)
        }
        let c = s.center
        let local = CGPoint(x: p.x - c.x, y: p.y - c.y).applying(CGAffineTransform(rotationAngle: -s.rotation))
        return s.rect.standardized.insetBy(dx: -tolerance, dy: -tolerance).contains(CGPoint(x: local.x + c.x, y: local.y + c.y))
    }

    func distance(_ p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> Double {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0 else { return p.distance(to: a) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return p.distance(to: CGPoint(x: a.x + t * dx, y: a.y + t * dy))
    }

    func shapeDown(_ e: PointerEvent) {
        let p = e.location
        if var edit = shapeEdit {
            switch edit.phase {
            case .curveBend(let n):
                drag = .curveBend(n)
                if edit.spec.points.count == 4 {
                    if n == 1 {
                        edit.spec.points[1] = p
                        edit.spec.points[2] = p
                    } else {
                        edit.spec.points[2] = p
                    }
                    shapeEdit = edit
                    renderShapePreview()
                }
                return
            case .polygon:
                let first = edit.spec.points[0]
                if e.clickCount >= 2 || (edit.spec.points.count > 2 && p.distance(to: first) <= tolerance) {
                    if e.clickCount >= 2, edit.spec.points.count > 3,
                        edit.spec.points[edit.spec.points.count - 1].distance(to: edit.spec.points[edit.spec.points.count - 2]) <= tolerance
                    {
                        edit.spec.points.removeLast()
                    }
                    edit.spec.closed = true
                    shapeEdit = edit
                    renderShapePreview()
                    commitShape()
                    return
                }
                let prev = edit.spec.points[edit.spec.points.count - 1]
                edit.spec.points.append(e.shift ? constrainTo45(from: prev, to: p) : p)
                shapeEdit = edit
                drag = .polygonEdge
                renderShapePreview()
                return
            case .editing:
                if let h = handle(at: p) {
                    drag = .shapeHandle(h, spec: edit.spec)
                    return
                }
                if shapeContains(p) {
                    drag = .shapeMove(start: p, spec: edit.spec)
                    return
                }
                commitShape()
            case .creating:
                commitShape()
            }
        }
        commitFloating()
        clearSelection()
        let kind = settings.shape
        var spec = ShapeSpec(kind: kind)
        switch kind {
        case .line: spec.points = [p, p]
        case .curve: spec.points = [p, p, p, p]
        case .polygon:
            spec.points = [p, p]
            spec.closed = false
        default: spec.rect = CGRect(origin: p, size: .zero)
        }
        var edit = ShapeEdit(spec: spec, phase: .creating, swapped: e.button == .secondary)
        applyStyle(to: &edit)
        shapeEdit = edit
        drag = .shapeCreate(start: p)
    }

    func shapeCreateDrag(_ start: CGPoint, _ e: PointerEvent) {
        guard var s = shapeEdit?.spec else { return }
        let p = e.location
        switch s.kind {
        case .line:
            s.points = [start, e.shift ? constrainTo45(from: start, to: p) : p]
        case .curve:
            let q = e.shift ? constrainTo45(from: start, to: p) : p
            s.points = [start, start, q, q]
        case .polygon:
            s.points = [start, e.shift ? constrainTo45(from: start, to: p) : p]
        default:
            let q = e.shift ? constrainToSquare(from: start, to: p) : p
            s.rect = CGRect(x: min(start.x, q.x), y: min(start.y, q.y), width: abs(q.x - start.x), height: abs(q.y - start.y))
        }
        updateShape(s)
    }

    func shapeCreateEnd(_ e: PointerEvent) {
        guard var edit = shapeEdit else { return }
        let s = edit.spec
        let degenerate: Bool
        if s.kind.isBoxShape {
            degenerate = s.rect.width < 1 && s.rect.height < 1
        } else {
            degenerate = s.points.count >= 2 && s.points[0].distance(to: s.points[s.points.count - 1]) < 1
        }
        if degenerate {
            cancelPendingInteraction()
            return
        }
        switch s.kind {
        case .curve: edit.phase = .curveBend(1)
        case .polygon: edit.phase = .polygon
        default: edit.phase = .editing
        }
        shapeEdit = edit
        overlayChanged()
    }

    func updateShape(_ spec: ShapeSpec) {
        guard var edit = shapeEdit, edit.spec != spec else { return }
        edit.spec = spec
        shapeEdit = edit
        renderShapePreview()
    }

    /// Renders the editable shape into the floating slot so it composites above the layer.
    func renderShapePreview() {
        guard let edit = shapeEdit else { return }
        let old = document.floating?.frame ?? .zero
        if let (bitmap, area) = ShapeRenderer.render(edit.spec, canvas: document.bounds) {
            document.floating = FloatingImage(source: bitmap, frame: area, origin: .shape)
        } else {
            document.floating = nil
        }
        invalidate(old.union(document.floating?.frame ?? .zero))
        overlayChanged()
    }

    /// Commits the shape being edited into the active layer.
    public func commitShape() {
        guard let edit = shapeEdit else { return }
        shapeEdit = nil
        if case .shapeCreate = drag { drag = .none }
        guard let f = document.floating, f.origin == .shape else {
            overlayChanged()
            return
        }
        let layer = document.activeLayer
        let backup = makeBackup(of: layer)
        layer.bitmap.blend(f.source, at: f.frame.origin)
        document.floating = nil
        pushPatch(edit.spec.kind.displayName, layer: layer, rect: f.frame, backup: backup)
        invalidate(f.frame)
        overlayChanged()
    }

    // MARK: Text

    func textDown(_ e: PointerEvent) {
        let p = e.location
        if let t = textEdit {
            if let h = boxHandle(at: p, rect: t.rect) {
                drag = .textHandle(h, rect: t.rect)
                return
            }
            if t.rect.insetBy(dx: -tolerance, dy: -tolerance).contains(p) {
                drag = .textMove(start: p, rect: t.rect)
                return
            }
            commitText()
            return
        }
        commitFloating()
        clearSelection()
        textEdit = TextEdit(rect: CGRect(origin: p, size: .zero), text: "")
        drag = .textCreate(start: p)
        overlayChanged()
    }

    public func updateText(_ text: String) {
        guard textEdit != nil, textEdit?.text != text else { return }
        textEdit?.text = text
    }

    public func updateTextRect(_ rect: CGRect) {
        guard textEdit != nil else { return }
        textEdit?.rect = rect
        overlayChanged()
    }

    /// Renders the text box into the active layer.
    public func commitText() {
        guard let t = textEdit else { return }
        textEdit = nil
        if case .textCreate = drag { drag = .none }
        defer { overlayChanged() }
        guard !t.text.isEmpty || settings.textStyle.fillBackground else { return }
        let rect = PixelRect(enclosing: t.rect)
        guard !rect.isEmpty else { return }
        let bitmap = TextRenderer.render(t.text, style: settings.textStyle, color: settings.primary, background: settings.secondary, size: rect.size)
        let layer = document.activeLayer
        let backup = makeBackup(of: layer)
        layer.bitmap.blend(bitmap, at: rect.origin)
        pushPatch("Text", layer: layer, rect: rect, backup: backup)
        invalidate(rect)
    }

    // MARK: Cursor

    public func cursorHint(at p: CGPoint) -> CursorHint {
        switch tool {
        case .pencil: return .pencil
        case .fill: return .fill
        case .colorPicker: return .picker
        case .magnifier: return .zoom
        case .eraser: return .brush(diameter: settings.eraserSize, square: true)
        case .brush:
            return settings.brush == .airbrush ? .crosshair : .brush(diameter: settings.brushSize, square: false)
        case .text:
            if let t = textEdit {
                if let h = boxHandle(at: p, rect: t.rect) { return .resize(h) }
                if t.rect.insetBy(dx: -tolerance, dy: -tolerance).contains(p) { return .move }
            }
            return .text
        case .shape:
            if shapeEdit?.phase == .editing {
                if let h = handle(at: p) { return h == .rotate ? .rotate : .resize(h) }
                if shapeContains(p) { return .move }
            }
            return .crosshair
        case .select:
            if let h = handle(at: p) { return .resize(h) }
            if let f = document.floating, f.frame.cgRect.contains(p) { return .move }
            if let s = document.selection, s.contains(PixelPoint(p)) { return .move }
            return .crosshair
        }
    }
}
