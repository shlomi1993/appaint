import AppKit
import AppaintCore
import QuartzCore

/// Clip view that centers the document when it's smaller than the viewport, as Paint does.
final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let doc = documentView else { return rect }
        if doc.frame.width < rect.width { rect.origin.x = (doc.frame.width - rect.width) / 2 }
        if doc.frame.height < rect.height { rect.origin.y = (doc.frame.height - rect.height) / 2 }
        return rect
    }
}

/// The canvas: a flipped document view sized to `canvas × zoom + margins`. Pixels are shown as
/// 256×256 tiles (CALayers holding CGImages of the composite) that the GPU scales, with nearest
/// neighbor filtering above 100% so pixels stay crisp.
final class CanvasView: NSView {
    weak var model: EditorModel?
    weak var overlay: CanvasOverlayView?
    weak var horizontalRuler: RulerView?
    weak var verticalRuler: RulerView?

    static let margin: CGFloat = 32
    static let tileSize = 256

    private let tilesHost = NSView()
    private let tilesRoot = CALayer()
    private let checkerLayer = CALayer()
    private var tiles: [Int: CALayer] = [:]
    private var tileColumns = 0
    private var dirtyTiles = Set<Int>()
    private var displayLink: CADisplayLink?
    private var textView: CanvasTextView?
    private var airbrushTimer: Timer?
    private var trackingArea: NSTrackingArea?
    private var lastPressure: Double = 1
    private var activeButton: PointerButton?

    /// Canvas resize drag (Paint's handles on the canvas edges).
    private(set) var canvasResizeHandle: Handle?
    private(set) var canvasResizePreview: PixelSize?
    /// Where the resize drag started, in canvas pixels, so the edge moves by the drag distance
    /// instead of jumping to the cursor (the handle sits a few points outside the edge).
    private var canvasResizeStart: CGPoint = .zero

    var zoom: CGFloat { CGFloat(model?.zoom ?? 1) }
    var canvasSize: PixelSize { model?.document.size ?? PixelSize(width: 1, height: 1) }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { false }

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        wantsLayer = true
        tilesHost.layer = tilesRoot
        tilesHost.wantsLayer = true
        tilesRoot.masksToBounds = false
        tilesHost.autoresizingMask = []
        addSubview(tilesHost)

        checkerLayer.backgroundColor = Self.checkerColor
        checkerLayer.shadowColor = NSColor.black.cgColor
        checkerLayer.shadowOpacity = 0.25
        checkerLayer.shadowRadius = 6
        checkerLayer.shadowOffset = CGSize(width: 0, height: 2)
        tilesRoot.addSublayer(checkerLayer)

        registerForDraggedTypes([.fileURL, .png, .tiff])
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Canvas")
        setAccessibilityIdentifier("canvas")
        setAccessibilityHelp("Drawing area. Use the toolbar to pick a tool.")
        rebuildAll()
    }

    /// Spoken summary of the image, e.g. "1152 by 648 pixels, 2 layers, Layer 2 active".
    override func accessibilityValue() -> Any? {
        guard let doc = model?.editor.document else { return nil }
        let layers = doc.layers.count == 1 ? "1 layer" : "\(doc.layers.count) layers"
        return "\(doc.size.width) by \(doc.size.height) pixels, \(layers), \(doc.activeLayer.name) active"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    static let checkerColor: CGColor = {
        let size = 16
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            NSColor(white: 1, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: size, height: size).fill()
            NSColor(white: 0.8, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: size / 2, height: size / 2).fill()
            NSRect(x: size / 2, y: size / 2, width: size / 2, height: size / 2).fill()
            return true
        }
        return NSColor(patternImage: img).cgColor
    }()

    // MARK: Geometry

    var canvasRectInView: CGRect {
        CGRect(x: Self.margin, y: Self.margin, width: CGFloat(canvasSize.width) * zoom, height: CGFloat(canvasSize.height) * zoom)
    }

    func viewToCanvas(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - Self.margin) / zoom, y: (p.y - Self.margin) / zoom)
    }

    func canvasToView(_ p: CGPoint) -> CGPoint {
        CGPoint(x: p.x * zoom + Self.margin, y: p.y * zoom + Self.margin)
    }

    func canvasRectToView(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX * zoom + Self.margin, y: r.minY * zoom + Self.margin, width: r.width * zoom, height: r.height * zoom)
    }

    /// Top-left canvas pixel that's visible (paste target).
    var visibleCanvasOrigin: PixelPoint {
        let v = viewToCanvas(visibleRect.origin)
        return PixelPoint(x: max(0, Int(v.x.rounded(.up))), y: max(0, Int(v.y.rounded(.up))))
    }

    // MARK: Layout and tiles

    func updateFrameSize() {
        let size = NSSize(
            width: CGFloat(canvasSize.width) * zoom + 2 * Self.margin, height: CGFloat(canvasSize.height) * zoom + 2 * Self.margin)
        if frame.size != size { setFrameSize(size) }
        tilesHost.frame = bounds
    }

    /// Recreates every tile (after a size change, undo of a canvas operation, layer changes).
    func rebuildAll() {
        guard let model else { return }
        updateFrameSize()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let size = model.document.size
        tileColumns = (size.width + Self.tileSize - 1) / Self.tileSize
        let rows = (size.height + Self.tileSize - 1) / Self.tileSize
        let wanted = Set((0..<(tileColumns * rows)))
        for (k, l) in tiles where !wanted.contains(k) {
            l.removeFromSuperlayer()
            tiles[k] = nil
        }
        for k in wanted where tiles[k] == nil {
            let l = CALayer()
            l.isOpaque = false
            l.edgeAntialiasingMask = []
            l.contentsGravity = .resize
            tilesRoot.addSublayer(l)
            tiles[k] = l
        }
        dirtyTiles = wanted
        layoutTiles()
        flushTiles()
        CATransaction.commit()
    }

    private func tileRect(_ key: Int) -> PixelRect {
        let col = key % max(1, tileColumns), row = key / max(1, tileColumns)
        let r = PixelRect(x: col * Self.tileSize, y: row * Self.tileSize, width: Self.tileSize, height: Self.tileSize)
        return r.intersection(canvasSize.bounds)
    }

    /// The tile host is layer-hosting, so its sublayers use bottom-left geometry: convert from
    /// this view's flipped coordinates.
    private func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: tilesHost.bounds.height - r.maxY, width: r.width, height: r.height)
    }

    /// Positions tiles and the checkerboard for the current zoom, snapping edges to device
    /// pixels so neighbors never leave hairline gaps.
    func layoutTiles() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = window?.backingScaleFactor ?? 2
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let filter: CALayerContentsFilter = zoom >= 1 ? .nearest : .linear
        for (k, l) in tiles {
            let r = tileRect(k)
            let x0 = snap(Self.margin + CGFloat(r.minX) * zoom), y0 = snap(Self.margin + CGFloat(r.minY) * zoom)
            let x1 = snap(Self.margin + CGFloat(r.maxX) * zoom), y1 = snap(Self.margin + CGFloat(r.maxY) * zoom)
            l.frame = flip(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
            l.magnificationFilter = filter
            l.minificationFilter = .linear
        }
        let canvas = canvasRectInView
        checkerLayer.frame = flip(CGRect(x: snap(canvas.minX), y: snap(canvas.minY), width: snap(canvas.width), height: snap(canvas.height)))
        checkerLayer.shadowPath = CGPath(rect: checkerLayer.bounds, transform: nil)
        CATransaction.commit()
    }

    func canvasPixelsChanged(_ rect: PixelRect) {
        guard tileColumns > 0, !rect.isEmpty else { return }
        let ts = Self.tileSize
        let c0 = max(0, rect.minX / ts), c1 = (rect.maxX - 1) / ts
        let r0 = max(0, rect.minY / ts), r1 = (rect.maxY - 1) / ts
        guard c1 >= c0, r1 >= r0 else { return }
        for row in r0...r1 {
            for col in c0...min(c1, tileColumns - 1) { dirtyTiles.insert(row * tileColumns + col) }
        }
        scheduleFlush()
    }

    private func scheduleFlush() {
        if displayLink == nil {
            let link = displayLink(target: self, selector: #selector(displayLinkFired))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        displayLink?.isPaused = false
    }

    @objc private func displayLinkFired(_ link: CADisplayLink) {
        flushTiles()
        if dirtyTiles.isEmpty { link.isPaused = true }
    }

    /// Uploads dirty tiles from the composite.
    func flushTiles() {
        guard let model, !dirtyTiles.isEmpty else { return }
        let composite = model.editor.composite.bitmap
        guard composite.size == model.document.size else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for k in dirtyTiles {
            guard let l = tiles[k] else { continue }
            l.contents = composite.makeImage(of: tileRect(k))
        }
        dirtyTiles.removeAll()
        CATransaction.commit()
    }

    func documentStructureChanged() {
        if tileColumns != (canvasSize.width + Self.tileSize - 1) / Self.tileSize || frame.size != expectedFrameSize {
            rebuildAll()
            notifyGeometryChanged()
        } else {
            canvasPixelsChanged(canvasSize.bounds)
        }
        syncTextView()
        overlay?.needsDisplay = true
    }

    private var expectedFrameSize: NSSize {
        NSSize(width: CGFloat(canvasSize.width) * zoom + 2 * Self.margin, height: CGFloat(canvasSize.height) * zoom + 2 * Self.margin)
    }

    func overlayChanged() {
        overlay?.needsDisplay = true
        syncTextView()
    }

    func toolChanged() {
        window?.invalidateCursorRects(for: self)
        overlay?.needsDisplay = true
        syncTextView()
        if let p = lastMouseCanvasPoint { updateCursor(at: p) }
    }

    private func notifyGeometryChanged() {
        overlay?.needsDisplay = true
        horizontalRuler?.needsDisplay = true
        verticalRuler?.needsDisplay = true
    }

    // MARK: Zoom

    /// Sets the zoom keeping `anchor` (canvas point; default: the visible center) in place.
    func setZoom(_ z: CGFloat, anchor: CGPoint?) {
        guard let model, let clip = enclosingScrollView?.contentView else { return }
        let visible = clip.documentVisibleRect
        let anchorCanvas = anchor ?? viewToCanvas(CGPoint(x: visible.midX, y: visible.midY))
        let anchorView = canvasToView(anchorCanvas)
        let offset = CGPoint(x: anchorView.x - visible.minX, y: anchorView.y - visible.minY)
        model.zoom = Double(z)
        updateFrameSize()
        layoutTiles()
        let newAnchor = canvasToView(anchorCanvas)
        clip.scroll(to: CGPoint(x: newAnchor.x - offset.x, y: newAnchor.y - offset.y))
        enclosingScrollView?.reflectScrolledClipView(clip)
        syncTextView()
        notifyGeometryChanged()
        if let p = lastMouseCanvasPoint { updateCursor(at: p) }
    }

    /// Fit to window: the whole canvas visible.
    func zoomToFit(maxZoom: CGFloat = 16) {
        guard let scroll = enclosingScrollView else { return }
        let avail = scroll.contentSize
        let zx = (avail.width - 2 * Self.margin) / CGFloat(canvasSize.width)
        let zy = (avail.height - 2 * Self.margin) / CGFloat(canvasSize.height)
        let z = max(EditorModel.zoomRange.lowerBound, min(Double(maxZoom), Double(min(zx, zy))))
        setZoom(CGFloat(z), anchor: CGPoint(x: CGFloat(canvasSize.width) / 2, y: CGFloat(canvasSize.height) / 2))
    }

    override func magnify(with event: NSEvent) {
        guard let model else { return }
        let p = viewToCanvas(convert(event.locationInWindow, from: nil))
        let z = min(EditorModel.zoomRange.upperBound, max(EditorModel.zoomRange.lowerBound, model.zoom * (1 + Double(event.magnification))))
        setZoom(CGFloat(z), anchor: p)
    }

    override func scrollWheel(with event: NSEvent) {
        guard event.modifierFlags.contains(.command), let model else {
            super.scrollWheel(with: event)
            return
        }
        let p = viewToCanvas(convert(event.locationInWindow, from: nil))
        if event.hasPreciseScrollingDeltas {
            let z = model.zoom * exp(Double(event.scrollingDeltaY) * 0.01)
            setZoom(CGFloat(min(EditorModel.zoomRange.upperBound, max(EditorModel.zoomRange.lowerBound, z))), anchor: p)
        } else if event.scrollingDeltaY != 0 {
            model.zoomStep(event.scrollingDeltaY > 0 ? 1 : -1, around: p)
        }
    }

    // MARK: Mouse

    private var lastMouseCanvasPoint: CGPoint?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = trackingArea { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect, .cursorUpdate], owner: self)
        addTrackingArea(t)
        trackingArea = t
    }

    private func pointerEvent(_ event: NSEvent, button: PointerButton) -> PointerEvent {
        let p = viewToCanvas(convert(event.locationInWindow, from: nil))
        let isTablet = event.subtype == .tabletPoint
        var pressure = 1.0
        if isTablet {
            pressure = Double(event.pressure)
        } else if model?.settings.trackpadPressure == true {
            pressure = lastPressure
        }
        let flags = event.modifierFlags
        return PointerEvent(
            p, button: button, pressure: pressure, isTablet: isTablet, shift: flags.contains(.shift), option: flags.contains(.option),
            command: flags.contains(.command), clickCount: event.clickCount)
    }

    private func updateStatus(_ p: CGPoint) {
        lastMouseCanvasPoint = p
        guard let model else { return }
        let px = PixelPoint(p)
        model.status.cursor = model.document.bounds.contains(px) ? px : nil
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        // Control-click paints with the secondary color, like a right click.
        let button: PointerButton = event.modifierFlags.contains(.control) ? .secondary : .primary
        down(event, button: button)
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        down(event, button: .secondary)
    }

    private func down(_ event: NSEvent, button: PointerButton) {
        guard let model else { return }
        if let active = activeButton {
            // A second button pressed mid-drag is ignored, as in Paint. The same button going
            // down again means its mouse-up never arrived (an alert or a system gesture took
            // it): finish the old interaction instead of ignoring clicks from now on.
            guard active == button else { return }
            up(event)
        }
        // Trackpad pressure: start from this click's pressure, not where the last stroke ended.
        lastPressure = event.pressure > 0 ? Double(event.pressure) : 1
        let viewPoint = convert(event.locationInWindow, from: nil)
        if let h = canvasHandle(at: viewPoint), model.editor.shapeEdit == nil, model.editor.textEdit == nil {
            model.editor.commitPending()
            canvasResizeHandle = h
            canvasResizePreview = model.document.size
            canvasResizeStart = viewToCanvas(viewPoint)
            activeButton = button
            return
        }
        activeButton = button
        let e = pointerEvent(event, button: button)
        updateStatus(e.location)
        model.editor.pointerDown(e)
        if model.editor.tool == .brush && model.settings.brush == .airbrush {
            airbrushTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.model?.editor.tick() }
            }
            RunLoop.main.add(airbrushTimer!, forMode: .eventTracking)
        }
        if model.editor.tool == .text, model.editor.textEdit == nil { window?.makeFirstResponder(self) }
    }

    override func mouseDragged(with event: NSEvent) { drag(event) }
    override func rightMouseDragged(with event: NSEvent) { drag(event) }

    private func drag(_ event: NSEvent) {
        guard let model, let button = activeButton else { return }
        if let h = canvasResizeHandle {
            let p = viewToCanvas(convert(event.locationInWindow, from: nil))
            let dx = p.x - canvasResizeStart.x, dy = p.y - canvasResizeStart.y
            var size = model.document.size
            if h == .right || h == .bottomRight { size.width = max(1, Int((Double(size.width) + dx).rounded())) }
            if h == .bottom || h == .bottomRight { size.height = max(1, Int((Double(size.height) + dy).rounded())) }
            size.width = min(size.width, AppaintCore.Document.maxDimension)
            size.height = min(size.height, AppaintCore.Document.maxDimension)
            canvasResizePreview = size
            model.status.selectionSize = size
            overlay?.needsDisplay = true
            return
        }
        let e = pointerEvent(event, button: button)
        updateStatus(e.location)
        model.editor.pointerDragged(e)
        autoscroll(with: event)
    }

    override func mouseUp(with event: NSEvent) { up(event) }
    override func rightMouseUp(with event: NSEvent) { up(event) }

    private func up(_ event: NSEvent) {
        guard let model, let button = activeButton else { return }
        activeButton = nil
        airbrushTimer?.invalidate()
        airbrushTimer = nil
        if canvasResizeHandle != nil {
            let size = canvasResizePreview
            canvasResizeHandle = nil
            canvasResizePreview = nil
            model.status.selectionSize = nil
            overlay?.needsDisplay = true
            if let size { model.editor.resizeCanvas(to: size) }
            return
        }
        let e = pointerEvent(event, button: button)
        model.editor.pointerUp(e)
        if model.editor.textEdit != nil { syncTextView(focus: true) }
        updateCursor(at: e.location)
    }

    override func mouseMoved(with event: NSEvent) {
        let p = viewToCanvas(convert(event.locationInWindow, from: nil))
        updateStatus(p)
        updateCursor(at: p)
        overlay?.brushPreviewPoint = p
    }

    override func mouseExited(with event: NSEvent) {
        model?.status.cursor = nil
        lastMouseCanvasPoint = nil
        overlay?.brushPreviewPoint = nil
    }

    override func pressureChange(with event: NSEvent) {
        lastPressure = Double(event.pressure)
    }

    override func cursorUpdate(with event: NSEvent) {
        updateCursor(at: viewToCanvas(convert(event.locationInWindow, from: nil)))
    }

    func updateCursor(at p: CGPoint) {
        guard let model else { return }
        if let h = canvasHandle(at: canvasToView(p)) {
            CursorFactory.resize(h).set()
            return
        }
        CursorFactory.cursor(for: model.editor.cursorHint(at: p), zoom: zoom).set()
    }

    /// The canvas resize handle near `viewPoint`.
    func canvasHandle(at viewPoint: CGPoint) -> Handle? {
        guard model?.editor.isDragging == false else { return nil }
        for (h, p) in canvasHandlePositions() where abs(p.x - viewPoint.x) <= 5 && abs(p.y - viewPoint.y) <= 5 {
            return h
        }
        return nil
    }

    func canvasHandlePositions() -> [(Handle, CGPoint)] {
        let r = canvasRectInView
        return [
            (.right, CGPoint(x: r.maxX + 4, y: r.midY)), (.bottom, CGPoint(x: r.midX, y: r.maxY + 4)),
            (.bottomRight, CGPoint(x: r.maxX + 4, y: r.maxY + 4)),
        ]
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        guard let model else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let step = flags.contains(.shift) ? 10 : 1
        switch Int(event.keyCode) {
        case 53:
            model.editor.escape()  // Esc
            return
        case 36, 76:  // Return, Enter
            model.editor.commitPending()
            return
        case 51, 117:  // Delete, Forward delete
            model.editor.deleteSelection()
            return
        case 123:
            model.editor.nudge(dx: -step, dy: 0)
            return
        case 124:
            model.editor.nudge(dx: step, dy: 0)
            return
        case 125:
            model.editor.nudge(dx: 0, dy: step)
            return
        case 126:
            model.editor.nudge(dx: 0, dy: -step)
            return
        default:
            break
        }
        guard flags.isDisjoint(with: [.command, .control, .option]), let chars = event.charactersIgnoringModifiers?.lowercased(), let c = chars.first
        else {
            super.keyDown(with: event)
            return
        }
        switch c {
        case "[": model.editor.setSize(model.editor.currentSize - 1)
        case "]": model.editor.setSize(model.editor.currentSize + 1)
        case "x": model.editor.swapColors()
        case "s":
            if model.editor.tool == .select {
                model.editor.setSelectionMode(model.settings.selectionMode == .rectangle ? .freeform : .rectangle)
            } else {
                model.editor.setTool(.select)
            }
        default:
            if let tool = ToolKind.allCases.first(where: { $0.shortcutKey == c }) {
                model.editor.setTool(tool)
            } else {
                super.keyDown(with: event)
            }
        }
    }

    // MARK: Text tool

    /// Shows, moves or removes the in-place text editor to match the editor's text box.
    func syncTextView(focus: Bool = false) {
        guard let model else { return }
        guard let edit = model.editor.textEdit, edit.rect.width > 0, edit.rect.height > 0, !model.editor.isDragging || textView != nil
        else {
            if let tv = textView, model.editor.textEdit == nil {
                tv.removeFromSuperview()
                textView = nil
                window?.makeFirstResponder(self)
            }
            return
        }
        let tv: CanvasTextView
        if let existing = textView {
            tv = existing
        } else {
            tv = CanvasTextView(frame: .zero)
            tv.onTextChange = { [weak self] text in self?.model?.editor.updateText(text) }
            addSubview(tv)
            textView = tv
        }
        tv.frame = canvasRectToView(edit.rect)
        tv.setBoundsSize(edit.rect.size)
        tv.apply(style: model.settings.textStyle, color: model.settings.primary, background: model.settings.secondary)
        if tv.string != edit.text { tv.string = edit.text }
        if focus || window?.firstResponder !== tv { if focus { window?.makeFirstResponder(tv) } }
    }

    // MARK: Document actions

    // Save commands travel the responder chain past the canvas (or its text box) on their way to
    // the document. Commit an open text box first, as Paint does: the saved file otherwise
    // misses the text while the window shows as saved.
    @objc func saveDocument(_ sender: Any?) { commitPendingThen { $0.save(sender) } }
    @objc func saveDocumentAs(_ sender: Any?) { commitPendingThen { $0.saveAs(sender) } }
    @objc func saveDocumentTo(_ sender: Any?) { commitPendingThen { $0.saveTo(sender) } }
    @objc func duplicateDocument(_ sender: Any?) { commitPendingThen { $0.duplicate(sender) } }

    private func commitPendingThen(_ action: (NSDocument) -> Void) {
        guard activeButton == nil else { return }
        model?.editor.commitPending()
        if let document = model?.hostDocument ?? window.flatMap({ NSDocumentController.shared.document(for: $0) }) {
            action(document)
        }
    }

    // MARK: Drag and drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self, NSImage.self], options: nil) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let model, let bitmap = Pasteboard.readBitmap(from: sender.draggingPasteboard) else { return false }
        // Dropping onto the canvas pastes at the drop point (Paint opens dropped files; on macOS
        // dropping on the Dock icon or the title bar opens them as new documents).
        let p = viewToCanvas(convert(sender.draggingLocation, from: nil))
        model.paste(bitmap, at: PixelPoint(x: max(0, Int(p.x)), y: max(0, Int(p.y))))
        window?.makeFirstResponder(self)
        return true
    }
}

/// The in-place editor for the Text tool. Its bounds are in canvas pixels and its frame in view
/// points, so text scales with the zoom.
final class CanvasTextView: NSTextView {
    var onTextChange: ((String) -> Void)?

    override init(frame frameRect: NSRect) {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: frameRect.width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        container.widthTracksTextView = true
        layout.addTextContainer(container)
        super.init(frame: frameRect, textContainer: container)
        isRichText = false
        allowsUndo = true
        textContainerInset = .zero
        isVerticallyResizable = false
        isHorizontallyResizable = false
        drawsBackground = false
        focusRingType = .none
        setAccessibilityLabel("Text box")
    }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func didChangeText() {
        super.didChangeText()
        onTextChange?(string)
    }

    func apply(style: TextStyle, color: RGBA8, background: RGBA8) {
        let font = style.ctFont() as NSFont
        let para = NSMutableParagraphStyle()
        switch style.alignment {
        case .left: para.alignment = .left
        case .center: para.alignment = .center
        case .right: para.alignment = .right
        }
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: NSColor(cgColor: color.cgColor) ?? .black, .paragraphStyle: para,
        ]
        if style.underline { attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if style.strikethrough { attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        typingAttributes = attrs
        if let storage = textStorage, storage.length > 0 {
            storage.beginEditing()
            storage.setAttributes(attrs, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }
        insertionPointColor = NSColor(cgColor: color.cgColor) ?? .black
        drawsBackground = style.fillBackground
        backgroundColor = NSColor(cgColor: background.cgColor) ?? .white
        textContainer?.containerSize = NSSize(width: bounds.width, height: .greatestFiniteMagnitude)
    }
}
