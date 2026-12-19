import CoreGraphics
import Foundation
import XCTest

@testable import AppaintCore

/// Performance budgets from the design: 60 fps painting on a 4000×3000 canvas with five layers,
/// flood fill under 300 ms, and undo without hitches.
///
/// `measure {}` reports the numbers. The hard budget checks run only in optimized builds
/// (`swift test -c release -Xswiftc -enable-testing`), since debug builds are several times slower.
final class PerformanceTests: XCTestCase {
    #if DEBUG
        /// Unoptimized pixel loops are ~20× slower; keep debug runs (and CI) quick.
        static let big = PixelSize(width: 1000, height: 750)
    #else
        static let big = PixelSize(width: 4000, height: 3000)
    #endif

    func makeFiveLayerEditor() -> Editor {
        let editor = Editor(document: Document(size: Self.big))
        for _ in 0..<4 { editor.addLayer() }
        // Give every layer content, so compositing can't skip transparent pixels.
        for (i, layer) in editor.document.layers.enumerated() where i > 0 {
            layer.bitmap.fill(RGBA8(r: UInt8(40 * i), g: 90, b: 200, a: 120), in: PixelRect(x: 0, y: 0, width: Self.big.width, height: Self.big.height))
        }
        editor.composite.updateAll()
        return editor
    }

    /// A 60-event scribble across the canvas, like one second of mouse input.
    static let scribble: [CGPoint] = (0..<60).map { i in
        let t = Double(i) / 59
        let w = Double(big.width), h = Double(big.height)
        return CGPoint(x: w * (0.05 + 0.9 * t), y: h * (0.5 + 0.3 * sin(t * 6 * .pi)))
    }

    func testBrushStrokeOnFiveLayers() {
        let editor = makeFiveLayerEditor()
        editor.selectBrush(.brush)
        editor.setSize(40)
        measure(metrics: [XCTClockMetric()]) {
            editor.drag(Self.scribble)
        }
    }

    /// Average cost of one pointer event (stroke + composite of the dirty rect) must fit in a 60 fps frame.
    func testBrushEventFitsInAFrame() throws {
        #if DEBUG
            throw XCTSkip("Budget check runs in optimized builds only")
        #else
            let editor = makeFiveLayerEditor()
            for kind in BrushKind.allCases {
                editor.selectBrush(kind)
                editor.setSize(40)
                let start = DispatchTime.now()
                editor.drag(Self.scribble)
                let perEvent = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6 / Double(Self.scribble.count)
                print("perf: \(kind.displayName) \(String(format: "%.2f", perEvent)) ms/event")
                XCTAssertLessThan(perEvent, 16.7, "\(kind.displayName) per-event cost")
            }
        #endif
    }

    func testFloodFillBigCanvas() {
        let b = Bitmap(size: Self.big, color: .white)
        var color = RGBA8(r: 1, g: 2, b: 3)
        measure(metrics: [XCTClockMetric()]) {
            color.r &+= 1
            FloodFill.fill(b, from: PixelPoint(x: 10, y: 10), with: color)
        }
    }

    func testFloodFillBudget() throws {
        #if DEBUG
            throw XCTSkip("Budget check runs in optimized builds only")
        #else
            let b = Bitmap(size: Self.big, color: .white)
            // Diagonal barriers make the fill turn corners instead of sweeping one span per row.
            for i in stride(from: 100, to: 3000, by: 400) {
                b.fill(.black, in: PixelRect(x: 0, y: i, width: 3900, height: 2))
                b.fill(.black, in: PixelRect(x: 100, y: i + 200, width: 3900, height: 2))
            }
            let start = DispatchTime.now()
            FloodFill.fill(b, from: PixelPoint(x: 10, y: 10), with: .black.mixed(with: .white, 0.5))
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6
            print("perf: flood fill 4000×3000 \(String(format: "%.1f", ms)) ms")
            XCTAssertLessThan(ms, 300)
        #endif
    }

    func testUndoRedoFullCanvasFill() {
        let editor = makeFiveLayerEditor()
        editor.setTool(.fill)
        editor.settings.primary = RGBA8(r: 200, g: 10, b: 10)
        editor.click(CGPoint(x: 5, y: 5))
        measure(metrics: [XCTClockMetric()]) {
            _ = editor.undo()
            _ = editor.redo()
        }
    }

    func testUndoBudget() throws {
        #if DEBUG
            throw XCTSkip("Budget check runs in optimized builds only")
        #else
            let editor = makeFiveLayerEditor()
            editor.setTool(.fill)
            editor.settings.primary = RGBA8(r: 200, g: 10, b: 10)
            editor.click(CGPoint(x: 5, y: 5))
            let start = DispatchTime.now()
            _ = editor.undo()
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6
            print("perf: undo full-canvas fill on 5 layers \(String(format: "%.1f", ms)) ms")
            XCTAssertLessThan(ms, 100)
        #endif
    }

    func testFullComposite() {
        let editor = makeFiveLayerEditor()
        measure(metrics: [XCTClockMetric()]) {
            editor.composite.updateAll()
        }
    }

    func testPNGEncodeBigCanvas() {
        let b = Bitmap(size: Self.big, color: .white)
        b.fill(.black, in: PixelRect(x: 100, y: 100, width: 800, height: 600))
        measure(metrics: [XCTClockMetric()]) {
            _ = try? ImageCodec.encode(b, as: .png)
        }
    }
}
