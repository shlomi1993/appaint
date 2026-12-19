import CoreGraphics
import XCTest

@testable import AppaintCore

final class ColorTests: XCTestCase {
    func testPremultiplyRoundTripOpaque() {
        let c = RGBA8(r: 12, g: 200, b: 99)
        XCTAssertEqual(c.premultiplied, 0xFF63_C80C)
        XCTAssertEqual(RGBA8(premultiplied: c.premultiplied), c)
    }

    func testPremultiplyHalfAlpha() {
        let c = RGBA8(r: 200, g: 100, b: 0, a: 128)
        let p = c.premultiplied
        XCTAssertEqual(p >> 24, 128)
        XCTAssertEqual(p & 0xFF, 100)  // 200 * 128 / 255 ≈ 100
        let back = RGBA8(premultiplied: p)
        XCTAssertEqual(Int(back.r), 200, accuracy: 2)
        XCTAssertEqual(Int(back.g), 100, accuracy: 2)
        XCTAssertEqual(back.a, 128)
    }

    func testTransparentIsZero() {
        XCTAssertEqual(RGBA8(r: 50, g: 60, b: 70, a: 0).premultiplied, 0)
        XCTAssertEqual(RGBA8(premultiplied: 0), .clear)
    }

    func testHexParsing() {
        XCTAssertEqual(RGBA8(hexString: "#ED1C24"), RGBA8(r: 0xED, g: 0x1C, b: 0x24))
        XCTAssertEqual(RGBA8(hexString: "fff"), .white)
        XCTAssertNil(RGBA8(hexString: "#12345"))
        XCTAssertNil(RGBA8(hexString: "zzzzzz"))
        XCTAssertEqual(RGBA8(hex: 0x3F48CC).hexString, "#3F48CC")
        XCTAssertEqual(RGBA8(r: 1, g: 2, b: 3, a: 4).description, "#010203@4")
    }

    func testHSVRoundTrip() {
        for p in Palette.standard {
            let back = HSV(p.color).rgb
            XCTAssertEqual(Int(back.r), Int(p.color.r), accuracy: 1, p.name)
            XCTAssertEqual(Int(back.g), Int(p.color.g), accuracy: 1, p.name)
            XCTAssertEqual(Int(back.b), Int(p.color.b), accuracy: 1, p.name)
        }
        XCTAssertEqual(HSV(h: 120, s: 1, v: 1).rgb, green)
        XCTAssertEqual(HSV(h: 240, s: 1, v: 1).rgb, blue)
        XCTAssertEqual(HSV(h: 0, s: 0, v: 1).rgb, white)
        XCTAssertEqual(HSV(red).h, 0)
    }

    func testCGColorRoundTrip() {
        let c = RGBA8(r: 10, g: 20, b: 30)
        XCTAssertEqual(RGBA8(cgColor: c.cgColor), c)
    }

    func testMix() {
        XCTAssertEqual(black.mixed(with: white, 0.5), RGBA8(r: 128, g: 128, b: 128))
    }

    func testPaletteMatchesPaint() {
        XCTAssertEqual(Palette.standard.count, 20)
        XCTAssertEqual(Palette.standard[3].color, RGBA8(hex: 0xED1C24))
        XCTAssertEqual(Palette.standard[19].name, "Lavender")
    }
}

final class GeometryTests: XCTestCase {
    func testRectOps() {
        let a = PixelRect(x: 0, y: 0, width: 10, height: 10)
        let b = PixelRect(x: 5, y: 5, width: 10, height: 10)
        XCTAssertEqual(a.intersection(b), PixelRect(x: 5, y: 5, width: 5, height: 5))
        XCTAssertEqual(a.union(b), PixelRect(x: 0, y: 0, width: 15, height: 15))
        XCTAssertEqual(a.intersection(PixelRect(x: 20, y: 20, width: 1, height: 1)), .zero)
        XCTAssertEqual(PixelRect.zero.union(b), b)
        XCTAssertTrue(a.contains(PixelPoint(x: 9, y: 9)))
        XCTAssertFalse(a.contains(PixelPoint(x: 10, y: 9)))
        XCTAssertEqual(PixelRect(enclosing: CGRect(x: 0.5, y: 0.5, width: 1, height: 1)), PixelRect(x: 0, y: 0, width: 2, height: 2))
        XCTAssertEqual(PixelRect(corner: PixelPoint(x: 3, y: 1), PixelPoint(x: 1, y: 3)), PixelRect(x: 1, y: 1, width: 3, height: 3))
        XCTAssertEqual(a.insetBy(2), PixelRect(x: 2, y: 2, width: 6, height: 6))
        XCTAssertEqual(PixelRect(enclosing: .null), .zero)
    }

    func testConstraints() {
        XCTAssertEqual(constrainTo45(from: .zero, to: P(10, 1)), P(10, 0))
        XCTAssertEqual(constrainTo45(from: .zero, to: P(1, -10)).x, 0, accuracy: 1e-9)
        XCTAssertEqual(constrainTo45(from: .zero, to: P(10, 9)), P(10, 10))
        XCTAssertEqual(constrainTo45(from: .zero, to: P(-7, 6)), P(-7, 7))
        XCTAssertEqual(constrainToSquare(from: .zero, to: P(5, -3)), P(5, -5))
    }
}

final class BitmapTests: XCTestCase {
    func testNewBitmapIsTransparent() {
        let b = Bitmap(width: 3, height: 2)
        XCTAssertEqual(b.paintedCount, 0)
        XCTAssertEqual(b.byteCount, 24)
    }

    func testFillAndRect() {
        let b = Bitmap(width: 4, height: 4)
        b.fill(red, in: PixelRect(x: 1, y: 1, width: 2, height: 2))
        XCTAssertEqual(b.paintedCount, 4)
        XCTAssertEqual(b.color(at: 1, 1), red)
        XCTAssertEqual(b.color(at: 0, 0), clear)
        b.fill(blue, in: PixelRect(x: -5, y: -5, width: 6, height: 6))
        XCTAssertEqual(b.color(at: 0, 0), blue)
    }

    func testCropReplaceAndOutOfBounds() {
        let b = Bitmap.from([[red, green], [blue, white]])
        let c = b.cropped(to: PixelRect(x: 1, y: 0, width: 2, height: 2))
        XCTAssertEqual(c.colors, [[green, clear], [white, clear]])
        let d = Bitmap(width: 3, height: 3)
        d.replace(with: b, at: PixelPoint(x: 2, y: 2))
        XCTAssertEqual(d.color(at: 2, 2), red)
        XCTAssertEqual(d.paintedCount, 1)
    }

    func testSwapPixelsIsInvolution() {
        let b = Bitmap.noise(16, 16)
        let original = b.copy()
        let r = PixelRect(x: 3, y: 4, width: 7, height: 5)
        var data = [UInt32](repeating: 0x1234_5678, count: r.area)
        b.swapPixels(r, with: &data)
        XCTAssertFalse(b.isPixelEqual(to: original))
        b.swapPixels(r, with: &data)
        XCTAssertTrue(b.isPixelEqual(to: original))
    }

    func testReadPixels() {
        let b = Bitmap.from([[red, green], [blue, white]])
        XCTAssertEqual(b.readPixels(PixelRect(x: 0, y: 1, width: 2, height: 1)), [blue.premultiplied, white.premultiplied])
    }

    func testMakeImageRoundTrip() {
        let b = Bitmap.noise(9, 7)
        let back = Bitmap(image: b.makeImage())
        XCTAssertLessThanOrEqual(back.maxDifference(to: b), 1)
        XCTAssertNil(b.makeImage(of: PixelRect(x: 20, y: 20, width: 2, height: 2)))
    }

    func testContextIsTopLeft() {
        let b = Bitmap(width: 4, height: 4)
        b.context.setFillColor(red.cgColor)
        b.context.fill(CGRect(x: 0, y: 0, width: 4, height: 1))
        XCTAssertEqual(b.color(at: 0, 0), red)
        XCTAssertEqual(b.color(at: 0, 3), clear)
    }

    func testOpaqueBoundsAndRemoveColor() {
        let b = Bitmap(width: 5, height: 5)
        XCTAssertNil(b.opaqueBounds())
        b.setPixel(1, 2, red.premultiplied)
        b.setPixel(3, 3, white.premultiplied)
        XCTAssertEqual(b.opaqueBounds(), PixelRect(x: 1, y: 2, width: 3, height: 2))
        b.removeColor(white)
        XCTAssertEqual(b.opaqueBounds(), PixelRect(x: 1, y: 2, width: 1, height: 1))
    }

    func testFlattenedOverWhite() {
        let b = Bitmap.from([[RGBA8(r: 0, g: 0, b: 0, a: 128), clear]])
        let f = b.flattenedOver(.white)
        XCTAssertEqual(f.color(at: 1, 0), white)
        XCTAssertEqual(Int(f.color(at: 0, 0).r), 127, accuracy: 1)
        XCTAssertEqual(f.color(at: 0, 0).a, 255)
    }

    func testBlendWithOpacity() {
        let b = Bitmap(size: PixelSize(width: 1, height: 1), color: white)
        b.blend(Bitmap.from([[black]]), at: PixelPoint(x: 0, y: 0), opacity: 0.5)
        XCTAssertEqual(Int(b.color(at: 0, 0).r), 127, accuracy: 1)
    }
}

final class CompositorTests: XCTestCase {
    /// Float reference for premultiplied source-over with opacity.
    func reference(_ layers: [(Bitmap, Double, Bool)], x: Int, y: Int) -> (Double, Double, Double, Double) {
        var d = (0.0, 0.0, 0.0, 0.0)
        for (b, o, visible) in layers where visible {
            let p = b.pixel(x, y)
            let s = (Double(p & 0xFF) * o, Double((p >> 8) & 0xFF) * o, Double((p >> 16) & 0xFF) * o, Double(p >> 24) * o)
            let k = 1 - s.3 / 255
            d = (s.0 + d.0 * k, s.1 + d.1 * k, s.2 + d.2 * k, s.3 + d.3 * k)
        }
        return d
    }

    func testCompositingMatchesFloatReference() {
        let size = PixelSize(width: 32, height: 24)
        let l0 = Layer(name: "0", bitmap: Bitmap.noise(32, 24, seed: 1), opacity: 1)
        let l1 = Layer(name: "1", bitmap: Bitmap.noise(32, 24, seed: 2), opacity: 0.6)
        let l2 = Layer(name: "2", bitmap: Bitmap.noise(32, 24, seed: 3), isVisible: false)
        let l3 = Layer(name: "3", bitmap: Bitmap.noise(32, 24, seed: 4), opacity: 0.25)
        let doc = Document(size: size, layers: [l0, l1, l2, l3])
        let out = doc.flattened()
        let layers = [l0, l1, l2, l3].map { ($0.bitmap, $0.opacity, $0.isVisible) }
        var worst = 0.0
        for y in 0..<24 {
            for x in 0..<32 {
                let r = reference(layers, x: x, y: y)
                let p = out.pixel(x, y)
                worst = max(worst, abs(Double(p & 0xFF) - r.0), abs(Double((p >> 8) & 0xFF) - r.1))
                worst = max(worst, abs(Double((p >> 16) & 0xFF) - r.2), abs(Double(p >> 24) - r.3))
            }
        }
        XCTAssertLessThanOrEqual(worst, 3, "integer compositing drifts from the float reference")
    }

    func testOpaqueTopLayerWins() {
        let doc = Document(size: PixelSize(width: 2, height: 2), background: white)
        let top = Layer(name: "top", bitmap: Bitmap(size: doc.size, color: red))
        let d2 = Document(size: doc.size, layers: [doc.layers[0], top])
        XCTAssertEqual(d2.flattened().color(at: 1, 1), red)
        top.opacity = 0
        XCTAssertEqual(d2.flattened().color(at: 1, 1), white)
    }

    func testFloatingDrawsAboveActiveLayerOnly() {
        let size = PixelSize(width: 4, height: 1)
        let bottom = Layer(name: "b", bitmap: Bitmap(size: size, color: white))
        let top = Layer(name: "t", bitmap: Bitmap(size: size))
        top.bitmap.setPixel(0, 0, blue.premultiplied)
        let doc = Document(size: size, layers: [bottom, top], activeLayerIndex: 0)
        doc.floating = FloatingImage(source: Bitmap.from([[red, red]]), frame: PixelRect(x: 0, y: 0, width: 2, height: 1), origin: .paste)
        let out = doc.flattened()
        XCTAssertEqual(out.color(at: 0, 0), blue, "upper layer covers the floating image of the layer below")
        XCTAssertEqual(out.color(at: 1, 0), red)
        XCTAssertEqual(out.color(at: 2, 0), white)
        XCTAssertEqual(doc.flattened(includeFloating: false).color(at: 1, 0), white)
    }

    func testFloatingScaledPresentation() {
        let f = FloatingImage(source: Bitmap.from([[red, blue]]), frame: PixelRect(x: 0, y: 0, width: 4, height: 2), origin: .paste)
        XCTAssertEqual(f.presented.colors, [[red, red, blue, blue], [red, red, blue, blue]])
        f.frame = PixelRect(x: 0, y: 0, width: 2, height: 1)
        XCTAssertTrue(f.presented === f.source)
    }

    func testCacheUpdatesDirtyRectAndReallocates() {
        let doc = Document(size: PixelSize(width: 300, height: 300), background: white)
        let cache = CompositeCache(document: doc)
        doc.activeLayer.bitmap.fill(red, in: PixelRect(x: 10, y: 10, width: 5, height: 5))
        XCTAssertEqual(cache.bitmap.color(at: 12, 12), white)
        cache.update(PixelRect(x: 10, y: 10, width: 5, height: 5))
        XCTAssertEqual(cache.bitmap.color(at: 12, 12), red)
        // Large composites take the parallel path.
        cache.updateAll()
        XCTAssertEqual(cache.bitmap.color(at: 299, 299), white)
        doc.restore(
            Document.Snapshot(
                size: PixelSize(width: 5, height: 5), layers: [Layer(name: "x", bitmap: Bitmap(size: PixelSize(width: 5, height: 5), color: blue))],
                activeLayerIndex: 0))
        XCTAssertEqual(cache.update(.zero), PixelRect(x: 0, y: 0, width: 5, height: 5))
        XCTAssertEqual(cache.bitmap.color(at: 4, 4), blue)
    }

    func testPixelMathEdges() {
        XCTAssertEqual(PixelMath.over(0, 0xFF00_00FF), 0xFF00_00FF)
        XCTAssertEqual(PixelMath.over(0xFFFF_FFFF, 0xFF00_00FF), 0xFFFF_FFFF)
        XCTAssertEqual(PixelMath.scale(0xFFFF_FFFF, 256), 0xFFFF_FFFF)
        XCTAssertEqual(PixelMath.scale(0xFFFF_FFFF, 0), 0)
        XCTAssertEqual(PixelMath.mul255(0xFFFF_FFFF, 255), 0xFFFF_FFFF)
        XCTAssertEqual(PixelMath.mul255(0xFFFF_FFFF, 0), 0)
        XCTAssertEqual(PixelMath.opacity256(0.5), 128)
    }
}
