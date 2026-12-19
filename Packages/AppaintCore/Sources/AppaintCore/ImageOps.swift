import CoreGraphics
import Foundation

/// Whole-bitmap transforms. Each returns a new bitmap and leaves the input untouched.
public enum ImageOps {
    public enum Rotation: CaseIterable, Sendable {
        case right90, left90, half
    }

    public enum Flip: CaseIterable, Sendable {
        case horizontal, vertical
    }

    public static func flip(_ b: Bitmap, _ flip: Flip) -> Bitmap {
        let out = Bitmap(width: b.width, height: b.height)
        let w = b.width, h = b.height
        switch flip {
        case .horizontal:
            for y in 0..<h {
                let src = b.pixels + y * w, dst = out.pixels + y * w
                for x in 0..<w { dst[x] = src[w - 1 - x] }
            }
        case .vertical:
            for y in 0..<h {
                (out.pixels + y * w).update(from: b.pixels + (h - 1 - y) * w, count: w)
            }
        }
        return out
    }

    public static func rotate(_ b: Bitmap, _ rotation: Rotation) -> Bitmap {
        let w = b.width, h = b.height
        switch rotation {
        case .half:
            let out = Bitmap(width: w, height: h)
            let n = w * h
            for i in 0..<n { out.pixels[i] = b.pixels[n - 1 - i] }
            return out
        case .right90:
            // Clockwise: new (x', y') = (h - 1 - y, x)
            let out = Bitmap(width: h, height: w)
            for y in 0..<h {
                let src = b.pixels + y * w
                let nx = h - 1 - y
                for x in 0..<w { out.pixels[x * h + nx] = src[x] }
            }
            return out
        case .left90:
            // Counter-clockwise: new (x', y') = (y, w - 1 - x)
            let out = Bitmap(width: h, height: w)
            for y in 0..<h {
                let src = b.pixels + y * w
                for x in 0..<w { out.pixels[(w - 1 - x) * h + y] = src[x] }
            }
            return out
        }
    }

    /// Resamples to `size`. `smooth` uses high-quality interpolation; otherwise nearest neighbor.
    public static func resize(_ b: Bitmap, to size: PixelSize, smooth: Bool = true) -> Bitmap {
        let out = Bitmap(size: size)
        if size == b.size {
            out.copyPixels(from: b)
            return out
        }
        if !smooth {
            let sw = b.width, sh = b.height, dw = out.width, dh = out.height
            for y in 0..<dh {
                let sy = min(sh - 1, (y * sh + sh / 2) / dh)
                let src = b.pixels + sy * sw
                let dst = out.pixels + y * dw
                for x in 0..<dw { dst[x] = src[min(sw - 1, (x * sw + sw / 2) / dw)] }
            }
            return out
        }
        let ctx = out.context
        ctx.saveGState()
        ctx.setBlendMode(.copy)
        out.drawImage(b.makeImage(), in: CGRect(x: 0, y: 0, width: out.width, height: out.height), interpolation: .high)
        ctx.restoreGState()
        return out
    }

    /// Size of a bitmap after skewing by the given angles (degrees, −89…89).
    public static func skewedSize(_ size: PixelSize, horizontal: Double, vertical: Double) -> PixelSize {
        let tx = tan(horizontal * .pi / 180), ty = tan(vertical * .pi / 180)
        let w = Double(size.width) + abs(tx) * Double(size.height)
        let h = Double(size.height) + abs(ty) * Double(size.width)
        return PixelSize(width: Int(w.rounded()), height: Int(h.rounded()))
    }

    /// Shears the bitmap, growing it to fit; uncovered areas are filled with `background`.
    public static func skew(_ b: Bitmap, horizontal: Double, vertical: Double, background: RGBA8 = .clear) -> Bitmap {
        let hx = max(-89, min(89, horizontal)), vy = max(-89, min(89, vertical))
        let newSize = skewedSize(b.size, horizontal: hx, vertical: vy)
        guard newSize.width <= Document.maxDimension, newSize.height <= Document.maxDimension else { return b.copy() }
        let out = Bitmap(size: newSize, color: background)
        if hx == 0 && vy == 0 {
            out.replace(with: b, at: PixelPoint(x: 0, y: 0))
            return out
        }
        let tx = tan(hx * .pi / 180), ty = tan(vy * .pi / 180)
        // Map (x, y) → (x + tx·y + ox, y + ty·x + oy), with offsets keeping everything positive.
        let ox = tx < 0 ? -tx * Double(b.height) : 0
        let oy = ty < 0 ? -ty * Double(b.width) : 0
        let ctx = out.context
        ctx.saveGState()
        ctx.concatenate(CGAffineTransform(a: 1, b: CGFloat(ty), c: CGFloat(tx), d: 1, tx: CGFloat(ox), ty: CGFloat(oy)))
        out.drawImage(b.makeImage(), in: CGRect(x: 0, y: 0, width: b.width, height: b.height), interpolation: .high)
        ctx.restoreGState()
        return out
    }

    /// Changes the canvas size anchored at the top-left; new areas are filled with `background`.
    public static func resizeCanvas(_ b: Bitmap, to size: PixelSize, background: RGBA8 = .clear) -> Bitmap {
        let out = Bitmap(size: size, color: background)
        out.replace(with: b, at: PixelPoint(x: 0, y: 0))
        return out
    }

    /// Crops to `rect` (areas outside the source are transparent).
    public static func crop(_ b: Bitmap, to rect: PixelRect) -> Bitmap {
        b.cropped(to: rect)
    }
}
