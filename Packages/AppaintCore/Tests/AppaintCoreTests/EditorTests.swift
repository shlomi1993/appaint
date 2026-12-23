import CoreGraphics
import XCTest

@testable import AppaintCore

final class EditorTests: XCTestCase {
    var editor: Editor!
    var changes: [EditorChange] = []
    var historyEvents: [String] = []

    override func setUp() {
        editor = Editor(document: Document(size: PixelSize(width: 100, height: 80)))
        changes = []
        historyEvents = []
        editor.onChange = { [unowned self] in changes.append($0) }
        editor.onHistory = { [unowned self] e in
            switch e {
            case .pushed(let c): historyEvents.append("push \(c.name)")
            case .undone(let c): historyEvents.append("undo \(c.name)")
            case .redone(let c): historyEvents.append("redo \(c.name)")
            }
        }
    }

    var layer: Bitmap { editor.document.activeLayer.bitmap }

    /// Applies `action`, then checks undo restores every layer byte for byte and redo reapplies.
    func assertUndoable(_ name: String, file: StaticString = #filePath, line: UInt = #line, _ action: () -> Void) {
        let beforeSize = editor.document.size
        let before = editor.document.layers.map { $0.bitmap.copy() }
        action()
        editor.commitPending()
        let afterSize = editor.document.size
        let after = editor.document.layers.map { $0.bitmap.copy() }
        XCTAssertTrue(editor.undo(), "\(name): undo", file: file, line: line)
        XCTAssertEqual(editor.document.size, beforeSize, name, file: file, line: line)
        XCTAssertEqual(editor.document.layers.count, before.count, name, file: file, line: line)
        for (l, b) in zip(editor.document.layers, before) {
            XCTAssertTrue(l.bitmap.isPixelEqual(to: b), "\(name): undo is byte-identical", file: file, line: line)
        }
        XCTAssertTrue(editor.redo(), "\(name): redo", file: file, line: line)
        XCTAssertEqual(editor.document.size, afterSize, name, file: file, line: line)
        for (l, a) in zip(editor.document.layers, after) {
            XCTAssertTrue(l.bitmap.isPixelEqual(to: a), "\(name): redo matches", file: file, line: line)
        }
        XCTAssertEqual(editor.composite.bitmap.size, editor.document.size)
    }

    func testDefaults() {
        let e = Editor()
        XCTAssertEqual(e.document.size, .paintDefault)
        XCTAssertEqual(e.tool, .pencil)
        XCTAssertEqual(e.settings.primary, .black)
        XCTAssertEqual(e.settings.secondary, .white)
        XCTAssertEqual(e.settings.brushSize, 8)
        XCTAssertFalse(e.canUndo)
    }

    func testPencilStrokeAndUndo() {
        assertUndoable("pencil") {
            editor.setTool(.pencil)
            editor.drag([P(10, 10), P(40, 10), P(40, 40)])
        }
        XCTAssertEqual(layer.color(at: 25, 10), .black)
        XCTAssertEqual(editor.composite.bitmap.color(at: 25, 10), .black)
        XCTAssertEqual(editor.history.undoName, "Pencil")
        XCTAssertTrue(changes.contains { if case .pixels = $0 { return true } else { return false } })
    }

    func testSecondaryButtonUsesSecondaryColor() {
        editor.settings.secondary = red
        editor.setTool(.pencil)
        editor.drag([P(5, 5), P(6, 5)], button: .secondary)
        XCTAssertEqual(layer.color(at: 5, 5), red)
    }

    func testEveryBrushStrokeIsUndoable() {
        for kind in BrushKind.allCases {
            // A blank canvas each time: a stroke over pixels that already have its color changes
            // nothing, so it adds no undo step.
            editor = Editor(document: Document(size: PixelSize(width: 100, height: 80)))
            assertUndoable(kind.displayName) {
                editor.selectBrush(kind)
                editor.drag([P(10, 40), P(50, 30), P(90, 45)])
                editor.tick()
            }
        }
    }

    func testEraserUndo() {
        assertUndoable("eraser") {
            editor.setTool(.eraser)
            editor.drag([P(20, 20), P(60, 20)])
        }
        XCTAssertEqual(layer.color(at: 40, 20), clear)
    }

    func testFillAndUndo() {
        editor.setTool(.pencil)
        editor.drag([P(50, 0), P(50, 79)])
        editor.settings.primary = red
        assertUndoable("fill") {
            editor.setTool(.fill)
            editor.click(P(10, 10))
        }
        XCTAssertEqual(layer.color(at: 10, 10), red)
        XCTAssertEqual(layer.color(at: 70, 10), white)
        // Clicking outside the canvas does nothing.
        let count = editor.history.undoStack.count
        editor.click(P(-5, -5))
        XCTAssertEqual(editor.history.undoStack.count, count)
    }

    func testColorPickerSetsColorAndReturnsToPreviousTool() {
        layer.fill(green, in: PixelRect(x: 0, y: 0, width: 10, height: 10))
        editor.composite.updateAll()
        editor.setTool(.brush)
        editor.setTool(.colorPicker)
        editor.click(P(5, 5))
        XCTAssertEqual(editor.settings.primary, green)
        XCTAssertEqual(editor.tool, .brush)
        editor.setTool(.colorPicker)
        editor.click(P(50, 50), button: .secondary)
        XCTAssertEqual(editor.settings.secondary, white)
    }

    func testMagnifierRequestsZoom() {
        var requests: [ZoomRequest] = []
        editor.onZoomRequest = { requests.append($0) }
        editor.setTool(.magnifier)
        editor.click(P(10, 10))
        editor.click(P(10, 10), button: .secondary)
        XCTAssertEqual(requests, [.zoomIn(at: P(10, 10)), .zoomOut(at: P(10, 10))])
    }

    // MARK: Selection

    func testRectangleSelectMoveCommitUndo() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 10))
        editor.composite.updateAll()
        editor.setTool(.select)
        editor.drag([P(10, 10), P(20, 20)])
        XCTAssertEqual(editor.selection?.bounds, PixelRect(x: 10, y: 10, width: 10, height: 10))
        XCTAssertEqual(editor.selectionBounds?.size, PixelSize(width: 10, height: 10))
        assertUndoable("move") {
            editor.drag([P(15, 15), P(45, 35)])
            XCTAssertNotNil(editor.floating)
            XCTAssertEqual(editor.selectionOutline?.boundingBoxOfPath, CGRect(x: 40, y: 30, width: 10, height: 10))
        }
        XCTAssertEqual(layer.color(at: 45, 35), red)
        XCTAssertEqual(layer.color(at: 15, 15), clear, "the hole is transparent")
    }

    func testUndoWhileFloatingCancelsTheMove() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 10))
        let before = layer.copy()
        editor.setTool(.select)
        editor.drag([P(10, 10), P(20, 20)])
        editor.drag([P(15, 15), P(55, 15)])
        XCTAssertTrue(editor.canUndo)
        XCTAssertFalse(editor.canRedo)
        XCTAssertTrue(editor.undo())
        XCTAssertNil(editor.floating)
        XCTAssertTrue(layer.isPixelEqual(to: before))
        XCTAssertEqual(editor.selection?.bounds, PixelRect(x: 10, y: 10, width: 10, height: 10))
    }

    func testOptionDragDuplicates() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 10))
        editor.setTool(.select)
        editor.drag([P(10, 10), P(20, 20)])
        editor.drag([P(15, 15), P(55, 15)], option: true)
        editor.commitPending()
        XCTAssertEqual(layer.color(at: 15, 15), red, "original stays")
        XCTAssertEqual(layer.color(at: 55, 15), red, "copy moved")
        // Option-drag of an already floating selection stamps a copy too.
        editor.setTool(.select)
        editor.drag([P(50, 50), P(60, 60)])
        editor.drag([P(55, 55), P(65, 55)])
        editor.drag([P(68, 55), P(80, 55)], option: true)
        editor.commitPending()
    }

    func testResizeFloatingWithHandle() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 10))
        editor.setTool(.select)
        editor.drag([P(10, 10), P(20, 20)])
        XCTAssertEqual(editor.handlePositions().count, 8)
        XCTAssertEqual(editor.handle(at: P(20, 20)), .bottomRight)
        XCTAssertEqual(editor.cursorHint(at: P(20, 20)), .resize(.bottomRight))
        editor.drag([P(20, 20), P(30, 40)])
        XCTAssertEqual(editor.floating?.frame, PixelRect(x: 10, y: 10, width: 20, height: 30))
        editor.drag([P(30, 40), P(40, 40)], shift: true)
        editor.commitPending()
        XCTAssertEqual(layer.color(at: 29, 39), red)
    }

    func testFreeformSelection() {
        editor.setSelectionMode(.freeform)
        XCTAssertEqual(editor.tool, .select)
        editor.drag([P(10, 10), P(50, 10), P(50, 50), P(10, 50)])
        XCTAssertNotNil(editor.selection)
        XCTAssertFalse(editor.selection!.isRectangular)
        assertUndoable("move freeform") { editor.drag([P(30, 30), P(40, 30)]) }
    }

    func testMarqueeShiftMakesSquareAndEscapeCancels() {
        editor.setTool(.select)
        editor.pointerDown(PointerEvent(P(10, 10)))
        editor.pointerDragged(PointerEvent(P(30, 20), shift: true))
        XCTAssertEqual(editor.marquee?.size, CGSize(width: 20, height: 20))
        editor.escape()
        XCTAssertNil(editor.marquee)
        editor.pointerUp(PointerEvent(P(30, 20)))
        XCTAssertNil(editor.selection)
        // Lasso cancel.
        editor.setSelectionMode(.freeform)
        editor.pointerDown(PointerEvent(P(10, 10)))
        editor.pointerDragged(PointerEvent(P(30, 20)))
        editor.escape()
        XCTAssertTrue(editor.lasso.isEmpty)
    }

    func testTransparentSelectionLeavesSecondaryColorBehind() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 5, height: 5))
        editor.settings.transparentSelection = true
        editor.setTool(.select)
        editor.drag([P(5, 5), P(25, 25)])
        editor.drag([P(12, 12), P(62, 12)])
        editor.commitPending()
        XCTAssertEqual(layer.color(at: 7, 7), white, "white stays in place")
        XCTAssertEqual(layer.color(at: 12, 12), clear)
        XCTAssertEqual(layer.color(at: 62, 12), red)
        XCTAssertEqual(layer.color(at: 57, 7), white, "the white background of the selection didn't travel")
    }

    func testSelectAllInvertDelete() {
        editor.selectAll()
        XCTAssertEqual(editor.tool, .select)
        XCTAssertEqual(editor.selection?.bounds, editor.document.bounds)
        editor.invertSelection()
        XCTAssertNil(editor.selection, "inverting everything selects nothing")
        editor.invertSelection()
        XCTAssertNotNil(editor.selection)
        editor.setSelection(Selection.rectangle(PixelRect(x: 0, y: 0, width: 50, height: 80), canvasSize: editor.document.size))
        editor.invertSelection()
        assertUndoable("delete") { editor.deleteSelection() }
        XCTAssertEqual(layer.color(at: 70, 10), clear)
        XCTAssertEqual(layer.color(at: 10, 10), white)
        editor.clearSelection()
        XCTAssertNil(editor.selection)
    }

    func testDeleteFloatingSelection() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 10))
        editor.setTool(.select)
        editor.drag([P(10, 10), P(20, 20)])
        editor.nudge(dx: 5, dy: 0)
        XCTAssertNotNil(editor.floating)
        editor.deleteSelection()
        XCTAssertNil(editor.floating)
        XCTAssertEqual(layer.color(at: 12, 12), clear)
        XCTAssertEqual(layer.color(at: 22, 12), white)
        XCTAssertEqual(editor.history.undoName, "Delete")
    }

    func testNudge() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 1, height: 1))
        editor.setSelection(Selection.rectangle(PixelRect(x: 10, y: 10, width: 1, height: 1), canvasSize: editor.document.size))
        editor.nudge(dx: 1, dy: 0)
        editor.nudge(dx: 0, dy: 2)
        editor.commitPending()
        XCTAssertEqual(layer.color(at: 11, 12), red)
    }

    // MARK: Clipboard

    func testCopyCutPaste() {
        layer.fill(red, in: PixelRect(x: 0, y: 0, width: 10, height: 10))
        XCTAssertNil(editor.copySelection())
        editor.setSelection(Selection.rectangle(PixelRect(x: 0, y: 0, width: 10, height: 10), canvasSize: editor.document.size))
        let copied = editor.copySelection()!
        XCTAssertEqual(copied.size, PixelSize(width: 10, height: 10))
        XCTAssertEqual(copied.color(at: 5, 5), red)
        let visible = editor.copyVisible()!
        XCTAssertEqual(visible.color(at: 5, 5), red)
        let cut = editor.cutSelection()!
        XCTAssertEqual(cut.color(at: 0, 0), red)
        XCTAssertEqual(layer.color(at: 5, 5), clear)
        assertUndoable("paste") {
            editor.paste(copied, at: PixelPoint(x: 50, y: 50))
            XCTAssertEqual(editor.tool, .select)
            XCTAssertNotNil(editor.copySelection())
        }
        XCTAssertEqual(layer.color(at: 55, 55), red)
    }

    func testPasteLargerImageGrowsCanvas() {
        let big = Bitmap(size: PixelSize(width: 150, height: 60), color: blue)
        editor.paste(big)
        XCTAssertEqual(editor.document.size, PixelSize(width: 150, height: 80))
        XCTAssertEqual(editor.history.undoName, "Resize canvas")
        editor.commitPending()
        XCTAssertEqual(layer.color(at: 149, 0), blue)
        XCTAssertEqual(layer.color(at: 149, 79), white, "new area takes the secondary color")
        editor.undo()
        editor.undo()
        XCTAssertEqual(editor.document.size, PixelSize(width: 100, height: 80))
    }

    // MARK: Shapes

    func testShapeCreateEditCommit() {
        editor.settings.fill = .solid
        editor.settings.secondary = red
        editor.selectShape(.rectangle)
        editor.drag([P(10, 10), P(30, 30)])
        XCTAssertEqual(editor.shapeEdit?.phase, .editing)
        XCTAssertNotNil(editor.floating)
        XCTAssertEqual(layer.color(at: 20, 20), white, "not committed yet")
        XCTAssertEqual(editor.composite.bitmap.color(at: 20, 20), red, "but visible")
        // Move it.
        XCTAssertEqual(editor.cursorHint(at: P(20, 20)), .move)
        editor.drag([P(20, 20), P(40, 30)])
        XCTAssertEqual(editor.shapeEdit?.spec.rect, CGRect(x: 30, y: 20, width: 20, height: 20))
        // Resize via the right handle.
        XCTAssertEqual(editor.handle(at: P(50, 30)), .right)
        editor.drag([P(50, 30), P(60, 30)])
        XCTAssertEqual(editor.shapeEdit?.spec.rect.width ?? 0, 30, accuracy: 0.001)
        // Style changes apply while editing.
        editor.settings.secondary = blue
        XCTAssertEqual(editor.composite.bitmap.color(at: 45, 30), blue)
        // Rotate handle exists.
        XCTAssertTrue(editor.handlePositions().contains { $0.0 == .rotate })
        let before = layer.copy()
        editor.click(P(95, 75))  // click outside commits
        XCTAssertNil(editor.shapeEdit)
        XCTAssertEqual(layer.color(at: 45, 30), blue)
        editor.undo()
        XCTAssertTrue(layer.isPixelEqual(to: before))
    }

    func testShapeRotateHandle() {
        editor.selectShape(.rectangle)
        editor.drag([P(20, 20), P(60, 40)])
        let rotate = editor.handlePositions().first { $0.0 == .rotate }!.1
        XCTAssertEqual(editor.cursorHint(at: rotate), .rotate)
        editor.drag([rotate, P(80, 30)])
        XCTAssertEqual(editor.shapeEdit?.spec.rotation ?? 0, .pi / 2, accuracy: 0.01)
        // Resizing a rotated shape keeps it consistent.
        let right = editor.handlePositions().first { $0.0 == .right }!.1
        editor.drag([right, P(right.x, right.y + 10)])
        XCTAssertEqual(editor.shapeEdit?.spec.rect.width ?? 0, 50, accuracy: 0.5)
        editor.drag([P(40, 30), P(41, 31)], shift: true)
        editor.commitPending()
        XCTAssertEqual(editor.history.undoName, "Rectangle")
    }

    func testShiftConstrainsShapes() {
        editor.selectShape(.oval)
        editor.drag([P(10, 10), P(50, 30)], shift: true)
        XCTAssertEqual(editor.shapeEdit?.spec.rect.size, CGSize(width: 40, height: 40))
        editor.commitPending()
        editor.selectShape(.line)
        editor.drag([P(10, 10), P(50, 12)], shift: true)
        XCTAssertEqual(editor.shapeEdit?.spec.points[1], P(50, 10))
        XCTAssertEqual(editor.handlePositions().map(\.0), [.start, .end])
        editor.drag([P(50, 10), P(60, 60)])
        XCTAssertEqual(editor.shapeEdit?.spec.points[1], P(60, 60))
        XCTAssertEqual(editor.cursorHint(at: P(35, 35)), .move)
        editor.commitPending()
    }

    func testRightButtonSwapsShapeColors() {
        editor.settings.fill = .solid
        editor.settings.primary = red
        editor.settings.secondary = blue
        editor.selectShape(.rectangle)
        editor.drag([P(10, 10), P(30, 30)], button: .secondary)
        XCTAssertEqual(editor.shapeEdit?.spec.outlineColor, blue)
        XCTAssertEqual(editor.shapeEdit?.spec.fillColor, red)
    }

    func testClickWithoutDragMakesNoShape() {
        editor.selectShape(.rectangle)
        editor.click(P(10, 10))
        XCTAssertNil(editor.shapeEdit)
        XCTAssertNil(editor.floating)
        XCTAssertFalse(editor.history.canUndo)
    }

    func testCurveTakesTwoBends() {
        editor.selectShape(.curve)
        editor.drag([P(10, 50), P(90, 50)])
        XCTAssertEqual(editor.shapeEdit?.phase, .curveBend(1))
        editor.drag([P(30, 20), P(30, 10)])
        XCTAssertEqual(editor.shapeEdit?.phase, .curveBend(2))
        editor.drag([P(70, 70), P(70, 75)])
        XCTAssertNil(editor.shapeEdit)
        XCTAssertEqual(editor.history.undoName, "Curve")
    }

    func testPolygonClosesOnDoubleClick() {
        editor.selectShape(.polygon)
        editor.drag([P(10, 10), P(50, 10)])
        XCTAssertEqual(editor.shapeEdit?.phase, .polygon)
        editor.drag([P(50, 50), P(50, 52)], shift: true)
        editor.click(P(20, 50))
        editor.click(P(20, 50), clickCount: 2)
        XCTAssertNil(editor.shapeEdit)
        XCTAssertEqual(editor.history.undoName, "Polygon")
        // Closing by clicking the first point.
        editor.selectShape(.polygon)
        editor.drag([P(60, 60), P(90, 60)])
        editor.click(P(90, 75))
        editor.click(P(60.5, 60.5))
        XCTAssertNil(editor.shapeEdit)
    }

    func testUndoDuringShapeEditCancelsIt() {
        editor.selectShape(.heart)
        editor.drag([P(10, 10), P(40, 40)])
        XCTAssertTrue(editor.undo())
        XCTAssertNil(editor.shapeEdit)
        XCTAssertNil(editor.floating)
        XCTAssertFalse(editor.history.canUndo)
        editor.selectShape(.oval)
        editor.drag([P(10, 10), P(40, 40)])
        editor.deleteSelection()
        XCTAssertNil(editor.shapeEdit)
    }

    func testNudgeShape() {
        editor.selectShape(.rectangle)
        editor.drag([P(10, 10), P(20, 20)])
        editor.nudge(dx: 3, dy: -2)
        XCTAssertEqual(editor.shapeEdit?.spec.rect.origin, P(13, 8))
    }

    // MARK: Text

    func testTextCreateTypeCommit() {
        editor.settings.textStyle.pointSize = 20
        editor.setTool(.text)
        editor.drag([P(5, 5), P(90, 40)])
        XCTAssertNotNil(editor.textEdit)
        XCTAssertEqual(editor.cursorHint(at: P(50, 20)), .move)
        XCTAssertEqual(editor.cursorHint(at: P(50, 70)), .text)
        editor.updateText("Hello")
        XCTAssertEqual(editor.textEdit?.text, "Hello")
        // Move the box by dragging its border, then resize with a handle.
        editor.drag([P(50, 5), P(50, 10)])
        XCTAssertEqual(editor.textEdit?.rect.minY, 10)
        editor.drag([P(90, 45), P(95, 60)])
        XCTAssertEqual(editor.textEdit?.rect.maxY, 60)
        editor.updateTextRect(CGRect(x: 5, y: 10, width: 90, height: 50))
        let before = layer.copy()
        editor.click(P(98, 78))  // outside commits
        XCTAssertNil(editor.textEdit)
        XCTAssertFalse(layer.isPixelEqual(to: before))
        XCTAssertEqual(editor.history.undoName, "Text")
        editor.undo()
        XCTAssertTrue(layer.isPixelEqual(to: before))
    }

    func testClickCreatesDefaultTextBoxAndEmptyTextCommitsNothing() {
        editor.setTool(.text)
        editor.click(P(10, 10))
        XCTAssertGreaterThanOrEqual(editor.textEdit?.rect.width ?? 0, 200)
        editor.setTool(.pencil)
        XCTAssertNil(editor.textEdit)
        XCTAssertFalse(editor.history.canUndo)
    }

    func testUndoDuringTextEditCancels() {
        editor.setTool(.text)
        editor.drag([P(5, 5), P(60, 30)])
        editor.updateText("x")
        XCTAssertTrue(editor.undo())
        XCTAssertNil(editor.textEdit)
    }

    // MARK: Image operations

    func testRotateFlipResizeSkewCropCanvasUndo() {
        layer.copyPixels(from: Bitmap.noise(100, 80).flattenedOver(.white))
        assertUndoable("rotate right") { editor.rotate(.right90) }
        XCTAssertEqual(editor.document.size, PixelSize(width: 80, height: 100))
        assertUndoable("rotate left") { editor.rotate(.left90) }
        assertUndoable("rotate 180") { editor.rotate(.half) }
        assertUndoable("flip h") { editor.flip(.horizontal) }
        assertUndoable("flip v") { editor.flip(.vertical) }
        assertUndoable("resize") { editor.resizeImage(to: PixelSize(width: 50, height: 40)) }
        XCTAssertEqual(editor.document.size, PixelSize(width: 50, height: 40))
        assertUndoable("skew") { editor.skew(horizontal: 20, vertical: 0) }
        assertUndoable("canvas") { editor.resizeCanvas(to: PixelSize(width: 120, height: 30)) }
        editor.setSelection(Selection.rectangle(PixelRect(x: 5, y: 5, width: 20, height: 10), canvasSize: editor.document.size))
        assertUndoable("crop") { editor.cropToSelection() }
        XCTAssertEqual(editor.document.size, PixelSize(width: 20, height: 10))
    }

    func testCropToFreeformClearsOutside() {
        editor.setSelectionMode(.freeform)
        editor.drag([P(0, 0), P(40, 0), P(0, 40)])
        editor.cropToSelection()
        // Pixel centers decide membership, so the 40-pixel legs cover 39 pixels.
        XCTAssertEqual(editor.document.size, PixelSize(width: 39, height: 39))
        XCTAssertEqual(layer.color(at: 2, 2), white)
        XCTAssertEqual(layer.color(at: 36, 36), clear)
    }

    func testCropFloatingSelection() {
        editor.setSelection(Selection.rectangle(PixelRect(x: 10, y: 10, width: 20, height: 20), canvasSize: editor.document.size))
        editor.nudge(dx: 5, dy: 5)
        editor.cropToSelection()
        XCTAssertEqual(editor.document.size, PixelSize(width: 20, height: 20))
    }

    func testRotateAndFlipApplyToSelection() {
        layer.fill(red, in: PixelRect(x: 10, y: 10, width: 10, height: 2))
        editor.setSelection(Selection.rectangle(PixelRect(x: 10, y: 10, width: 10, height: 2), canvasSize: editor.document.size))
        editor.rotate(.right90)
        XCTAssertEqual(editor.floating?.frame.size, PixelSize(width: 2, height: 10))
        XCTAssertEqual(editor.document.size, PixelSize(width: 100, height: 80), "canvas unchanged")
        editor.flip(.horizontal)
        editor.resizeImage(to: PixelSize(width: 4, height: 20))
        XCTAssertEqual(editor.floating?.frame.size, PixelSize(width: 4, height: 20))
        editor.skew(horizontal: 10, vertical: 0)
        editor.commitPending()
        XCTAssertNil(editor.floating)
        // Free-form outlines follow rotations and flips.
        editor.setSelectionMode(.freeform)
        editor.drag([P(50, 50), P(70, 50), P(50, 70)])
        editor.rotate(.left90)
        editor.rotate(.half)
        editor.rotate(.right90)
        editor.flip(.vertical)
        XCTAssertNotNil(editor.selectionOutline)
        editor.commitPending()
    }

    func testInvalidSizesAreIgnored() {
        editor.resizeCanvas(to: PixelSize(width: 0, height: 10))
        editor.resizeImage(to: PixelSize(width: 50_000, height: 10))
        editor.skew(horizontal: 0, vertical: 0)
        editor.resizeCanvas(to: editor.document.size)
        XCTAssertFalse(editor.history.canUndo)
    }

    // MARK: Layers

    func testLayerOperationsAreUndoable() {
        assertUndoable("add") { editor.addLayer() }
        XCTAssertEqual(editor.document.layers.count, 2)
        XCTAssertEqual(editor.document.activeLayerIndex, 1)
        XCTAssertEqual(editor.document.activeLayer.name, "Layer 2")
        editor.setTool(.pencil)
        editor.settings.primary = red
        editor.drag([P(5, 5), P(20, 5)])
        assertUndoable("duplicate") { editor.duplicateLayer(1) }
        XCTAssertEqual(editor.document.layers[2].name, "Layer 2 copy")
        assertUndoable("move") { editor.moveLayer(from: 2, to: 0) }
        XCTAssertEqual(editor.document.layers[0].name, "Layer 2 copy")
        assertUndoable("merge") { editor.mergeDown(1) }
        assertUndoable("delete") { editor.deleteLayer(0) }
        editor.addLayer()
        assertUndoable("flatten") { editor.flattenLayers() }
        XCTAssertEqual(editor.document.layers.count, 1)
    }

    func testMergeDownRespectsOpacityAndVisibility() {
        editor.addLayer()
        editor.document.activeLayer.bitmap.fill(black)
        editor.setLayerOpacity(1, 0.5, final: true)
        editor.mergeDown(1)
        XCTAssertEqual(editor.document.layers.count, 1)
        XCTAssertEqual(Int(layer.color(at: 0, 0).r), 127, accuracy: 2)
        editor.addLayer()
        editor.document.activeLayer.bitmap.fill(red)
        editor.setLayerVisible(1, false)
        editor.mergeDown(1)
        XCTAssertNotEqual(layer.color(at: 0, 0), red)
    }

    func testLayerPropertiesUndo() {
        editor.renameLayer(0, to: "  Sky  ")
        XCTAssertEqual(editor.document.layers[0].name, "Sky")
        editor.renameLayer(0, to: "   ")
        XCTAssertEqual(editor.document.layers[0].name, "Sky")
        editor.setLayerVisible(0, false)
        XCTAssertEqual(editor.composite.bitmap.color(at: 1, 1), clear)
        editor.setLayerOpacity(0, 0.4, final: false)
        editor.setLayerOpacity(0, 0.3, final: true)
        XCTAssertEqual(historyEvents.suffix(1), ["push Layer opacity"])
        editor.undo()
        XCTAssertEqual(editor.document.layers[0].opacity, 1)
        editor.undo()
        XCTAssertTrue(editor.document.layers[0].isVisible)
        editor.undo()
        XCTAssertEqual(editor.document.layers[0].name, "Background")
        XCTAssertEqual(historyEvents.last, "undo Rename layer")
    }

    func testCannotDeleteLastLayerOrMergeBottom() {
        editor.deleteLayer(0)
        editor.mergeDown(0)
        editor.flattenLayers()
        editor.moveLayer(from: 0, to: 0)
        XCTAssertEqual(editor.document.layers.count, 1)
        XCTAssertFalse(editor.history.canUndo)
    }

    func testSelectLayerAndPaintOnIt() {
        editor.addLayer()
        editor.selectLayer(0)
        XCTAssertEqual(editor.document.activeLayerIndex, 0)
        editor.setTool(.eraser)
        editor.drag([P(10, 10), P(30, 10)])
        XCTAssertEqual(editor.document.layers[0].bitmap.color(at: 20, 10), clear)
    }

    // MARK: Misc

    func testSizeAndColorSettings() {
        editor.setTool(.brush)
        editor.setSize(500)
        XCTAssertEqual(editor.currentSize, 248)
        editor.setSize(0)
        XCTAssertEqual(editor.currentSize, 1)
        editor.setTool(.pencil)
        editor.setSize(3)
        XCTAssertEqual(editor.settings.pencilSize, 3)
        editor.setTool(.eraser)
        editor.setSize(12)
        XCTAssertEqual(editor.settings.eraserSize, 12)
        editor.setTool(.shape)
        editor.setSize(5)
        XCTAssertEqual(editor.settings.shapeSize, 5)
        editor.swapColors()
        XCTAssertEqual(editor.settings.primary, .white)
        XCTAssertTrue(changes.contains(.settings))
        XCTAssertTrue(changes.contains(.tool))
    }

    func testCursorHints() {
        editor.setTool(.pencil)
        XCTAssertEqual(editor.cursorHint(at: .zero), .pencil)
        editor.setTool(.fill)
        XCTAssertEqual(editor.cursorHint(at: .zero), .fill)
        editor.setTool(.colorPicker)
        XCTAssertEqual(editor.cursorHint(at: .zero), .picker)
        editor.setTool(.magnifier)
        XCTAssertEqual(editor.cursorHint(at: .zero), .zoom)
        editor.setTool(.eraser)
        XCTAssertEqual(editor.cursorHint(at: .zero), .brush(diameter: 8, square: true))
        editor.selectBrush(.airbrush)
        XCTAssertEqual(editor.cursorHint(at: .zero), .crosshair)
        editor.selectBrush(.brush)
        XCTAssertEqual(editor.cursorHint(at: .zero), .brush(diameter: 8, square: false))
        editor.setTool(.select)
        XCTAssertEqual(editor.cursorHint(at: .zero), .crosshair)
        editor.setTool(.shape)
        XCTAssertEqual(editor.cursorHint(at: .zero), .crosshair)
        for t in ToolKind.allCases { XCTAssertFalse(t.displayName.isEmpty) }
        XCTAssertEqual(ToolKind.allCases.compactMap(\.shortcutKey).count, 7)
    }

    func testSampleColorAndReplaceDocument() {
        XCTAssertEqual(editor.sampleColor(at: PixelPoint(x: 1, y: 1)), white)
        XCTAssertNil(editor.sampleColor(at: PixelPoint(x: -1, y: 1)))
        editor.setTool(.pencil)
        editor.drag([P(1, 1), P(5, 5)])
        editor.replaceDocument(Document(size: PixelSize(width: 10, height: 10), background: red))
        XCTAssertFalse(editor.history.canUndo)
        XCTAssertEqual(editor.composite.bitmap.color(at: 0, 0), red)
        let b = Bitmap(size: PixelSize(width: 10, height: 10), color: blue)
        editor.replaceActiveLayerPixels(b, name: "Remove background")
        XCTAssertEqual(editor.history.undoName, "Remove background")
        editor.replaceActiveLayerPixels(Bitmap(width: 3, height: 3), name: "wrong size ignored")
        XCTAssertEqual(editor.history.undoName, "Remove background")
    }

    func testUndoRedoEmptyAndDuringStroke() {
        XCTAssertFalse(editor.undo())
        XCTAssertFalse(editor.redo())
        editor.setTool(.pencil)
        editor.pointerDown(PointerEvent(P(1, 1)))
        XCTAssertFalse(editor.undo(), "no undo in the middle of a stroke")
        XCTAssertFalse(editor.redo())
        XCTAssertTrue(editor.isDragging)
        editor.commitPending()
        XCTAssertFalse(editor.isDragging)
        XCTAssertTrue(editor.history.canUndo)
    }

    func testHistoryEventsAreReported() {
        editor.setTool(.pencil)
        editor.drag([P(1, 1), P(9, 1)])
        editor.undo()
        editor.redo()
        XCTAssertEqual(historyEvents, ["push Pencil", "undo Pencil", "redo Pencil"])
    }
}
