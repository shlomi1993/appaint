import CoreGraphics
import XCTest

@testable import AppaintCore

final class FloodFillTests: XCTestCase {
    func testFillsEnclosedRegionOnly() {
        // A 7×7 white canvas with a black square outline from (1,1) to (5,5).
        let b = Bitmap(size: PixelSize(width: 7, height: 7), color: white)
        for i in 1...5 {
            for (x, y) in [(i, 1), (i, 5), (1, i), (5, i)] { b.setPixel(x, y, black.premultiplied) }
        }
        let r = FloodFill.fill(b, from: PixelPoint(x: 3, y: 3), with: red)
        XCTAssertEqual(r, PixelRect(x: 2, y: 2, width: 3, height: 3))
        XCTAssertEqual(b.color(at: 3, 3), red)
        XCTAssertEqual(b.color(at: 2, 4), red)
        XCTAssertEqual(b.color(at: 1, 1), black)
        XCTAssertEqual(b.color(at: 0, 0), white)
    }

    func testFourConnectedDoesNotLeakThroughDiagonals() {
        // Diagonal black wall; the fill must stay on its side.
        let b = Bitmap(size: PixelSize(width: 4, height: 4), color: white)
        for i in 0..<4 { b.setPixel(i, 3 - i, black.premultiplied) }
        FloodFill.fill(b, from: PixelPoint(x: 0, y: 0), with: red)
        XCTAssertEqual(b.colors[0], [red, red, red, black])
        XCTAssertEqual(b.colors[3], [black, white, white, white])
    }

    func testAntialiasedEdgesAreLeftAlone() {
        let grey = RGBA8(r: 128, g: 128, b: 128)
        let b = Bitmap.from([[white, grey, black, grey, white]])
        FloodFill.fill(b, from: PixelPoint(x: 0, y: 0), with: red)
        XCTAssertEqual(b.colors[0], [red, grey, black, grey, white])
    }

    func testFillWithSameColorIsNoOp() {
        let b = Bitmap(size: PixelSize(width: 3, height: 3), color: red)
        XCTAssertEqual(FloodFill.fill(b, from: PixelPoint(x: 1, y: 1), with: red), .zero)
        XCTAssertEqual(FloodFill.fill(b, from: PixelPoint(x: 9, y: 1), with: blue), .zero)
    }

    func testFillsTransparentArea() {
        let b = Bitmap(width: 5, height: 5)
        let r = FloodFill.fill(b, from: PixelPoint(x: 2, y: 2), with: blue)
        XCTAssertEqual(r, b.bounds)
        XCTAssertEqual(b.paintedCount, 25)
    }

    func testSpiralMaze() {
        // A spiral forces many span pushes in both directions.
        let n = 41
        let b = Bitmap(size: PixelSize(width: n, height: n), color: white)
        var (x0, y0, x1, y1) = (0, 0, n - 1, n - 1)
        var gapSide = 0
        while x1 - x0 > 3 {
            for x in x0...x1 { b.setPixel(x, y0, black.premultiplied) }
            for y in y0...y1 { b.setPixel(x1, y, black.premultiplied) }
            for x in x0...x1 { b.setPixel(x, y1, black.premultiplied) }
            for y in (y0 + 2)...y1 { b.setPixel(x0, y, black.premultiplied) }
            x0 += 2
            y0 += 2
            x1 -= 2
            y1 -= 2
            gapSide += 1
        }
        let whiteBefore = (0..<b.count).filter { b.pixels[$0] == white.premultiplied }.count
        FloodFill.fill(b, from: PixelPoint(x: n / 2, y: n / 2), with: red)
        let redAfter = (0..<b.count).filter { b.pixels[$0] == red.premultiplied }.count
        XCTAssertGreaterThan(redAfter, whiteBefore / 2)
    }

    func testFillRespectsSelectionMask() {
        let b = Bitmap(size: PixelSize(width: 6, height: 6), color: white)
        let sel = Selection.rectangle(PixelRect(x: 0, y: 0, width: 3, height: 6), canvasSize: b.size)!
        FloodFill.fill(b, from: PixelPoint(x: 1, y: 1), with: red, mask: sel)
        XCTAssertEqual(b.color(at: 2, 5), red)
        XCTAssertEqual(b.color(at: 3, 0), white)
        XCTAssertEqual(FloodFill.fill(b, from: PixelPoint(x: 4, y: 4), with: blue, mask: sel), .zero)
    }
}

final class SelectionTests: XCTestCase {
    let size = PixelSize(width: 10, height: 10)

    func testRectangleSelection() {
        let s = Selection.rectangle(PixelRect(x: 2, y: 3, width: 4, height: 2), canvasSize: size)!
        XCTAssertEqual(s.bounds, PixelRect(x: 2, y: 3, width: 4, height: 2))
        XCTAssertTrue(s.isRectangular)
        XCTAssertTrue(s.contains(PixelPoint(x: 2, y: 3)))
        XCTAssertFalse(s.contains(PixelPoint(x: 6, y: 3)))
        XCTAssertNil(Selection.rectangle(PixelRect(x: 20, y: 20, width: 2, height: 2), canvasSize: size))
        // Clipped to the canvas.
        XCTAssertEqual(Selection.rectangle(PixelRect(x: -5, y: 8, width: 10, height: 10), canvasSize: size)!.bounds, PixelRect(x: 0, y: 8, width: 5, height: 2))
    }

    func testFreeformTriangleCoverage() {
        let s = Selection(shape: .freeform([P(0, 0), P(10, 0), P(0, 10)]), canvasSize: size)!
        XCTAssertTrue(s.contains(PixelPoint(x: 0, y: 0)))
        XCTAssertTrue(s.contains(PixelPoint(x: 4, y: 4)))
        XCTAssertFalse(s.contains(PixelPoint(x: 6, y: 6)))
        XCTAssertFalse(s.contains(PixelPoint(x: 9, y: 9)))
        XCTAssertFalse(s.isRectangular)
        XCTAssertNil(Selection(shape: .freeform([P(0, 0), P(1, 1)]), canvasSize: size))
    }

    func testInvert() {
        let s = Selection.rectangle(PixelRect(x: 0, y: 0, width: 5, height: 10), canvasSize: size)!
        let inv = s.invertedSelection()!
        XCTAssertFalse(inv.contains(PixelPoint(x: 0, y: 0)))
        XCTAssertTrue(inv.contains(PixelPoint(x: 5, y: 0)))
        XCTAssertEqual(inv.bounds, PixelRect(x: 5, y: 0, width: 5, height: 10))
        XCTAssertNil(Selection.all(size).invertedSelection())
        XCTAssertEqual(inv.invertedSelection()!.bounds, s.bounds)
    }

    func testExtractClearFill() {
        let b = Bitmap(size: size, color: red)
        let s = Selection(shape: .freeform([P(0, 0), P(10, 0), P(0, 10)]), canvasSize: size)!
        let piece = s.extract(from: b)
        XCTAssertEqual(piece.size, s.bounds.size)
        XCTAssertEqual(piece.size, PixelSize(width: 9, height: 9), "pixel centers decide membership")
        XCTAssertEqual(piece.color(at: 0, 0), red)
        XCTAssertEqual(piece.color(at: 8, 8), clear)
        s.clear(in: b)
        XCTAssertEqual(b.color(at: 0, 0), clear)
        XCTAssertEqual(b.color(at: 9, 9), red)
        s.fill(in: b, with: blue)
        XCTAssertEqual(b.color(at: 1, 1), blue)
        let rect = Selection.rectangle(PixelRect(x: 8, y: 8, width: 2, height: 2), canvasSize: size)!
        rect.clear(in: b)
        XCTAssertEqual(b.color(at: 9, 9), clear)
    }

    func testOutlinePath() {
        let s = Selection.rectangle(PixelRect(x: 1, y: 1, width: 2, height: 2), canvasSize: size)!
        XCTAssertEqual(s.outlinePath.boundingBoxOfPath, CGRect(x: 1, y: 1, width: 2, height: 2))
        XCTAssertEqual(s.invertedSelection()!.outlinePath.boundingBoxOfPath, CGRect(x: 0, y: 0, width: 10, height: 10))
        let f = Selection(shape: .freeform([P(1, 1), P(5, 1), P(1, 5)]), canvasSize: size)!
        XCTAssertEqual(f.outlinePath.boundingBoxOfPath, CGRect(x: 1, y: 1, width: 4, height: 4))
    }
}

final class HistoryTests: XCTestCase {
    func testPixelPatchUndoIsByteIdentical() {
        let doc = Document(size: PixelSize(width: 64, height: 64))
        let layer = doc.activeLayer
        layer.bitmap.copyPixels(from: Bitmap.noise(64, 64))
        let before = layer.bitmap.copy()
        let rect = PixelRect(x: 5, y: 7, width: 30, height: 20)
        let saved = layer.bitmap.readPixels(rect)
        layer.bitmap.fill(red, in: rect)
        let after = layer.bitmap.copy()
        let patch = PixelPatch(name: "x", layer: layer, rect: rect, before: saved)
        XCTAssertEqual(patch.undo(doc), rect)
        XCTAssertTrue(layer.bitmap.isPixelEqual(to: before))
        _ = patch.redo(doc)
        XCTAssertTrue(layer.bitmap.isPixelEqual(to: after))
        XCTAssertEqual(patch.byteCost, rect.area * 4 + 64)
    }

    func testBackupInitializerAndBounds() {
        let doc = Document(size: PixelSize(width: 8, height: 8))
        let backup = doc.activeLayer.bitmap.copy()
        XCTAssertNil(PixelPatch(name: "x", layer: doc.activeLayer, rect: PixelRect(x: 20, y: 20, width: 2, height: 2), backup: backup))
        XCTAssertNotNil(PixelPatch(name: "x", layer: doc.activeLayer, rect: PixelRect(x: 6, y: 6, width: 5, height: 5), backup: backup))
    }

    func testStacksAndRedoClearing() {
        let h = History()
        let doc = Document(size: PixelSize(width: 4, height: 4))
        let c1 = LayerPropertyChange(name: "a", layer: doc.activeLayer, before: .init(doc.activeLayer), after: .init(name: "A", isVisible: true, opacity: 1))
        h.push(c1)
        XCTAssertTrue(h.canUndo)
        XCTAssertEqual(h.undoName, "a")
        h.undo(doc)
        XCTAssertTrue(h.canRedo)
        XCTAssertEqual(h.redoName, "a")
        h.push(LayerPropertyChange(name: "b", layer: doc.activeLayer, before: .init(doc.activeLayer), after: .init(doc.activeLayer)))
        XCTAssertFalse(h.canRedo, "a new edit clears redo")
        XCTAssertNil(h.redo(doc))
        h.removeAll()
        XCTAssertNil(h.undo(doc))
        XCTAssertEqual(h.totalBytes, 0)
    }

    func testMemoryBoundEvictsOldest() {
        let doc = Document(size: PixelSize(width: 100, height: 100))
        let h = History(byteLimit: 100_000)
        for i in 0..<10 {
            h.push(
                PixelPatch(
                    name: "\(i)", layer: doc.activeLayer, rect: PixelRect(x: 0, y: 0, width: 100, height: 100), before: [UInt32](repeating: 0, count: 10_000)))
        }
        XCTAssertLessThanOrEqual(h.totalBytes, 100_000)
        XCTAssertEqual(h.undoStack.count, 2)
        XCTAssertEqual(h.evictedCount, 8)
        XCTAssertEqual(h.undoStack.first?.name, "8")
        h.byteLimit = 10
        XCTAssertEqual(h.undoStack.count, 1, "the newest command always stays")
    }

    func testSnapshotChangeAndComposite() {
        let doc = Document(size: PixelSize(width: 4, height: 4))
        let before = doc.snapshot
        let newLayer = Layer(name: "L", bitmap: Bitmap(size: doc.size))
        let after = Document.Snapshot(size: doc.size, layers: doc.layers + [newLayer], activeLayerIndex: 1)
        doc.restore(after)
        let change = SnapshotChange(name: "Add", before: before, after: after)
        XCTAssertGreaterThan(change.byteCost, 0)
        let prop = LayerPropertyChange(name: "Hide", layer: newLayer, before: .init(newLayer), after: .init(name: "L", isVisible: false, opacity: 1))
        _ = prop.redo(doc)
        let composite = CompositeCommand(name: "Both", commands: [change, prop])
        XCTAssertNil(composite.undo(doc))
        XCTAssertEqual(doc.layers.count, 1)
        XCTAssertTrue(newLayer.isVisible)
        XCTAssertNil(composite.redo(doc))
        XCTAssertEqual(doc.layers.count, 2)
        XCTAssertFalse(newLayer.isVisible)
        XCTAssertEqual(composite.byteCost, change.byteCost + prop.byteCost)
    }

    func testCompositeOfPatchesReportsUnion() {
        let doc = Document(size: PixelSize(width: 10, height: 10))
        let l = doc.activeLayer
        let a = PixelPatch(
            name: "a", layer: l, rect: PixelRect(x: 0, y: 0, width: 2, height: 2), before: l.bitmap.readPixels(PixelRect(x: 0, y: 0, width: 2, height: 2)))
        let b = PixelPatch(
            name: "b", layer: l, rect: PixelRect(x: 5, y: 5, width: 2, height: 2), before: l.bitmap.readPixels(PixelRect(x: 5, y: 5, width: 2, height: 2)))
        XCTAssertEqual(CompositeCommand(name: "c", commands: [a, b]).undo(doc), PixelRect(x: 0, y: 0, width: 7, height: 7))
    }
}

final class ImageOpsTests: XCTestCase {
    // 3×2 pattern:
    // R G B
    // W . K   (. = clear, K = black)
    let pattern = Bitmap.from([[red, green, blue], [white, clear, black]])

    func testFlips() {
        XCTAssertEqual(ImageOps.flip(pattern, .horizontal).colors, [[blue, green, red], [black, clear, white]])
        XCTAssertEqual(ImageOps.flip(pattern, .vertical).colors, [[white, clear, black], [red, green, blue]])
    }

    func testRotations() {
        XCTAssertEqual(ImageOps.rotate(pattern, .right90).colors, [[white, red], [clear, green], [black, blue]])
        XCTAssertEqual(ImageOps.rotate(pattern, .left90).colors, [[blue, black], [green, clear], [red, white]])
        XCTAssertEqual(ImageOps.rotate(pattern, .half).colors, [[black, clear, white], [blue, green, red]])
    }

    func testFourRightRotationsAreIdentity() {
        let n = Bitmap.noise(13, 7)
        var b = n
        for _ in 0..<4 { b = ImageOps.rotate(b, .right90) }
        XCTAssertTrue(b.isPixelEqual(to: n))
        XCTAssertTrue(ImageOps.rotate(ImageOps.rotate(n, .left90), .right90).isPixelEqual(to: n))
        XCTAssertTrue(ImageOps.flip(ImageOps.flip(n, .horizontal), .horizontal).isPixelEqual(to: n))
    }

    func testResizeNearestAndSmooth() {
        let up = ImageOps.resize(Bitmap.from([[red, blue]]), to: PixelSize(width: 4, height: 2), smooth: false)
        XCTAssertEqual(up.colors, [[red, red, blue, blue], [red, red, blue, blue]])
        let flat = Bitmap(size: PixelSize(width: 10, height: 10), color: green)
        let smooth = ImageOps.resize(flat, to: PixelSize(width: 3, height: 7))
        XCTAssertEqual(smooth.size, PixelSize(width: 3, height: 7))
        XCTAssertEqual(smooth.color(at: 1, 3), green)
        XCTAssertTrue(ImageOps.resize(flat, to: flat.size).isPixelEqual(to: flat))
    }

    func testSkew() {
        XCTAssertEqual(ImageOps.skewedSize(PixelSize(width: 100, height: 50), horizontal: 45, vertical: 0), PixelSize(width: 150, height: 50))
        XCTAssertEqual(ImageOps.skewedSize(PixelSize(width: 100, height: 50), horizontal: 0, vertical: -45), PixelSize(width: 100, height: 150))
        let b = Bitmap(size: PixelSize(width: 20, height: 10), color: red)
        let s = ImageOps.skew(b, horizontal: 45, vertical: 0, background: white)
        XCTAssertEqual(s.size, PixelSize(width: 30, height: 10))
        // Edges are antialiased along the slant; check pixels fully inside or outside.
        XCTAssertEqual(s.color(at: 2, 0), red, "top row starts near x = 0 for a positive horizontal skew")
        XCTAssertEqual(s.color(at: 0, 9), white)
        XCTAssertEqual(s.color(at: 26, 9), red)
        XCTAssertEqual(s.color(at: 29, 0), white)
        let neg = ImageOps.skew(b, horizontal: -45, vertical: 0)
        XCTAssertEqual(neg.color(at: 3, 9), red)
        XCTAssertEqual(neg.color(at: 0, 0), clear)
        XCTAssertTrue(ImageOps.skew(b, horizontal: 0, vertical: 0).isPixelEqual(to: b))
    }

    func testCanvasResizeAndCrop() {
        let grown = ImageOps.resizeCanvas(pattern, to: PixelSize(width: 4, height: 3), background: white)
        XCTAssertEqual(grown.colors[0], [red, green, blue, white])
        XCTAssertEqual(grown.colors[2], [white, white, white, white])
        let shrunk = ImageOps.resizeCanvas(pattern, to: PixelSize(width: 1, height: 1))
        XCTAssertEqual(shrunk.colors, [[red]])
        XCTAssertEqual(ImageOps.crop(pattern, to: PixelRect(x: 1, y: 0, width: 2, height: 1)).colors, [[green, blue]])
    }
}

final class CodecTests: XCTestCase {
    func testFormatMetadata() {
        XCTAssertEqual(ImageFormat(fileExtension: "JPG"), .jpeg)
        XCTAssertEqual(ImageFormat(fileExtension: "tif"), .tiff)
        XCTAssertEqual(ImageFormat(fileExtension: "heif"), .heic)
        XCTAssertNil(ImageFormat(fileExtension: "psd"))
        XCTAssertEqual(ImageFormat(utType: .png), .png)
        XCTAssertFalse(ImageFormat.jpeg.supportsTransparency)
        XCTAssertTrue(ImageFormat.heic.supportsQuality)
        for f in ImageFormat.allCases {
            XCTAssertFalse(f.displayName.isEmpty)
            XCTAssertEqual(ImageFormat(fileExtension: f.fileExtension), f)
            XCTAssertEqual(f.id, f.rawValue)
        }
    }

    /// An opaque picture with flat regions (fair to lossy codecs).
    func sample() -> Bitmap {
        let b = Bitmap(size: PixelSize(width: 64, height: 48), color: white)
        b.fill(red, in: PixelRect(x: 0, y: 0, width: 32, height: 24))
        b.fill(blue, in: PixelRect(x: 32, y: 24, width: 32, height: 24))
        b.fill(RGBA8(hex: 0x22B14C), in: PixelRect(x: 8, y: 30, width: 16, height: 10))
        return b
    }

    func roundTrip(_ format: ImageFormat, _ b: Bitmap) throws -> Bitmap {
        let data = try ImageCodec.encode(b, as: format, quality: 1)
        XCTAssertGreaterThan(data.count, 0)
        return try ImageCodec.decodeBitmap(data)
    }

    func testLosslessFormatsRoundTripExactly() throws {
        for format in [ImageFormat.png, .tiff, .bmp, .gif] {
            let b = sample()
            let back = try roundTrip(format, b)
            XCTAssertEqual(back.size, b.size, format.displayName)
            XCTAssertEqual(back.maxDifference(to: b), 0, format.displayName)
        }
    }

    func testPNGAndTIFFKeepTransparency() throws {
        for format in [ImageFormat.png, .tiff] {
            let b = Bitmap(width: 4, height: 4)
            b.setPixel(1, 1, red.premultiplied)
            b.setPixel(2, 2, RGBA8(r: 0, g: 0, b: 255, a: 128).premultiplied)
            let back = try roundTrip(format, b)
            XCTAssertEqual(back.color(at: 0, 0), clear, format.displayName)
            XCTAssertEqual(back.color(at: 1, 1), red, format.displayName)
            XCTAssertEqual(Int(back.color(at: 2, 2).a), 128, accuracy: 1, format.displayName)
        }
    }

    func testOpaqueFormatsFlattenOverWhite() throws {
        let b = Bitmap(width: 4, height: 4)
        b.setPixel(1, 1, red.premultiplied)
        for format in [ImageFormat.bmp, .jpeg] {
            let back = try roundTrip(format, b)
            XCTAssertEqual(back.color(at: 3, 3).a, 255, format.displayName)
            XCTAssertGreaterThan(back.color(at: 3, 3).r, 240, format.displayName)
        }
    }

    func testLossyFormatsStayClose() throws {
        for format in [ImageFormat.jpeg, .heic] {
            let b = sample()
            let back = try roundTrip(format, b)
            XCTAssertEqual(back.size, b.size, format.displayName)
            XCTAssertLessThan(back.differingFraction(to: b, tolerance: 40), 0.05, format.displayName)
        }
    }

    func testJPEGQualityAffectsSize() throws {
        let b = Bitmap.noise(64, 64).flattenedOver(.white)
        let small = try ImageCodec.encode(b, as: .jpeg, quality: 0.1)
        let big = try ImageCodec.encode(b, as: .jpeg, quality: 1)
        XCTAssertLessThan(small.count, big.count)
    }

    func testGarbageIsRejected() {
        XCTAssertThrowsError(try ImageCodec.decode(Data([1, 2, 3, 4]))) { error in
            XCTAssertEqual(error as? ImageCodecError, .unreadable)
        }
        XCTAssertNotNil(ImageCodecError.unreadable.errorDescription)
        XCTAssertNotNil(ImageCodecError.tooLarge(PixelSize(width: 1, height: 1)).errorDescription)
        XCTAssertNotNil(ImageCodecError.encodeFailed(.png).errorDescription)
    }

    func testDocumentFromImage() throws {
        let data = try ImageCodec.encode(sample(), as: .png)
        let doc = Document(image: try ImageCodec.decode(data))
        XCTAssertEqual(doc.size, PixelSize(width: 64, height: 48))
        XCTAssertEqual(doc.layers.first?.name, "Background")
        XCTAssertEqual(doc.flattened().color(at: 0, 0), red)
    }
}
