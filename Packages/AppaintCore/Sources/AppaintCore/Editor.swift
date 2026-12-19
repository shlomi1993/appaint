import CoreGraphics
import Foundation

/// The UI-independent editing engine: a document, its history, the current tool and settings,
/// and every operation Paint offers. Views forward pointer events and commands to it and redraw
/// when it reports changes.
public final class Editor {
    public private(set) var document: Document
    public let history: History
    public private(set) var composite: CompositeCache

    public var settings = ToolSettings() {
        didSet {
            guard settings != oldValue else { return }
            settingsDidChange(from: oldValue)
            onChange?(.settings)
        }
    }

    public internal(set) var tool: ToolKind = .pencil
    var previousTool: ToolKind = .pencil

    /// Current zoom (screen points per canvas pixel), used to size hit-test tolerances.
    public var viewScale: Double = 1

    /// Background color used when the canvas grows (bottom layer only).
    public var canvasFill: RGBA8 { settings.secondary }

    public var onChange: ((EditorChange) -> Void)?
    public var onHistory: ((HistoryEvent) -> Void)?
    public var onZoomRequest: ((ZoomRequest) -> Void)?

    // MARK: Interaction state

    var backupBuffer: Bitmap?
    var scratchBuffer: Bitmap?
    var stroke: StrokeSession?
    var strokeName = "Brush stroke"

    /// Layer pixels saved when a floating image was created, for its undo patch.
    var floatBackup: Bitmap?
    /// Where the selection was lifted from (the hole), if it came from the canvas.
    var liftRect: PixelRect?
    var liftedSelection: Selection?
    /// Free-form outline of the floating image in source coordinates.
    public private(set) var floatingOutline: CGPath?

    public internal(set) var shapeEdit: ShapeEdit?
    public internal(set) var textEdit: TextEdit?
    /// Rubber band while dragging a rectangle selection.
    public internal(set) var marquee: CGRect?
    /// Lasso points while dragging a free-form selection.
    public internal(set) var lasso: [CGPoint] = []

    var drag: DragState = .none

    enum DragState {
        case none
        case stroke
        case marquee(start: CGPoint)
        case lasso
        case moveFloating(start: CGPoint, origin: PixelRect)
        case resizeFloating(Handle, start: PixelRect)
        case shapeCreate(start: CGPoint)
        case shapeMove(start: CGPoint, spec: ShapeSpec)
        case shapeHandle(Handle, spec: ShapeSpec)
        case curveBend(Int)
        case polygonEdge
        case textCreate(start: CGPoint)
        case textMove(start: CGPoint, rect: CGRect)
        case textHandle(Handle, rect: CGRect)
        case picker
    }

    public init(document: Document = Document(), historyLimit: Int = 1 << 30) {
        self.document = document
        history = History(byteLimit: historyLimit)
        composite = CompositeCache(document: document)
    }

    /// Replaces the document (e.g. after opening a file) and clears history.
    public func replaceDocument(_ document: Document) {
        resetInteraction()
        self.document = document
        composite = CompositeCache(document: document)
        history.removeAll()
        backupBuffer = nil
        scratchBuffer = nil
        onChange?(.structure)
    }

    // MARK: Invalidation

    func invalidate(_ rect: PixelRect) {
        let r = composite.update(rect)
        if !r.isEmpty { onChange?(.pixels(r)) }
    }

    func invalidateStructure() {
        composite.updateAll()
        onChange?(.structure)
    }

    func overlayChanged() {
        onChange?(.overlay)
    }

    // MARK: Buffers

    /// A full-size copy of `layer`'s pixels (reused buffer).
    func makeBackup(of layer: Layer) -> Bitmap {
        if backupBuffer?.size != layer.bitmap.size { backupBuffer = Bitmap(size: layer.bitmap.size) }
        backupBuffer!.copyPixels(from: layer.bitmap)
        return backupBuffer!
    }

    var scratch: Bitmap {
        if scratchBuffer?.size != document.size { scratchBuffer = Bitmap(size: document.size) }
        return scratchBuffer!
    }

    var freshBackupBuffer: Bitmap {
        if backupBuffer?.size != document.size { backupBuffer = Bitmap(size: document.size) }
        return backupBuffer!
    }

    // MARK: History

    func push(_ command: HistoryCommand) {
        history.push(command)
        onHistory?(.pushed(command))
    }

    /// Records a pixel edit of the active layer compared to `backup`.
    func pushPatch(_ name: String, layer: Layer, rect: PixelRect, backup: Bitmap) {
        let r = rect.intersection(layer.bitmap.bounds)
        guard !r.isEmpty, !pixelsEqual(layer.bitmap, backup, in: r) else { return }
        if let patch = PixelPatch(name: name, layer: layer, rect: r, backup: backup) { push(patch) }
    }

    func pixelsEqual(_ a: Bitmap, _ b: Bitmap, in r: PixelRect) -> Bool {
        for y in r.minY..<r.maxY {
            let o = y * a.width + r.x
            if memcmp(a.pixels + o, b.pixels + o, r.width * 4) != 0 { return false }
        }
        return true
    }

    /// Applies a whole-document change and records it.
    func applySnapshotChange(_ name: String, _ change: () -> Document.Snapshot?) {
        let before = document.snapshot
        guard let after = change() else { return }
        document.restore(after)
        document.selection = nil
        push(SnapshotChange(name: name, before: before, after: after))
        invalidateStructure()
        overlayChanged()
    }

    public var canUndo: Bool { hasPendingInteraction || history.canUndo }
    public var canRedo: Bool { !hasPendingInteraction && history.canRedo }

    var hasPendingInteraction: Bool {
        document.floating != nil || shapeEdit != nil || textEdit != nil
    }

    /// Undo. An uncommitted shape, text box or moved selection is cancelled first, which is
    /// what undo does in Paint at that point.
    @discardableResult
    public func undo() -> Bool {
        if stroke != nil { return false }
        if cancelPendingInteraction() { return true }
        guard let (command, rect) = history.undo(document) else { return false }
        document.selection = nil
        finishHistoryStep(rect)
        onHistory?(.undone(command))
        return true
    }

    @discardableResult
    public func redo() -> Bool {
        if stroke != nil { return false }
        commitPending()
        guard let (command, rect) = history.redo(document) else { return false }
        document.selection = nil
        finishHistoryStep(rect)
        onHistory?(.redone(command))
        return true
    }

    private func finishHistoryStep(_ rect: PixelRect?) {
        if let rect, composite.bitmap.size == document.size {
            invalidate(rect)
        } else {
            invalidateStructure()
        }
        overlayChanged()
    }

    // MARK: Tools

    public func setTool(_ kind: ToolKind) {
        guard kind != tool else { return }
        commitPending()
        if kind != .select { clearSelection() }
        if kind == .colorPicker { previousTool = tool }
        tool = kind
        onChange?(.tool)
    }

    /// Picks a brush and switches to the brush tool.
    public func selectBrush(_ brush: BrushKind) {
        settings.brush = brush
        setTool(.brush)
    }

    /// Picks a shape and switches to the shape tool.
    public func selectShape(_ shape: ShapeKind) {
        settings.shape = shape
        setTool(.shape)
    }

    public func setSelectionMode(_ mode: SelectionMode) {
        settings.selectionMode = mode
        setTool(.select)
    }

    /// Changes the size for the current tool, as Paint's Size control does.
    public func setSize(_ value: Double) {
        settings.setSize(value, for: tool.usesSize ? tool : .brush)
    }

    public var currentSize: Double { settings.size(for: tool.usesSize ? tool : .brush) }

    public func swapColors() {
        let p = settings.primary
        settings.primary = settings.secondary
        settings.secondary = p
    }

    private func settingsDidChange(from old: ToolSettings) {
        if var edit = shapeEdit {
            applyStyle(to: &edit)
            if edit != shapeEdit {
                shapeEdit = edit
                renderShapePreview()
            }
        }
    }

    // MARK: Committing and cancelling

    /// Commits a floating selection, shape or text box into the active layer.
    public func commitPending() {
        if stroke != nil { endStroke() }
        commitShape()
        commitText()
        commitFloating()
        marquee = nil
        lasso = []
        drag = .none
    }

    /// Cancels the pending interaction (restoring lifted pixels). Returns true if there was one.
    @discardableResult
    public func cancelPendingInteraction() -> Bool {
        if shapeEdit != nil {
            let old = document.floating?.frame
            shapeEdit = nil
            document.floating = nil
            drag = .none
            if let old { invalidate(old) }
            overlayChanged()
            return true
        }
        if textEdit != nil {
            textEdit = nil
            drag = .none
            overlayChanged()
            return true
        }
        if let f = document.floating {
            let layer = document.activeLayer
            var dirty = f.frame
            if let backup = floatBackup, let hole = liftRect {
                layer.bitmap.copyPixels(from: backup, in: hole)
                dirty = dirty.union(hole)
            }
            document.floating = nil
            document.selection = liftedSelection
            floatBackup = nil
            liftRect = nil
            liftedSelection = nil
            floatingOutline = nil
            drag = .none
            invalidate(dirty)
            overlayChanged()
            return true
        }
        return false
    }

    /// Esc: deselects (committing a moved selection or shape) or cancels a drag in progress.
    public func escape() {
        switch drag {
        case .marquee, .lasso:
            marquee = nil
            lasso = []
            drag = .none
            overlayChanged()
            return
        default:
            break
        }
        commitPending()
        clearSelection()
    }

    func resetInteraction() {
        stroke = nil
        shapeEdit = nil
        textEdit = nil
        document.floating = nil
        floatBackup = nil
        liftRect = nil
        liftedSelection = nil
        floatingOutline = nil
        marquee = nil
        lasso = []
        drag = .none
    }

    // MARK: Selection

    public var selection: Selection? { document.selection }
    public var floating: FloatingImage? { document.floating }

    /// The selection outline to draw (follows a moved floating image).
    public var selectionOutline: CGPath? {
        if let f = document.floating, f.origin == .selection || f.origin == .paste {
            if let outline = floatingOutline {
                let sx = Double(f.frame.width) / Double(max(1, f.source.width))
                let sy = Double(f.frame.height) / Double(max(1, f.source.height))
                var t = CGAffineTransform(translationX: CGFloat(f.frame.x), y: CGFloat(f.frame.y)).scaledBy(x: sx, y: sy)
                return outline.copy(using: &t)
            }
            return CGPath(rect: f.frame.cgRect, transform: nil)
        }
        return document.selection?.outlinePath
    }

    /// Bounding box of the current selection or floating image, for the status bar.
    public var selectionBounds: PixelRect? {
        if let f = document.floating, f.origin == .selection || f.origin == .paste { return f.frame }
        if let m = marquee { return PixelRect(enclosing: m) }
        return document.selection?.bounds
    }

    public func selectAll() {
        commitPending()
        if tool != .select {
            tool = .select
            onChange?(.tool)
        }
        document.selection = Selection.all(document.size)
        overlayChanged()
    }

    public func clearSelection() {
        commitFloating()
        guard document.selection != nil else { return }
        document.selection = nil
        overlayChanged()
    }

    public func invertSelection() {
        commitPending()
        if let sel = document.selection {
            document.selection = sel.invertedSelection()
        } else {
            document.selection = Selection.all(document.size)
        }
        if tool != .select {
            tool = .select
            onChange?(.tool)
        }
        overlayChanged()
    }

    public func setSelection(_ selection: Selection?) {
        commitPending()
        document.selection = selection
        overlayChanged()
    }

    /// Lifts the selected pixels into a floating image. With `duplicate`, the pixels are copied
    /// and the original stays.
    func liftSelection(duplicate: Bool) {
        guard let sel = document.selection, document.floating == nil else { return }
        let layer = document.activeLayer
        let backup = layer.bitmap.copy()
        let src = sel.extract(from: layer.bitmap)
        let transparentColor = settings.transparentSelection ? settings.secondary.opaque.premultiplied : nil
        if let t = transparentColor {
            // Pixels of the secondary color stay behind (Paint's transparent selection).
            for i in 0..<src.count where src.pixels[i] == t { src.pixels[i] = 0 }
        }
        if !duplicate {
            let b = sel.bounds
            for y in b.minY..<b.maxY {
                for x in b.minX..<b.maxX where sel.contains(PixelPoint(x: x, y: y)) {
                    if let t = transparentColor, layer.bitmap.pixel(x, y) == t { continue }
                    layer.bitmap.setPixel(x, y, 0)
                }
            }
        }
        floatBackup = backup
        liftRect = duplicate ? nil : sel.bounds
        liftedSelection = sel
        if case .freeform = sel.shape, !sel.inverted {
            var t = CGAffineTransform(translationX: CGFloat(-sel.bounds.x), y: CGFloat(-sel.bounds.y))
            floatingOutline = sel.outlinePath.copy(using: &t)
        } else if sel.inverted {
            var t = CGAffineTransform(translationX: CGFloat(-sel.bounds.x), y: CGFloat(-sel.bounds.y))
            floatingOutline = sel.outlinePath.copy(using: &t)
        } else {
            floatingOutline = nil
        }
        document.floating = FloatingImage(source: src, frame: sel.bounds, origin: .selection)
        document.selection = nil
        invalidate(sel.bounds)
        overlayChanged()
    }

    /// Ensures the selection is floating (lifting it if needed). Returns false if there's none.
    @discardableResult
    func ensureFloating() -> Bool {
        if let f = document.floating { return f.origin == .selection || f.origin == .paste }
        guard document.selection != nil else { return false }
        liftSelection(duplicate: false)
        return document.floating != nil
    }

    /// Stamps the floating image into the active layer and records it.
    func commitFloating() {
        guard let f = document.floating, f.origin == .selection || f.origin == .paste else { return }
        let layer = document.activeLayer
        let backup = floatBackup ?? layer.bitmap.copy()
        layer.bitmap.blend(f.presented, at: f.frame.origin)
        let rect = f.frame.union(liftRect ?? .zero).intersection(document.bounds)
        document.floating = nil
        floatBackup = nil
        liftRect = nil
        liftedSelection = nil
        floatingOutline = nil
        pushPatch(f.origin == .paste ? "Paste" : "Move selection", layer: layer, rect: rect, backup: backup)
        invalidate(f.frame.union(rect))
        overlayChanged()
    }

    /// Moves the selection by whole pixels (arrow keys).
    public func nudge(dx: Int, dy: Int) {
        if var edit = shapeEdit, edit.phase == .editing {
            edit.spec.rect = edit.spec.rect.offsetBy(dx: CGFloat(dx), dy: CGFloat(dy))
            edit.spec.points = edit.spec.points.map { CGPoint(x: $0.x + CGFloat(dx), y: $0.y + CGFloat(dy)) }
            shapeEdit = edit
            renderShapePreview()
            return
        }
        guard ensureFloating(), let f = document.floating else { return }
        let old = f.frame
        f.frame = old.offsetBy(dx: dx, dy: dy)
        invalidate(old.union(f.frame))
        overlayChanged()
    }

    /// Delete: clears the selected pixels to transparent.
    public func deleteSelection() {
        if shapeEdit != nil || textEdit != nil {
            cancelPendingInteraction()
            return
        }
        if let f = document.floating {
            let layer = document.activeLayer
            let backup = floatBackup ?? layer.bitmap.copy()
            let hole = liftRect
            document.floating = nil
            floatBackup = nil
            liftRect = nil
            liftedSelection = nil
            floatingOutline = nil
            if let hole { pushPatch("Delete", layer: layer, rect: hole, backup: backup) }
            invalidate(f.frame.union(hole ?? .zero))
            overlayChanged()
            return
        }
        guard let sel = document.selection else { return }
        let layer = document.activeLayer
        let backup = makeBackup(of: layer)
        sel.clear(in: layer.bitmap)
        pushPatch("Delete", layer: layer, rect: sel.bounds, backup: backup)
        document.selection = nil
        invalidate(sel.bounds)
        overlayChanged()
    }

    // MARK: Clipboard

    /// The selected pixels of the active layer (or the floating image), or nil without a selection.
    public func copySelection() -> Bitmap? {
        if let f = document.floating, f.origin == .selection || f.origin == .paste { return f.presented.copy() }
        guard let sel = document.selection else { return nil }
        return sel.extract(from: document.activeLayer.bitmap)
    }

    /// Copy visible layers (Paint: Ctrl+Shift+C): the selected area of the composite.
    public func copyVisible() -> Bitmap? {
        let flat = document.flattened()
        if let sel = document.selection { return sel.extract(from: flat) }
        if let f = document.floating { return flat.cropped(to: f.frame.intersection(document.bounds)) }
        return nil
    }

    public func cutSelection() -> Bitmap? {
        let b = copySelection()
        if b != nil { deleteSelection() }
        return b
    }

    /// Pastes an image as a floating selection at `origin`, growing the canvas if the image
    /// doesn't fit (as Paint does).
    public func paste(_ bitmap: Bitmap, at origin: PixelPoint = PixelPoint(x: 0, y: 0)) {
        commitPending()
        clearSelection()
        let needed = PixelSize(width: max(document.size.width, bitmap.width), height: max(document.size.height, bitmap.height))
        var at = origin
        if needed != document.size {
            resizeCanvas(to: needed)
            at = PixelPoint(x: 0, y: 0)
        }
        at.x = max(0, min(at.x, document.size.width - bitmap.width))
        at.y = max(0, min(at.y, document.size.height - bitmap.height))
        floatBackup = document.activeLayer.bitmap.copy()
        liftRect = nil
        floatingOutline = nil
        let frame = PixelRect(x: at.x, y: at.y, width: bitmap.width, height: bitmap.height)
        document.floating = FloatingImage(source: bitmap, frame: frame, origin: .paste)
        if tool != .select {
            tool = .select
            onChange?(.tool)
        }
        invalidate(frame)
        overlayChanged()
    }

    // MARK: Image operations (Image group)

    /// Rotates the selection if there is one, otherwise the whole image.
    public func rotate(_ rotation: ImageOps.Rotation) {
        commitShape()
        commitText()
        if ensureFloating(), let f = document.floating {
            let old = f.frame
            let out = ImageOps.rotate(f.source, rotation)
            let c = CGPoint(x: old.cgRect.midX, y: old.cgRect.midY)
            let w = rotation == .half ? old.width : old.height, h = rotation == .half ? old.height : old.width
            f.replaceSource(out, frame: PixelRect(x: Int((c.x - Double(w) / 2).rounded()), y: Int((c.y - Double(h) / 2).rounded()), width: w, height: h))
            if let outline = floatingOutline {
                floatingOutline = transformOutline(outline, size: CGSize(width: out.height, height: out.width), rotation: rotation)
            }
            invalidate(old.union(f.frame))
            overlayChanged()
            return
        }
        let name: String
        switch rotation {
        case .right90: name = "Rotate right"
        case .left90: name = "Rotate left"
        case .half: name = "Rotate 180°"
        }
        applySnapshotChange(name) {
            let layers = document.layers.map { $0.replacingBitmap(ImageOps.rotate($0.bitmap, rotation)) }
            let size = rotation == .half ? document.size : PixelSize(width: document.size.height, height: document.size.width)
            return Document.Snapshot(size: size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    private func transformOutline(_ path: CGPath, size: CGSize, rotation: ImageOps.Rotation) -> CGPath? {
        var t: CGAffineTransform
        switch rotation {
        case .right90: t = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: size.height, ty: 0)
        case .left90: t = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: size.width)
        case .half: t = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: size.height, ty: size.width)
        }
        return path.copy(using: &t)
    }

    /// Flips the selection if there is one, otherwise the whole image.
    public func flip(_ flip: ImageOps.Flip) {
        commitShape()
        commitText()
        if ensureFloating(), let f = document.floating {
            f.replaceSource(ImageOps.flip(f.source, flip), frame: f.frame)
            if let outline = floatingOutline {
                let w = CGFloat(f.source.width), h = CGFloat(f.source.height)
                var t =
                    flip == .horizontal
                    ? CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0) : CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h)
                floatingOutline = outline.copy(using: &t)
            }
            invalidate(f.frame)
            overlayChanged()
            return
        }
        applySnapshotChange(flip == .horizontal ? "Flip horizontal" : "Flip vertical") {
            let layers = document.layers.map { $0.replacingBitmap(ImageOps.flip($0.bitmap, flip)) }
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    /// Resizes the selection, or the whole image (all layers) when nothing is selected.
    public func resizeImage(to size: PixelSize) {
        guard size.width > 0, size.height > 0, size.width <= Document.maxDimension, size.height <= Document.maxDimension else { return }
        commitShape()
        commitText()
        if ensureFloating(), let f = document.floating {
            let old = f.frame
            f.replaceSource(ImageOps.resize(f.source, to: size), frame: PixelRect(x: old.x, y: old.y, width: size.width, height: size.height))
            floatingOutline = nil
            invalidate(old.union(f.frame))
            overlayChanged()
            return
        }
        guard size != document.size else { return }
        applySnapshotChange("Resize") {
            let layers = document.layers.map { $0.replacingBitmap(ImageOps.resize($0.bitmap, to: size)) }
            return Document.Snapshot(size: size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    /// Skews the selection or the whole image by the given angles in degrees.
    public func skew(horizontal: Double, vertical: Double) {
        guard horizontal != 0 || vertical != 0 else { return }
        commitShape()
        commitText()
        if ensureFloating(), let f = document.floating {
            let old = f.frame
            let out = ImageOps.skew(f.source, horizontal: horizontal, vertical: vertical)
            f.replaceSource(out, frame: PixelRect(x: old.x, y: old.y, width: out.width, height: out.height))
            floatingOutline = nil
            invalidate(old.union(f.frame))
            overlayChanged()
            return
        }
        let newSize = ImageOps.skewedSize(document.size, horizontal: horizontal, vertical: vertical)
        guard newSize.width <= Document.maxDimension, newSize.height <= Document.maxDimension else { return }
        let fill = canvasFill
        applySnapshotChange("Skew") {
            let layers = document.layers.enumerated().map { i, layer in
                layer.replacingBitmap(ImageOps.skew(layer.bitmap, horizontal: horizontal, vertical: vertical, background: i == 0 ? fill : .clear))
            }
            return Document.Snapshot(size: layers[0].bitmap.size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    /// Changes the canvas size, anchored top-left. New area on the bottom layer gets the
    /// secondary color; other layers stay transparent.
    public func resizeCanvas(to size: PixelSize) {
        guard size.width > 0, size.height > 0, size.width <= Document.maxDimension, size.height <= Document.maxDimension,
            size != document.size
        else { return }
        commitPending()
        let fill = canvasFill
        applySnapshotChange("Resize canvas") {
            let layers = document.layers.enumerated().map { i, layer in
                layer.replacingBitmap(ImageOps.resizeCanvas(layer.bitmap, to: size, background: i == 0 ? fill : .clear))
            }
            return Document.Snapshot(size: size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    /// Crops every layer to the selection's bounding box; pixels outside a free-form selection
    /// become transparent.
    public func cropToSelection() {
        commitShape()
        commitText()
        let sel: Selection
        if let f = document.floating, f.origin == .selection || f.origin == .paste {
            let frame = f.frame.intersection(document.bounds)
            commitFloating()
            guard let s = Selection.rectangle(frame, canvasSize: document.size) else { return }
            sel = s
        } else if let s = document.selection {
            sel = s
        } else {
            return
        }
        let r = sel.bounds
        guard !r.isEmpty else { return }
        applySnapshotChange("Crop") {
            let layers = document.layers.map { layer -> Layer in
                let cropped = ImageOps.crop(layer.bitmap, to: r)
                if !sel.isRectangular {
                    for y in 0..<r.height {
                        for x in 0..<r.width where !sel.contains(PixelPoint(x: r.x + x, y: r.y + y)) {
                            cropped.setPixel(x, y, 0)
                        }
                    }
                }
                return layer.replacingBitmap(cropped)
            }
            return Document.Snapshot(size: r.size, layers: layers, activeLayerIndex: document.activeLayerIndex)
        }
    }

    /// Replaces the active layer with `bitmap` (same size), e.g. after background removal.
    public func replaceActiveLayerPixels(_ bitmap: Bitmap, name: String) {
        guard bitmap.size == document.size else { return }
        commitPending()
        let layer = document.activeLayer
        let backup = makeBackup(of: layer)
        layer.bitmap.copyPixels(from: bitmap)
        pushPatch(name, layer: layer, rect: document.bounds, backup: backup)
        invalidate(document.bounds)
    }

    // MARK: Layers

    public func selectLayer(_ index: Int) {
        guard index != document.activeLayerIndex, document.layers.indices.contains(index) else { return }
        commitPending()
        document.setActiveLayer(index)
        onChange?(.structure)
    }

    func nextLayerName() -> String {
        let used = Set(document.layers.map(\.name))
        var n = document.layers.count + 1
        while used.contains("Layer \(n)") { n += 1 }
        return "Layer \(n)"
    }

    /// Adds a transparent layer above the active one.
    public func addLayer() {
        commitPending()
        let layer = Layer(name: nextLayerName(), bitmap: Bitmap(size: document.size))
        applySnapshotChange("Add layer") {
            var layers = document.layers
            let at = document.activeLayerIndex + 1
            layers.insert(layer, at: at)
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: at)
        }
    }

    public func deleteLayer(_ index: Int) {
        guard document.layers.count > 1, document.layers.indices.contains(index) else { return }
        commitPending()
        applySnapshotChange("Delete layer") {
            var layers = document.layers
            layers.remove(at: index)
            var active = document.activeLayerIndex
            if index < active || active >= layers.count { active -= 1 }
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: max(0, min(active, layers.count - 1)))
        }
    }

    public func duplicateLayer(_ index: Int) {
        guard document.layers.indices.contains(index) else { return }
        commitPending()
        let copy = document.layers[index].duplicate(named: document.layers[index].name + " copy")
        applySnapshotChange("Duplicate layer") {
            var layers = document.layers
            layers.insert(copy, at: index + 1)
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: index + 1)
        }
    }

    /// Moves a layer from one index to another (index 0 is the bottom).
    public func moveLayer(from: Int, to: Int) {
        let n = document.layers.count
        guard document.layers.indices.contains(from), to >= 0, to < n, from != to else { return }
        commitPending()
        applySnapshotChange("Move layer") {
            var layers = document.layers
            let activeLayer = document.activeLayer
            let l = layers.remove(at: from)
            layers.insert(l, at: to)
            let active = layers.firstIndex { $0 === activeLayer } ?? to
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: active)
        }
    }

    /// Merges a layer into the one below it, keeping the lower layer's name.
    public func mergeDown(_ index: Int) {
        guard index > 0, document.layers.indices.contains(index) else { return }
        commitPending()
        applySnapshotChange("Merge down") {
            let upper = document.layers[index], lower = document.layers[index - 1]
            let merged = Bitmap(size: document.size)
            if lower.isVisible { merged.blend(lower.bitmap, at: PixelPoint(x: 0, y: 0), opacity: lower.opacity) }
            if upper.isVisible { merged.blend(upper.bitmap, at: PixelPoint(x: 0, y: 0), opacity: upper.opacity) }
            var layers = document.layers
            layers[index - 1] = Layer(id: lower.id, name: lower.name, bitmap: merged, isVisible: true, opacity: 1)
            layers.remove(at: index)
            return Document.Snapshot(size: document.size, layers: layers, activeLayerIndex: index - 1)
        }
    }

    /// Flattens all visible layers into one.
    public func flattenLayers() {
        guard document.layers.count > 1 else { return }
        commitPending()
        applySnapshotChange("Flatten") {
            let flat = document.flattened(includeFloating: false)
            return Document.Snapshot(size: document.size, layers: [Layer(name: "Background", bitmap: flat)], activeLayerIndex: 0)
        }
    }

    public func renameLayer(_ index: Int, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard document.layers.indices.contains(index), !trimmed.isEmpty else { return }
        let layer = document.layers[index]
        guard layer.name != trimmed else { return }
        changeLayer(layer, name: "Rename layer") { $0.name = trimmed }
    }

    public func setLayerVisible(_ index: Int, _ visible: Bool) {
        guard document.layers.indices.contains(index) else { return }
        let layer = document.layers[index]
        guard layer.isVisible != visible else { return }
        changeLayer(layer, name: visible ? "Show layer" : "Hide layer") { $0.isVisible = visible }
    }

    private var opacityEditStart: (Layer, Double)?

    /// Live opacity change while a slider drags; call with `final: true` at the end to record it.
    public func setLayerOpacity(_ index: Int, _ opacity: Double, final: Bool) {
        guard document.layers.indices.contains(index) else { return }
        let layer = document.layers[index]
        let value = max(0, min(1, opacity))
        if opacityEditStart?.0 !== layer { opacityEditStart = (layer, layer.opacity) }
        layer.opacity = value
        if final, let (l, start) = opacityEditStart {
            opacityEditStart = nil
            if start != value {
                var before = LayerPropertyChange.Properties(l)
                before.opacity = start
                push(LayerPropertyChange(name: "Layer opacity", layer: l, before: before, after: .init(l)))
            }
        }
        invalidateStructure()
    }

    private func changeLayer(_ layer: Layer, name: String, _ mutate: (Layer) -> Void) {
        let before = LayerPropertyChange.Properties(layer)
        mutate(layer)
        push(LayerPropertyChange(name: name, layer: layer, before: before, after: .init(layer)))
        invalidateStructure()
    }

    // MARK: Sampling

    /// The visible color at a canvas point (nil outside or where fully transparent).
    public func sampleColor(at p: PixelPoint) -> RGBA8? {
        guard document.bounds.contains(p) else { return nil }
        let c = composite.bitmap.color(at: p.x, p.y)
        return c.a == 0 ? nil : c.opaque
    }
}
