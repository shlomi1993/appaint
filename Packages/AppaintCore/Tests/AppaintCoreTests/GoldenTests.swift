import CoreGraphics
import Foundation
import XCTest

@testable import AppaintCore

/// Compares each brush and shape against a committed reference PNG in `Golden/`.
///
/// To re-record after an intended rendering change, run with `APPAINT_RECORD_GOLDEN=1`
/// and review the changed PNGs before committing them.
final class GoldenTests: XCTestCase {
    static let goldenDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden")
    static var recording: Bool { ProcessInfo.processInfo.environment["APPAINT_RECORD_GOLDEN"] == "1" }

    /// Allowed per-channel difference, and share of pixels that may exceed it, to absorb
    /// Core Graphics antialiasing changes between OS releases.
    let tolerance = 8
    let maxDifferingFraction = 0.002

    func assertGolden(_ bitmap: Bitmap, named name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let url = Self.goldenDirectory.appendingPathComponent("\(name).png")
        if Self.recording {
            try FileManager.default.createDirectory(at: Self.goldenDirectory, withIntermediateDirectories: true)
            try ImageCodec.encode(bitmap, as: .png).write(to: url)
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            XCTFail("Missing golden \(name).png; run with APPAINT_RECORD_GOLDEN=1 to record it", file: file, line: line)
            return
        }
        let expected = try ImageCodec.decodeBitmap(data)
        XCTAssertEqual(expected.size, bitmap.size, name, file: file, line: line)
        guard expected.size == bitmap.size else { return }
        let fraction = bitmap.differingFraction(to: expected, tolerance: tolerance)
        if fraction > maxDifferingFraction {
            let failed = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-actual.png")
            try? ImageCodec.encode(bitmap, as: .png).write(to: failed)
            XCTFail("\(name): \(String(format: "%.2f", fraction * 100))% of pixels differ; actual written to \(failed.path)", file: file, line: line)
        }
    }

    /// A wave across a 120×60 white canvas, the way the toolbar previews show brushes.
    static let wave: [CGPoint] = stride(from: 10.0, through: 110.0, by: 4).map { x in
        CGPoint(x: x, y: 30 + 14 * sin((x - 10) / 100 * 2 * .pi))
    }

    func testBrushes() throws {
        let color = RGBA8(r: 0x3F, g: 0x48, b: 0xCC)
        var kinds: [(String, StrokeKind, Double)] = [("pencil", .pencil, 3)]
        kinds += BrushKind.allCases.map { ("brush-\(String(describing: $0))", .brush($0), 12) }
        for (name, kind, size) in kinds {
            let b = Bitmap(size: PixelSize(width: 120, height: 60), color: .white)
            StrokeRasterizer.stroke(Self.wave, style: StrokeStyle(kind: kind, color: color, size: size), into: b)
            try assertGolden(b, named: name)
        }
        // The eraser on a filled canvas.
        let e = Bitmap(size: PixelSize(width: 120, height: 60), color: color)
        StrokeRasterizer.stroke(Self.wave, style: StrokeStyle(kind: .eraser, color: .white, size: 10), into: e)
        try assertGolden(e, named: "eraser")
    }

    func testShapes() throws {
        for kind in ShapeKind.allCases {
            var spec = ShapeSpec(kind: kind, rect: CGRect(x: 10, y: 8, width: 76, height: 52), outline: .solid, fill: kind.isFillable ? .solid : .none,
                                 outlineColor: .black, fillColor: RGBA8(r: 0xFF, g: 0xC9, b: 0x0E), lineWidth: 3)
            switch kind {
            case .line: spec.points = [CGPoint(x: 8, y: 60), CGPoint(x: 88, y: 8)]
            case .curve: spec.points = [CGPoint(x: 8, y: 50), CGPoint(x: 30, y: -10), CGPoint(x: 60, y: 90), CGPoint(x: 88, y: 20)]
            case .polygon: spec.points = [CGPoint(x: 10, y: 60), CGPoint(x: 30, y: 8), CGPoint(x: 60, y: 30), CGPoint(x: 86, y: 10), CGPoint(x: 80, y: 60)]
            default: break
            }
            let b = Bitmap(size: PixelSize(width: 96, height: 68), color: .white)
            ShapeRenderer.draw(spec, into: b)
            try assertGolden(b, named: "shape-\(kind.rawValue)")
        }
    }

    func testOutlineAndFillStyles() throws {
        for style in OutlineStyle.allCases where style != .none {
            let fill = FillStyle(rawValue: style.rawValue) ?? .none
            let spec = ShapeSpec(kind: .oval, rect: CGRect(x: 8, y: 8, width: 80, height: 52), outline: style, fill: fill,
                                 outlineColor: RGBA8(r: 0xED, g: 0x1C, b: 0x24), fillColor: RGBA8(r: 0x00, g: 0xA2, b: 0xE8), lineWidth: 8)
            let b = Bitmap(size: PixelSize(width: 96, height: 68), color: .white)
            ShapeRenderer.draw(spec, into: b)
            try assertGolden(b, named: "style-\(style.rawValue)")
        }
    }

    func testRotatedShape() throws {
        let spec = ShapeSpec(kind: .rightArrow, rect: CGRect(x: 18, y: 14, width: 60, height: 40), rotation: .pi / 6, outline: .solid, fill: .solid,
                             outlineColor: .black, fillColor: RGBA8(r: 0x22, g: 0xB1, b: 0x4C), lineWidth: 2)
        let b = Bitmap(size: PixelSize(width: 96, height: 68), color: .white)
        ShapeRenderer.draw(spec, into: b)
        try assertGolden(b, named: "shape-rotated-arrow")
    }
}
