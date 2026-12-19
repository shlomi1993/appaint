import CoreGraphics
import Foundation
import XCTest

@testable import AppaintCore

extension Bitmap {
    /// Builds a bitmap from rows of colors.
    static func from(_ rows: [[RGBA8]]) -> Bitmap {
        let b = Bitmap(width: rows[0].count, height: rows.count)
        for (y, row) in rows.enumerated() {
            for (x, c) in row.enumerated() { b.setPixel(x, y, c.premultiplied) }
        }
        return b
    }

    var colors: [[RGBA8]] {
        (0..<height).map { y in (0..<width).map { x in color(at: x, y) } }
    }

    /// Count of pixels with non-zero alpha.
    var paintedCount: Int {
        var n = 0
        for i in 0..<count where pixels[i] >> 24 != 0 { n += 1 }
        return n
    }

    /// Random noise for byte-exact tests.
    static func noise(_ w: Int, _ h: Int, seed: UInt64 = 42) -> Bitmap {
        var rng = SplitMix64(seed: seed)
        let b = Bitmap(width: w, height: h)
        for i in 0..<b.count {
            let c = RGBA8(
                r: .random(in: 0...255, using: &rng), g: .random(in: 0...255, using: &rng), b: .random(in: 0...255, using: &rng),
                a: .random(in: 0...255, using: &rng))
            b.pixels[i] = c.premultiplied
        }
        return b
    }

    /// Largest per-channel difference to another bitmap.
    func maxDifference(to other: Bitmap) -> Int {
        precondition(size == other.size)
        var m = 0
        for i in 0..<count {
            let a = pixels[i], b = other.pixels[i]
            for s in stride(from: 0, to: 32, by: 8) {
                m = max(m, abs(Int((a >> UInt32(s)) & 0xFF) - Int((b >> UInt32(s)) & 0xFF)))
            }
        }
        return m
    }

    /// Fraction of pixels differing by more than `tolerance` in any channel.
    func differingFraction(to other: Bitmap, tolerance: Int) -> Double {
        precondition(size == other.size)
        var n = 0
        for i in 0..<count {
            let a = pixels[i], b = other.pixels[i]
            for s in stride(from: 0, to: 32, by: 8) where abs(Int((a >> UInt32(s)) & 0xFF) - Int((b >> UInt32(s)) & 0xFF)) > tolerance {
                n += 1
                break
            }
        }
        return Double(n) / Double(count)
    }
}

let red = RGBA8(r: 255, g: 0, b: 0)
let green = RGBA8(r: 0, g: 255, b: 0)
let blue = RGBA8(r: 0, g: 0, b: 255)
let white = RGBA8.white
let black = RGBA8.black
let clear = RGBA8.clear

extension Editor {
    /// Drags from the first point through the rest with the given options.
    func drag(_ points: [CGPoint], button: PointerButton = .primary, shift: Bool = false, option: Bool = false) {
        pointerDown(PointerEvent(points[0], button: button, shift: shift, option: option))
        for p in points.dropFirst() { pointerDragged(PointerEvent(p, button: button, shift: shift, option: option)) }
        pointerUp(PointerEvent(points.last!, button: button, shift: shift, option: option))
    }

    func click(_ p: CGPoint, button: PointerButton = .primary, clickCount: Int = 1) {
        pointerDown(PointerEvent(p, button: button, clickCount: clickCount))
        pointerUp(PointerEvent(p, button: button, clickCount: clickCount))
    }
}

func P(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
