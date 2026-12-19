import Foundation

/// Classic Paint flood fill: replaces the 4-connected region of pixels that exactly match the
/// seed pixel. Antialiased edge pixels differ from the seed, so they're left alone, as in Paint.
public enum FloodFill {
    /// Fills from `seed` with `color`. Returns the bounding box of changed pixels (empty when
    /// nothing changed). `mask`, when given, limits the fill to selected pixels.
    @discardableResult
    public static func fill(_ bitmap: Bitmap, from seed: PixelPoint, with color: RGBA8, mask: Selection? = nil) -> PixelRect {
        guard bitmap.bounds.contains(seed) else { return .zero }
        if let mask, !mask.contains(seed) { return .zero }
        let w = bitmap.width, h = bitmap.height
        let px = bitmap.pixels
        let target = px[seed.y * w + seed.x]
        let replacement = color.premultiplied
        if target == replacement { return .zero }

        // With a selection, filled pixels are tracked separately so masked-out pixels that
        // match the target aren't treated as boundaries incorrectly.
        let allowed: (Int, Int) -> Bool
        if let mask {
            allowed = { x, y in mask.contains(PixelPoint(x: x, y: y)) }
        } else {
            allowed = { _, _ in true }
        }
        let useMask = mask != nil

        var minX = seed.x, maxX = seed.x, minY = seed.y, maxY = seed.y
        // Stack of (x, y) seeds packed into Int for speed.
        var stack: [Int] = [seed.y * w + seed.x]
        stack.reserveCapacity(4096)

        @inline(__always) func matches(_ i: Int, _ x: Int, _ y: Int) -> Bool {
            px[i] == target && (!useMask || allowed(x, y))
        }

        while let i = stack.popLast() {
            let y = i / w
            var x = i - y * w
            if !matches(i, x, y) { continue }
            // Walk left to the start of the span.
            let row = y * w
            while x > 0 && matches(row + x - 1, x - 1, y) { x -= 1 }
            var spanAbove = false, spanBelow = false
            let spanStart = x
            while x < w && matches(row + x, x, y) {
                px[row + x] = replacement
                if y > 0 {
                    let above = row - w + x
                    if matches(above, x, y - 1) {
                        if !spanAbove {
                            stack.append(above)
                            spanAbove = true
                        }
                    } else {
                        spanAbove = false
                    }
                }
                if y < h - 1 {
                    let below = row + w + x
                    if matches(below, x, y + 1) {
                        if !spanBelow {
                            stack.append(below)
                            spanBelow = true
                        }
                    } else {
                        spanBelow = false
                    }
                }
                x += 1
            }
            if spanStart < minX { minX = spanStart }
            if x - 1 > maxX { maxX = x - 1 }
            if y < minY { minY = y }
            if y > maxY { maxY = y }
        }
        return PixelRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
