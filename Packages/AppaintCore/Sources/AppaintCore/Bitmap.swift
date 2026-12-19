import CoreGraphics
import Foundation

/// A mutable RGBA8 premultiplied sRGB pixel buffer with a top-left origin.
///
/// Memory is row-major with no padding; pixel (x, y) is `pixels[y * width + x]`, stored as the
/// bytes R, G, B, A. `context` is a Core Graphics context over the same memory whose user space
/// also has a top-left origin and y growing downward.
public final class Bitmap {
    public let width: Int
    public let height: Int
    public let pixels: UnsafeMutablePointer<UInt32>

    public static let colorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    public static let bitmapInfo: UInt32 =
        CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

    public var count: Int { width * height }
    public var byteCount: Int { count * 4 }
    public var size: PixelSize { PixelSize(width: width, height: height) }
    public var bounds: PixelRect { PixelRect(x: 0, y: 0, width: width, height: height) }

    private var _context: CGContext?

    public init(width: Int, height: Int) {
        self.width = max(1, width)
        self.height = max(1, height)
        let n = self.width * self.height
        pixels = .allocate(capacity: n)
        pixels.initialize(repeating: 0, count: n)
    }

    public convenience init(size: PixelSize) {
        self.init(width: size.width, height: size.height)
    }

    public convenience init(size: PixelSize, color: RGBA8) {
        self.init(width: size.width, height: size.height)
        fill(color)
    }

    /// Creates a bitmap from any CGImage, converting it to premultiplied sRGB RGBA8.
    public convenience init(image: CGImage) {
        self.init(width: image.width, height: image.height)
        let ctx = context
        ctx.saveGState()
        ctx.setBlendMode(.copy)
        drawImage(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        ctx.restoreGState()
    }

    deinit {
        pixels.deallocate()
    }

    /// Core Graphics context over the pixel memory, top-left origin.
    public var context: CGContext {
        if let c = _context { return c }
        let c = CGContext(
            data: pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: Bitmap.colorSpace, bitmapInfo: Bitmap.bitmapInfo)!
        c.translateBy(x: 0, y: CGFloat(height))
        c.scaleBy(x: 1, y: -1)
        c.interpolationQuality = .high
        _context = c
        return c
    }

    /// Draws `image` upright into `rect` (top-left coordinates).
    public func drawImage(_ image: CGImage, in rect: CGRect, interpolation: CGInterpolationQuality = .high) {
        let ctx = context
        ctx.saveGState()
        ctx.interpolationQuality = interpolation
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    @inlinable public func pixel(_ x: Int, _ y: Int) -> UInt32 {
        assert(x >= 0 && y >= 0 && x < width && y < height, "pixel (\(x), \(y)) outside \(width) × \(height)")
        return pixels[y * width + x]
    }

    @inlinable public func setPixel(_ x: Int, _ y: Int, _ value: UInt32) {
        assert(x >= 0 && y >= 0 && x < width && y < height, "pixel (\(x), \(y)) outside \(width) × \(height)")
        pixels[y * width + x] = value
    }

    public func color(at x: Int, _ y: Int) -> RGBA8 {
        RGBA8(premultiplied: pixel(x, y))
    }

    public func fill(_ color: RGBA8) {
        pixels.update(repeating: color.premultiplied, count: count)
    }

    public func fill(_ color: RGBA8, in rect: PixelRect) {
        let r = rect.intersection(bounds)
        guard !r.isEmpty else { return }
        let v = color.premultiplied
        for y in r.minY..<r.maxY {
            (pixels + y * width + r.x).update(repeating: v, count: r.width)
        }
    }

    public func clear() {
        pixels.update(repeating: 0, count: count)
    }

    public func clear(_ rect: PixelRect) {
        fill(.clear, in: rect)
    }

    public func copy() -> Bitmap {
        let b = Bitmap(width: width, height: height)
        b.pixels.update(from: pixels, count: count)
        return b
    }

    /// Copies all pixels from a bitmap of the same size.
    public func copyPixels(from other: Bitmap) {
        precondition(other.width == width && other.height == height)
        pixels.update(from: other.pixels, count: count)
    }

    /// Copies the pixels of `rect` from a bitmap of the same size.
    public func copyPixels(from other: Bitmap, in rect: PixelRect) {
        precondition(other.width == width && other.height == height)
        let r = rect.intersection(bounds)
        guard !r.isEmpty else { return }
        for y in r.minY..<r.maxY {
            let o = y * width + r.x
            (pixels + o).update(from: other.pixels + o, count: r.width)
        }
    }

    /// A new bitmap holding the pixels of `rect` (areas outside the bitmap are transparent).
    public func cropped(to rect: PixelRect) -> Bitmap {
        let out = Bitmap(width: rect.width, height: rect.height)
        let src = rect.intersection(bounds)
        guard !src.isEmpty else { return out }
        for y in src.minY..<src.maxY {
            (out.pixels + (y - rect.y) * out.width + (src.x - rect.x))
                .update(from: pixels + y * width + src.x, count: src.width)
        }
        return out
    }

    /// Writes `other` at `origin`, replacing pixels (no blending). Clips to bounds.
    public func replace(with other: Bitmap, at origin: PixelPoint) {
        let dst = PixelRect(x: origin.x, y: origin.y, width: other.width, height: other.height).intersection(bounds)
        guard !dst.isEmpty else { return }
        for y in dst.minY..<dst.maxY {
            (pixels + y * width + dst.x)
                .update(from: other.pixels + (y - origin.y) * other.width + (dst.x - origin.x), count: dst.width)
        }
    }

    /// Source-over blends `other` at `origin` with `opacity` (0…1). Clips to bounds.
    public func blend(_ other: Bitmap, at origin: PixelPoint, opacity: Double = 1) {
        let dst = PixelRect(x: origin.x, y: origin.y, width: other.width, height: other.height).intersection(bounds)
        guard !dst.isEmpty else { return }
        let o = PixelMath.opacity256(opacity)
        for y in dst.minY..<dst.maxY {
            PixelMath.blendRow(
                src: other.pixels + (y - origin.y) * other.width + (dst.x - origin.x),
                dst: pixels + y * width + dst.x, count: dst.width, opacity: o)
        }
    }

    /// Reads the pixels of `rect` (must lie within bounds) into an array.
    public func readPixels(_ rect: PixelRect) -> [UInt32] {
        precondition(bounds.contains(rect))
        var out = [UInt32](repeating: 0, count: rect.area)
        out.withUnsafeMutableBufferPointer { buf in
            for y in 0..<rect.height {
                (buf.baseAddress! + y * rect.width).update(from: pixels + (rect.y + y) * width + rect.x, count: rect.width)
            }
        }
        return out
    }

    /// Exchanges the pixels of `rect` with `data` (row-major, `rect.area` long).
    public func swapPixels(_ rect: PixelRect, with data: inout [UInt32]) {
        precondition(bounds.contains(rect) && data.count == rect.area)
        data.withUnsafeMutableBufferPointer { buf in
            for y in 0..<rect.height {
                let row = pixels + (rect.y + y) * width + rect.x
                let saved = buf.baseAddress! + y * rect.width
                for x in 0..<rect.width {
                    let t = row[x]
                    row[x] = saved[x]
                    saved[x] = t
                }
            }
        }
    }

    /// Immutable snapshot image of the whole bitmap.
    public func makeImage() -> CGImage {
        makeImage(of: bounds)!
    }

    /// Immutable snapshot of `rect` (copies the bytes).
    public func makeImage(of rect: PixelRect) -> CGImage? {
        let r = rect.intersection(bounds)
        guard !r.isEmpty else { return nil }
        let bytesPerRow = r.width * 4
        let data = NSMutableData(length: bytesPerRow * r.height)!
        let dst = data.mutableBytes.assumingMemoryBound(to: UInt32.self)
        for y in 0..<r.height {
            (dst + y * r.width).update(from: pixels + (r.y + y) * width + r.x, count: r.width)
        }
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: r.width, height: r.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bytesPerRow,
            space: Bitmap.colorSpace, bitmapInfo: CGBitmapInfo(rawValue: Bitmap.bitmapInfo), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// True when every pixel equals the other bitmap's.
    public func isPixelEqual(to other: Bitmap) -> Bool {
        width == other.width && height == other.height && memcmp(pixels, other.pixels, byteCount) == 0
    }

    /// Bounding box of pixels with non-zero alpha, or nil if fully transparent.
    public func opaqueBounds() -> PixelRect? {
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            let row = pixels + y * width
            for x in 0..<width where row[x] >> 24 != 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                maxY = y
            }
        }
        return maxX < 0 ? nil : PixelRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Sets alpha to zero for every pixel matching `color` exactly (transparent selection).
    public func removeColor(_ color: RGBA8) {
        let v = color.premultiplied
        for i in 0..<count where pixels[i] == v { pixels[i] = 0 }
    }

    /// Composites the bitmap over an opaque background color, making every pixel opaque.
    public func flattenedOver(_ color: RGBA8) -> Bitmap {
        let out = Bitmap(size: size, color: color)
        out.blend(self, at: PixelPoint(x: 0, y: 0))
        return out
    }
}

/// Integer pixel math on premultiplied RGBA8 packed as UInt32 (alpha in the top byte).
public enum PixelMath {
    /// Converts 0…1 opacity to the 0…256 fixed-point scale used by `scale`.
    @inlinable public static func opacity256(_ o: Double) -> UInt32 {
        UInt32(max(0, min(256, (o * 256).rounded())))
    }

    /// Multiplies every channel by a/256.
    @inlinable public static func scale(_ p: UInt32, _ a: UInt32) -> UInt32 {
        if a >= 256 { return p }
        let rb = ((p & 0x00FF_00FF) &* a) >> 8 & 0x00FF_00FF
        let ag = (((p >> 8) & 0x00FF_00FF) &* a) & 0xFF00_FF00
        return rb | ag
    }

    /// Multiplies every channel by m/255 with exact rounding.
    @inlinable public static func mul255(_ p: UInt32, _ m: UInt32) -> UInt32 {
        var rb = (p & 0x00FF_00FF) &* m &+ 0x0080_0080
        rb = ((rb &+ ((rb >> 8) & 0x00FF_00FF)) >> 8) & 0x00FF_00FF
        var ag = ((p >> 8) & 0x00FF_00FF) &* m &+ 0x0080_0080
        ag = (ag &+ ((ag >> 8) & 0x00FF_00FF)) & 0xFF00_FF00
        return rb | ag
    }

    /// Premultiplied source-over: s + d × (1 − sa).
    @inlinable public static func over(_ s: UInt32, _ d: UInt32) -> UInt32 {
        let sa = s >> 24
        if sa == 255 { return s }
        if sa == 0 { return d }
        return s &+ mul255(d, 255 - sa)
    }

    /// Blends a row of `src` over `dst` with opacity in the 0…256 scale.
    @inlinable public static func blendRow(
        src: UnsafePointer<UInt32>, dst: UnsafeMutablePointer<UInt32>, count: Int, opacity: UInt32
    ) {
        if opacity == 0 { return }
        if opacity >= 256 {
            for i in 0..<count { dst[i] = over(src[i], dst[i]) }
        } else {
            for i in 0..<count {
                let s = src[i]
                if s == 0 { continue }
                dst[i] = over(scale(s, opacity), dst[i])
            }
        }
    }
}
