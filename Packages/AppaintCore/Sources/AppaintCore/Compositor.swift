import Dispatch
import Foundation

/// Composites a document's visible layers with source-over and per-layer opacity.
public enum Compositor {
    /// Rows per parallel chunk for large composites.
    static let chunkRows = 64

    /// Composites `rect` of `document` into `out` (same size as the document), replacing the
    /// pixels of `rect`. The floating image, when present, is drawn right above the active layer.
    public static func composite(document: Document, into out: Bitmap, rect: PixelRect, includeFloating: Bool = true) {
        let r = rect.intersection(document.bounds)
        guard !r.isEmpty, out.width == document.size.width, out.height == document.size.height else { return }

        struct Source {
            let pixels: UnsafeMutablePointer<UInt32>
            let width: Int
            let frame: PixelRect
            let opacity: UInt32
        }
        var sources: [Source] = []
        sources.reserveCapacity(document.layers.count + 1)
        for (i, layer) in document.layers.enumerated() {
            if layer.isVisible && layer.opacity > 0 {
                sources.append(
                    Source(
                        pixels: layer.bitmap.pixels, width: layer.bitmap.width, frame: document.bounds,
                        opacity: PixelMath.opacity256(layer.opacity)))
            }
            if includeFloating, i == document.activeLayerIndex, let f = document.floating, layer.isVisible {
                let b = f.presented
                sources.append(
                    Source(
                        pixels: b.pixels, width: b.width,
                        frame: PixelRect(x: f.frame.x, y: f.frame.y, width: b.width, height: b.height),
                        opacity: PixelMath.opacity256(layer.opacity)))
            }
        }

        let outPixels = out.pixels
        let outWidth = out.width
        let compositeRows: (Int, Int) -> Void = { y0, y1 in
            for y in y0..<y1 {
                let dst = outPixels + y * outWidth + r.x
                dst.update(repeating: 0, count: r.width)
                for s in sources {
                    guard y >= s.frame.minY, y < s.frame.maxY else { continue }
                    let x0 = max(r.minX, s.frame.minX), x1 = min(r.maxX, s.frame.maxX)
                    guard x1 > x0 else { continue }
                    let src = s.pixels + (y - s.frame.minY) * s.width + (x0 - s.frame.minX)
                    PixelMath.blendRow(src: src, dst: dst + (x0 - r.x), count: x1 - x0, opacity: s.opacity)
                }
            }
        }

        if r.area < 128 * 1024 {
            compositeRows(r.minY, r.maxY)
        } else {
            let chunks = (r.height + chunkRows - 1) / chunkRows
            DispatchQueue.concurrentPerform(iterations: chunks) { c in
                let y0 = r.minY + c * chunkRows
                compositeRows(y0, min(r.maxY, y0 + chunkRows))
            }
        }
    }
}

/// Keeps a composite bitmap in sync with a document, updated in dirty rectangles.
public final class CompositeCache {
    public private(set) var bitmap: Bitmap
    public let document: Document

    public init(document: Document) {
        self.document = document
        bitmap = Bitmap(size: document.size)
        Compositor.composite(document: document, into: bitmap, rect: document.bounds)
    }

    /// Recomposites `rect`. Reallocates when the document size changed; returns the rect that
    /// actually changed (the whole canvas after a reallocation).
    @discardableResult
    public func update(_ rect: PixelRect) -> PixelRect {
        if bitmap.size != document.size {
            bitmap = Bitmap(size: document.size)
            Compositor.composite(document: document, into: bitmap, rect: document.bounds)
            return document.bounds
        }
        let r = rect.intersection(document.bounds)
        Compositor.composite(document: document, into: bitmap, rect: r)
        return r
    }

    public func updateAll() {
        update(document.bounds)
    }
}
