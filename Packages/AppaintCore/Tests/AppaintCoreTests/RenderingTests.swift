import CoreGraphics
import XCTest

@testable import AppaintCore

final class ShapeTests: XCTestCase {
    func testFilledRectangleIsExact() {
        let b = Bitmap(width: 10, height: 10)
        ShapeRenderer.draw(ShapeSpec(kind: .rectangle, rect: CGRect(x: 2, y: 3, width: 4, height: 5), outline: .none, fill: .solid, fillColor: red), into: b)
        XCTAssertEqual(b.paintedCount, 20)
        XCTAssertEqual(b.color(at: 2, 3), red)
        XCTAssertEqual(b.color(at: 5, 7), red)
        XCTAssertEqual(b.color(at: 6, 7), clear)
    }

    func testOnePixelOutlineOnHalfPixelRect() {
        let b = Bitmap(width: 10, height: 10)
        ShapeRenderer.draw(
            ShapeSpec(kind: .rectangle, rect: CGRect(x: 2.5, y: 2.5, width: 5, height: 5), outline: .solid, outlineColor: black, lineWidth: 1), into: b)
        // Core Graphics coverage can land one step short of opaque on exact pixel edges.
        for i in 2...7 {
            for (x, y) in [(i, 2), (i, 7), (2, i), (7, i)] {
                XCTAssertGreaterThanOrEqual(b.color(at: x, y).a, 250, "(\(x), \(y))")
                XCTAssertEqual(b.color(at: x, y).opaque, black)
            }
        }
        XCTAssertEqual(b.color(at: 4, 4), clear)
        XCTAssertEqual(b.paintedCount, 20)
    }

    func testHorizontalLine() {
        let b = Bitmap(width: 10, height: 5)
        let spec = ShapeSpec(kind: .line, points: [P(1, 2.5), P(9, 2.5)], outline: .solid, outlineColor: blue, lineWidth: 1)
        ShapeRenderer.draw(spec, into: b)
        XCTAssertEqual(b.color(at: 4, 2), blue)
        XCTAssertEqual(b.color(at: 4, 1), clear)
        XCTAssertEqual(b.color(at: 4, 3), clear)
    }

    func testEveryShapeRendersInsideItsBox() {
        let canvas = PixelRect(x: 0, y: 0, width: 120, height: 120)
        for kind in ShapeKind.allCases {
            var spec = ShapeSpec(
                kind: kind, rect: CGRect(x: 20, y: 20, width: 80, height: 60), outline: .solid, fill: .solid, outlineColor: black, fillColor: red, lineWidth: 3)
            if kind == .line { spec.points = [P(20, 20), P(100, 80)] }
            if kind == .curve { spec.points = [P(20, 80), P(40, 0), P(80, 120), P(100, 20)] }
            if kind == .polygon { spec.points = [P(20, 20), P(100, 30), P(60, 80)] }
            guard let (bitmap, area) = ShapeRenderer.render(spec, canvas: canvas) else {
                return XCTFail("\(kind) rendered nothing")
            }
            XCTAssertGreaterThan(bitmap.paintedCount, 20, kind.displayName)
            XCTAssertTrue(canvas.contains(area), kind.displayName)
            XCTAssertFalse(kind.displayName.isEmpty)
            if kind.isBoxShape {
                let unit = kind.unitPath().boundingBoxOfPath
                if !unit.isNull {
                    XCTAssertGreaterThanOrEqual(unit.minX, -0.06, kind.displayName)
                    XCTAssertLessThanOrEqual(unit.maxX, 1.06, kind.displayName)
                }
            }
        }
    }

    func testShapeOutsideCanvasRendersNothing() {
        let spec = ShapeSpec(kind: .oval, rect: CGRect(x: 500, y: 500, width: 10, height: 10))
        XCTAssertNil(ShapeRenderer.render(spec, canvas: PixelRect(x: 0, y: 0, width: 100, height: 100)))
    }

    func testRotationKeepsCenter() {
        var spec = ShapeSpec(kind: .rectangle, rect: CGRect(x: 0, y: 0, width: 40, height: 10))
        spec.rotation = .pi / 2
        let box = spec.path.boundingBoxOfPath
        XCTAssertEqual(box.midX, 20, accuracy: 0.001)
        XCTAssertEqual(box.midY, 5, accuracy: 0.001)
        XCTAssertEqual(box.width, 10, accuracy: 0.001)
        XCTAssertEqual(box.height, 40, accuracy: 0.001)
    }

    func testOutlineAndFillStylesAllDraw() {
        for outline in OutlineStyle.allCases where outline != .none {
            let b = Bitmap(width: 60, height: 60)
            ShapeRenderer.draw(
                ShapeSpec(kind: .oval, rect: CGRect(x: 5, y: 5, width: 50, height: 50), outline: outline, outlineColor: blue, lineWidth: 6), into: b)
            XCTAssertGreaterThan(b.paintedCount, 100, outline.displayName)
        }
        for fill in FillStyle.allCases where fill != .none {
            let b = Bitmap(width: 60, height: 60)
            ShapeRenderer.draw(
                ShapeSpec(kind: .rectangle, rect: CGRect(x: 5, y: 5, width: 50, height: 50), outline: .none, fill: fill, fillColor: red), into: b)
            XCTAssertGreaterThan(b.paintedCount, 300, fill.displayName)
            XCTAssertFalse(fill.displayName.isEmpty)
        }
    }

    func testOpenPolygonIsNotFilled() {
        let b = Bitmap(width: 40, height: 40)
        let spec = ShapeSpec(kind: .polygon, points: [P(5, 5), P(35, 5), P(20, 35)], closed: false, outline: .none, fill: .solid, fillColor: red)
        ShapeRenderer.draw(spec, into: b)
        XCTAssertEqual(b.paintedCount, 0)
    }

    func testFlattenSubdividesCurves() {
        let p = CGMutablePath()
        p.move(to: .zero)
        p.addQuadCurve(to: P(10, 0), control: P(5, 10))
        p.addCurve(to: P(20, 0), control1: P(12, 5), control2: P(18, 5))
        p.closeSubpath()
        let polys = ShapeRenderer.flatten(p, segments: 8)
        XCTAssertEqual(polys.count, 1)
        XCTAssertEqual(polys[0].points.count, 17)
        XCTAssertTrue(polys[0].closed)
    }
}

final class BrushTests: XCTestCase {
    func session(_ kind: StrokeKind, size: Double = 6, on target: Bitmap, pressure: Bool = false) -> StrokeSession {
        StrokeSession(
            style: StrokeStyle(kind: kind, color: blue, size: size, usesPressure: pressure), target: target, backup: Bitmap(size: target.size),
            scratch: Bitmap(size: target.size))
    }

    func testPencilIsAliasedAndExact() {
        let b = Bitmap(width: 10, height: 3)
        let s = session(.pencil, size: 1, on: b)
        s.begin(at: P(1.2, 1.5))
        s.add(P(5.9, 1.1))
        XCTAssertEqual(s.finish(), PixelRect(x: 0, y: 0, width: 7, height: 3))
        XCTAssertEqual(b.paintedCount, 5)
        for x in 1...5 { XCTAssertEqual(b.color(at: x, 1), blue) }
    }

    func testPencilDiagonalHasNoGaps() {
        let b = Bitmap(width: 20, height: 20)
        let s = session(.pencil, size: 1, on: b)
        s.begin(at: P(0, 0))
        s.add(P(19, 13))
        s.finish()
        for x in 0..<20 {
            XCTAssertTrue((0..<20).contains { b.pixel(x, $0) != 0 }, "column \(x) has a pixel")
        }
    }

    func testPencilLargerSizeIsDisk() {
        let b = Bitmap(width: 20, height: 20)
        let s = session(.pencil, size: 7, on: b)
        s.begin(at: P(10, 10))
        s.finish()
        XCTAssertEqual(b.color(at: 10, 10), blue)
        XCTAssertEqual(b.color(at: 7, 7), clear, "corners of the square are cut off")
        XCTAssertGreaterThan(b.paintedCount, 30)
    }

    func testEraserMakesTransparent() {
        let b = Bitmap(size: PixelSize(width: 20, height: 20), color: red)
        let s = session(.eraser, size: 4, on: b)
        s.begin(at: P(10, 10))
        s.add(P(15, 10))
        s.finish()
        XCTAssertEqual(b.color(at: 12, 10), clear)
        XCTAssertEqual(b.color(at: 2, 2), red)
    }

    func testHalfStrengthEraser() {
        let b = Bitmap(size: PixelSize(width: 10, height: 10), color: red)
        let s = StrokeSession(
            style: StrokeStyle(kind: .eraser, color: .black, size: 4, eraserStrength: 0.5), target: b, backup: Bitmap(size: b.size),
            scratch: Bitmap(size: b.size))
        s.begin(at: P(5, 5))
        s.finish()
        XCTAssertEqual(Int(b.color(at: 5, 5).a), 128, accuracy: 3)
    }

    func testEveryBrushPaints() {
        for kind in BrushKind.allCases {
            let b = Bitmap(width: 120, height: 60)
            let s = session(.brush(kind), size: 12, on: b)
            s.begin(at: P(10, 30))
            for x in stride(from: 14.0, through: 110, by: 4) { s.add(P(x, 30 + sin(x / 10) * 10)) }
            s.tick()
            let bounds = s.finish()
            XCTAssertGreaterThan(b.paintedCount, 150, kind.displayName)
            XCTAssertTrue(b.bounds.contains(bounds), kind.displayName)
            XCTAssertNil(s.scratch.opaqueBounds(), "\(kind.displayName) leaves the scratch buffer clean")
        }
    }

    func testBrushesLookDistinct() {
        var images: [BrushKind: Bitmap] = [:]
        for kind in BrushKind.allCases {
            let b = Bitmap(width: 100, height: 40)
            StrokeRasterizer.stroke([P(10, 20), P(50, 12), P(90, 25)], style: StrokeStyle(kind: .brush(kind), color: black, size: 12), into: b)
            images[kind] = b
        }
        let kinds = BrushKind.allCases
        for i in 0..<kinds.count {
            for j in (i + 1)..<kinds.count {
                XCTAssertGreaterThan(images[kinds[i]]!.differingFraction(to: images[kinds[j]]!, tolerance: 10), 0.01, "\(kinds[i]) vs \(kinds[j])")
            }
        }
    }

    func testMarkerDoesNotDarkenWhereStrokeOverlapsItself() {
        let b = Bitmap(size: PixelSize(width: 60, height: 30), color: white)
        let s = session(.brush(.marker), size: 10, on: b)
        s.begin(at: P(10, 15))
        s.add(P(50, 15))
        s.add(P(10, 15))
        s.finish()
        let once = b.color(at: 30, 15)
        XCTAssertLessThan(once.r, 255)
        XCTAssertGreaterThan(once.r, 80, "a single translucent pass, not two")
    }

    func testPressureNarrowsStroke() {
        let light = Bitmap(width: 100, height: 40), heavy = Bitmap(width: 100, height: 40)
        for (b, p) in [(light, 0.1), (heavy, 1.0)] {
            let s = session(.brush(.brush), size: 20, on: b, pressure: true)
            s.begin(at: P(10, 20), pressure: p)
            s.add(P(90, 20), pressure: p)
            s.finish()
        }
        XCTAssertLessThan(light.paintedCount, heavy.paintedCount / 2)
    }

    func testStrokeIsClippedToSelection() {
        let b = Bitmap(width: 20, height: 20)
        let clip = Selection.rectangle(PixelRect(x: 0, y: 0, width: 10, height: 20), canvasSize: b.size)
        let s = StrokeSession(
            style: StrokeStyle(kind: .pencil, color: red, size: 1), target: b, backup: Bitmap(size: b.size), scratch: Bitmap(size: b.size), clip: clip)
        s.begin(at: P(2, 5))
        s.add(P(18, 5))
        s.finish()
        XCTAssertEqual(b.color(at: 5, 5), red)
        XCTAssertEqual(b.color(at: 15, 5), clear)
    }

    func testBrushNames() {
        XCTAssertEqual(BrushKind.allCases.count, 9)
        XCTAssertEqual(BrushKind.watercolor.displayName, "Watercolor brush")
        XCTAssertEqual(Set(BrushKind.allCases.map(\.displayName)).count, 9)
    }
}

final class TextTests: XCTestCase {
    func testRendersGlyphsInBox() {
        let style = TextStyle(fontName: "Helvetica", pointSize: 24)
        let b = TextRenderer.render("Hi", style: style, color: black, background: nil, size: PixelSize(width: 80, height: 40))
        XCTAssertGreaterThan(b.paintedCount, 50)
        let bounds = b.opaqueBounds()!
        XCTAssertLessThan(bounds.minX, 6, "left aligned")
        XCTAssertLessThan(bounds.minY, 15, "starts at the top")
    }

    func testBackgroundFill() {
        var style = TextStyle()
        style.fillBackground = true
        let b = TextRenderer.render("", style: style, color: black, background: red, size: PixelSize(width: 10, height: 10))
        XCTAssertEqual(b.color(at: 5, 5), red)
    }

    func testAlignmentAndDecorations() {
        var style = TextStyle(fontName: "Helvetica", pointSize: 20)
        style.alignment = .right
        let right = TextRenderer.render("A", style: style, color: black, background: nil, size: PixelSize(width: 100, height: 40))
        XCTAssertGreaterThan(right.opaqueBounds()!.minX, 60)
        style.alignment = .center
        style.underline = true
        style.strikethrough = true
        style.bold = true
        style.italic = true
        let deco = TextRenderer.render("Abc", style: style, color: black, background: nil, size: PixelSize(width: 100, height: 40))
        let plain = TextRenderer.render(
            "Abc", style: TextStyle(fontName: "Helvetica", pointSize: 20, alignment: .center), color: black, background: nil,
            size: PixelSize(width: 100, height: 40))
        XCTAssertGreaterThan(deco.paintedCount, plain.paintedCount)
    }

    func testFittingHeightGrowsWithLines() {
        let style = TextStyle()
        let one = TextRenderer.fittingHeight("a", style: style, width: 200)
        let three = TextRenderer.fittingHeight("a\nb\nc", style: style, width: 200)
        XCTAssertGreaterThan(three, one * 2.5)
        XCTAssertEqual(style.pixelSize, 11 * 96 / 72, accuracy: 0.001)
    }
}
