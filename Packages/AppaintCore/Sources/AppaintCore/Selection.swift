import CoreGraphics
import Foundation

/// An immutable selection: a rectangle or free-form outline in canvas coordinates, optionally
/// inverted. Pixel coverage is aliased (a pixel is selected if its center is inside), as in Paint.
public final class Selection {
    public enum Shape: Equatable {
        case rectangle(PixelRect)
        case freeform([CGPoint])
    }

    public let shape: Shape
    public let inverted: Bool
    public let canvasSize: PixelSize

    /// Coverage mask over `maskRect` (1 byte per pixel, 0 or 255).
    public let maskRect: PixelRect
    private let mask: [UInt8]

    public init?(shape: Shape, canvasSize: PixelSize, inverted: Bool = false) {
        self.shape = shape
        self.inverted = inverted
        self.canvasSize = canvasSize
        let canvas = canvasSize.bounds
        let shapeRect: PixelRect
        switch shape {
        case .rectangle(let r):
            shapeRect = r.intersection(canvas)
        case .freeform(let pts):
            guard pts.count >= 3 else { return nil }
            let path = CGMutablePath()
            path.addLines(between: pts)
            path.closeSubpath()
            shapeRect = PixelRect(enclosing: path.boundingBoxOfPath).intersection(canvas)
        }
        if !inverted && shapeRect.isEmpty { return nil }
        maskRect = inverted ? canvas : shapeRect
        mask = Selection.rasterize(shape: shape, inverted: inverted, into: maskRect)
        if !mask.contains(255) { return nil }
    }

    public static func rectangle(_ rect: PixelRect, canvasSize: PixelSize) -> Selection? {
        Selection(shape: .rectangle(rect), canvasSize: canvasSize)
    }

    public static func all(_ canvasSize: PixelSize) -> Selection {
        Selection(shape: .rectangle(canvasSize.bounds), canvasSize: canvasSize)!
    }

    /// The selection with the opposite pixels selected (nil if that's nothing).
    public func invertedSelection() -> Selection? {
        Selection(shape: shape, canvasSize: canvasSize, inverted: !inverted)
    }

    /// Tight bounding box of the selected pixels.
    public lazy var bounds: PixelRect = {
        var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min
        for y in 0..<maskRect.height {
            for x in 0..<maskRect.width where mask[y * maskRect.width + x] != 0 {
                minX = min(minX, x)
                maxX = max(maxX, x)
                minY = min(minY, y)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return .zero }
        return PixelRect(x: maskRect.x + minX, y: maskRect.y + minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }()

    public var isRectangular: Bool {
        if case .rectangle = shape, !inverted { return true }
        return false
    }

    @inlinable public func contains(_ p: PixelPoint) -> Bool {
        guard maskRect.contains(p) else { return false }
        return coverage(p.x, p.y) != 0
    }

    public func coverage(_ x: Int, _ y: Int) -> UInt8 {
        mask[(y - maskRect.y) * maskRect.width + (x - maskRect.x)]
    }

    /// Outline for drawing marching ants (canvas coordinates, even-odd).
    public var outlinePath: CGPath {
        let path = CGMutablePath()
        switch shape {
        case .rectangle(let r): path.addRect(r.intersection(canvasSize.bounds).cgRect)
        case .freeform(let pts):
            path.addLines(between: pts)
            path.closeSubpath()
        }
        if inverted { path.addRect(canvasSize.bounds.cgRect) }
        return path
    }

    /// Copies the selected pixels of `bitmap` into a new bitmap sized to `bounds`, with
    /// unselected pixels transparent.
    public func extract(from bitmap: Bitmap) -> Bitmap {
        let b = bounds
        let out = bitmap.cropped(to: b)
        if isRectangular { return out }
        for y in 0..<b.height {
            for x in 0..<b.width where !contains(PixelPoint(x: b.x + x, y: b.y + y)) {
                out.pixels[y * out.width + x] = 0
            }
        }
        return out
    }

    /// Makes the selected pixels of `bitmap` transparent.
    public func clear(in bitmap: Bitmap) {
        let b = bounds
        if isRectangular {
            bitmap.clear(b)
            return
        }
        for y in b.minY..<b.maxY {
            for x in b.minX..<b.maxX where contains(PixelPoint(x: x, y: y)) {
                bitmap.setPixel(x, y, 0)
            }
        }
    }

    /// Fills the selected pixels of `bitmap` with `color` (replacing them).
    public func fill(in bitmap: Bitmap, with color: RGBA8) {
        let b = bounds
        let v = color.premultiplied
        for y in b.minY..<b.maxY {
            for x in b.minX..<b.maxX where contains(PixelPoint(x: x, y: y)) {
                bitmap.setPixel(x, y, v)
            }
        }
    }

    private static func rasterize(shape: Shape, inverted: Bool, into rect: PixelRect) -> [UInt8] {
        let n = rect.area
        guard n > 0 else { return [] }
        var mask = [UInt8](repeating: inverted ? 255 : 0, count: n)
        switch shape {
        case .rectangle(let r):
            let s = r.intersection(rect)
            guard !s.isEmpty else { return mask }
            let v: UInt8 = inverted ? 0 : 255
            for y in s.minY..<s.maxY {
                let row = (y - rect.y) * rect.width
                for x in s.minX..<s.maxX { mask[row + x - rect.x] = v }
            }
        case .freeform(let pts):
            // Even-odd scanline fill sampling pixel centers.
            let edges = zip(pts, pts.dropFirst() + [pts[0]]).map { ($0, $1) }
            var xs: [Double] = []
            for y in rect.minY..<rect.maxY {
                let cy = Double(y) + 0.5
                xs.removeAll(keepingCapacity: true)
                for (a, b) in edges {
                    let (y0, y1) = (Double(a.y), Double(b.y))
                    if (y0 <= cy && y1 > cy) || (y1 <= cy && y0 > cy) {
                        let t = (cy - y0) / (y1 - y0)
                        xs.append(Double(a.x) + t * Double(b.x - a.x))
                    }
                }
                xs.sort()
                var i = 0
                let row = (y - rect.y) * rect.width
                while i + 1 < xs.count {
                    // Pixels whose centers fall in [xs[i], xs[i+1]).
                    let x0 = max(rect.minX, Int((xs[i] - 0.5).rounded(.up)))
                    let x1 = min(rect.maxX, Int((xs[i + 1] - 0.5).rounded(.up)))
                    if x1 > x0 {
                        for x in x0..<x1 { mask[row + x - rect.x] = inverted ? 0 : 255 }
                    }
                    i += 2
                }
            }
        }
        return mask
    }
}
