import CoreGraphics

/// A size in whole pixels.
public struct PixelSize: Hashable, Codable, Sendable, CustomStringConvertible {
    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public static let paintDefault = PixelSize(width: 1152, height: 648)

    public var area: Int { width * height }
    public var bounds: PixelRect { PixelRect(x: 0, y: 0, width: width, height: height) }
    public var cgSize: CGSize { CGSize(width: width, height: height) }
    public var description: String { "\(width) × \(height)" }
}

/// A point in whole pixels.
public struct PixelPoint: Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(x: Int, y: Int) {
        self.x = x
        self.y = y
    }

    public init(_ p: CGPoint) {
        self.init(x: Int(p.x.rounded(.down)), y: Int(p.y.rounded(.down)))
    }
}

/// An integer rectangle with a top-left origin, matching the bitmap memory layout.
public struct PixelRect: Hashable, Sendable, CustomStringConvertible {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = max(0, width)
        self.height = max(0, height)
    }

    public static let zero = PixelRect(x: 0, y: 0, width: 0, height: 0)

    /// The smallest pixel rectangle that contains `rect`.
    public init(enclosing rect: CGRect) {
        guard !rect.isNull, !rect.isInfinite, rect.width.isFinite, rect.height.isFinite else {
            self = .zero
            return
        }
        let minX = Int(rect.minX.rounded(.down))
        let minY = Int(rect.minY.rounded(.down))
        let maxX = Int(rect.maxX.rounded(.up))
        let maxY = Int(rect.maxY.rounded(.up))
        self.init(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Rectangle spanned by two corner points (inclusive of both pixels).
    public init(corner a: PixelPoint, _ b: PixelPoint) {
        let minX = min(a.x, b.x), minY = min(a.y, b.y)
        self.init(x: minX, y: minY, width: abs(a.x - b.x) + 1, height: abs(a.y - b.y) + 1)
    }

    public var minX: Int { x }
    public var minY: Int { y }
    public var maxX: Int { x + width }
    public var maxY: Int { y + height }
    public var isEmpty: Bool { width <= 0 || height <= 0 }
    public var area: Int { width * height }
    public var size: PixelSize { PixelSize(width: width, height: height) }
    public var origin: PixelPoint { PixelPoint(x: x, y: y) }
    public var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    public var description: String { "(\(x), \(y), \(width) × \(height))" }

    public func intersection(_ other: PixelRect) -> PixelRect {
        let nx = max(x, other.x), ny = max(y, other.y)
        let mx = min(maxX, other.maxX), my = min(maxY, other.maxY)
        if mx <= nx || my <= ny { return .zero }
        return PixelRect(x: nx, y: ny, width: mx - nx, height: my - ny)
    }

    public func union(_ other: PixelRect) -> PixelRect {
        if isEmpty { return other }
        if other.isEmpty { return self }
        let nx = min(x, other.x), ny = min(y, other.y)
        return PixelRect(x: nx, y: ny, width: max(maxX, other.maxX) - nx, height: max(maxY, other.maxY) - ny)
    }

    public func insetBy(_ d: Int) -> PixelRect {
        PixelRect(x: x + d, y: y + d, width: width - 2 * d, height: height - 2 * d)
    }

    public func offsetBy(dx: Int, dy: Int) -> PixelRect {
        PixelRect(x: x + dx, y: y + dy, width: width, height: height)
    }

    public func contains(_ p: PixelPoint) -> Bool {
        p.x >= x && p.y >= y && p.x < maxX && p.y < maxY
    }

    public func contains(_ r: PixelRect) -> Bool {
        r.x >= x && r.y >= y && r.maxX <= maxX && r.maxY <= maxY
    }
}

extension CGPoint {
    @inlinable func distance(to p: CGPoint) -> CGFloat {
        hypot(p.x - x, p.y - y)
    }
}

/// Snaps the vector from `origin` to `p` to the nearest multiple of 45°.
public func constrainTo45(from origin: CGPoint, to p: CGPoint) -> CGPoint {
    let dx = p.x - origin.x, dy = p.y - origin.y
    let length = hypot(dx, dy)
    guard length > 0 else { return p }
    let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
    // Axis snaps project onto the axis, so the end stays in the cursor's row or column.
    if abs(cos(angle)) < 1e-9 { return CGPoint(x: origin.x, y: p.y) }
    if abs(sin(angle)) < 1e-9 { return CGPoint(x: p.x, y: origin.y) }
    // Diagonals keep the larger extent so the line reaches the cursor's row or column.
    let d = max(abs(dx), abs(dy))
    return CGPoint(x: origin.x + d * (dx < 0 ? -1 : 1), y: origin.y + d * (dy < 0 ? -1 : 1))
}

/// Forces the rectangle spanned from `origin` to `p` to be a square.
public func constrainToSquare(from origin: CGPoint, to p: CGPoint) -> CGPoint {
    let dx = p.x - origin.x, dy = p.y - origin.y
    let d = max(abs(dx), abs(dy))
    return CGPoint(x: origin.x + d * (dx < 0 ? -1 : 1), y: origin.y + d * (dy < 0 ? -1 : 1))
}
