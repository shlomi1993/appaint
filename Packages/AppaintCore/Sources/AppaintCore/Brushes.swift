import CoreGraphics
import Foundation

/// The nine brushes in Paint's Brushes menu.
public enum BrushKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case brush, calligraphyBrush, calligraphyPen, airbrush, oilBrush, crayon, marker, naturalPencil, watercolor

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .brush: "Brush"
        case .calligraphyBrush: "Calligraphy brush"
        case .calligraphyPen: "Calligraphy pen"
        case .airbrush: "Airbrush"
        case .oilBrush: "Oil brush"
        case .crayon: "Crayon"
        case .marker: "Marker"
        case .naturalPencil: "Natural pencil"
        case .watercolor: "Watercolor brush"
        }
    }

    /// Opacity applied to the whole stroke (translucent brushes don't darken where one stroke
    /// overlaps itself).
    var strokeOpacity: Double {
        switch self {
        case .marker: 0.55
        case .watercolor: 0.5
        case .naturalPencil: 0.85
        default: 1
        }
    }

    var texture: StrokeTexture {
        switch self {
        case .crayon: .crayon
        case .naturalPencil: .graphite
        case .watercolor: .wash
        default: .plain
        }
    }
}

/// What kind of mark a stroke makes.
public enum StrokeKind: Equatable, Sendable {
    case pencil
    case brush(BrushKind)
    case eraser
}

/// Per-pixel coverage textures applied when a stroke is composited.
enum StrokeTexture {
    case plain, crayon, graphite, wash

    /// 0…255 coverage multiplier at canvas pixel (x, y).
    @inline(__always) func value(_ x: Int, _ y: Int) -> UInt32 {
        switch self {
        case .plain:
            return 255
        case .crayon:
            // Coarse paper bumps plus fine grain; about a third of the pixels drop out.
            let coarse = Noise.value(x >> 2, y >> 2) & 0xFF
            let fine = Noise.value(x, y) & 0xFF
            let v = (coarse * 5 + fine * 3) >> 3
            if v < 80 { return 0 }
            return min(255, (v - 80) * 3 + 90)
        case .graphite:
            // Fine streaky grain, slightly stretched horizontally.
            let fine = Noise.value(x >> 1, y) & 0xFF
            let speck = Noise.value(x, y &+ 7919) & 0xFF
            let v = (fine * 3 + speck) >> 2
            if v < 70 { return 0 }
            return min(255, (v - 70) * 2 + 60)
        case .wash:
            // Low-frequency pigment variation.
            let a = Noise.smooth(Double(x) / 9, Double(y) / 9)
            return UInt32(185 + 70 * a)
        }
    }
}

/// Deterministic integer hash noise, so textures stay put under the brush.
enum Noise {
    @inline(__always) static func value(_ x: Int, _ y: Int) -> UInt32 {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return h ^ (h >> 16)
    }

    /// Smooth value noise in 0…1.
    static func smooth(_ x: Double, _ y: Double) -> Double {
        let x0 = Int(x.rounded(.down)), y0 = Int(y.rounded(.down))
        let fx = x - Double(x0), fy = y - Double(y0)
        func v(_ a: Int, _ b: Int) -> Double { Double(value(a, b) & 0xFFFF) / 65535 }
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let top = v(x0, y0) * (1 - sx) + v(x0 + 1, y0) * sx
        let bottom = v(x0, y0 + 1) * (1 - sx) + v(x0 + 1, y0 + 1) * sx
        return top * (1 - sy) + bottom * sy
    }
}

/// Small deterministic RNG (SplitMix64) for airbrush and oil bristles.
public struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Parameters of one stroke.
public struct StrokeStyle: Equatable, Sendable {
    public var kind: StrokeKind
    public var color: RGBA8
    /// Nominal width in pixels.
    public var size: Double
    /// When true, pressure scales the width (tablets, opt-in trackpad force).
    public var usesPressure: Bool
    /// Eraser strength 0…1 (Paint 2026: adjustable eraser transparency).
    public var eraserStrength: Double

    public init(kind: StrokeKind, color: RGBA8, size: Double, usesPressure: Bool = false, eraserStrength: Double = 1) {
        self.kind = kind
        self.color = color
        self.size = size
        self.usesPressure = usesPressure
        self.eraserStrength = eraserStrength
    }
}

/// Paints one stroke. Marks go to a scratch buffer; every event recomposites
/// `backup ⊕ scratch` into the target inside the dirty rectangle.
public final class StrokeSession {
    public let style: StrokeStyle
    public let target: Bitmap
    let backup: Bitmap
    let scratch: Bitmap
    /// Union of every changed pixel, for the undo patch.
    public private(set) var bounds: PixelRect = .zero
    /// Optional clip (selection): only selected pixels change.
    let clip: Selection?

    private var last: CGPoint?
    private var lastPressure: Double = 1
    private var residual: Double = 0
    private var travelled: Double = 0
    private var direction = CGVector(dx: 1, dy: 0)
    private var rng: SplitMix64
    private var bristles: [(offset: Double, alpha: Double, tint: Double)] = []

    /// - Parameters:
    ///   - backup: a bitmap the size of `target`; the session copies the target into it.
    ///   - scratch: a fully transparent bitmap the size of `target`; left transparent at the end.
    public init(style: StrokeStyle, target: Bitmap, backup: Bitmap, scratch: Bitmap, clip: Selection? = nil, seed: UInt64 = 0x5EED) {
        precondition(backup.size == target.size && scratch.size == target.size)
        self.style = style
        self.target = target
        self.backup = backup
        self.scratch = scratch
        self.clip = clip
        rng = SplitMix64(seed: seed)
        backup.copyPixels(from: target)
        if case .brush(.oilBrush) = style.kind { makeBristles() }
    }

    var opacity: Double {
        switch style.kind {
        case .pencil: 1
        case .eraser: max(0, min(1, style.eraserStrength))
        case .brush(let b): b.strokeOpacity
        }
    }

    var texture: StrokeTexture {
        if case .brush(let b) = style.kind { return b.texture }
        return .plain
    }

    func width(_ pressure: Double) -> Double {
        let p = style.usesPressure ? max(0.05, min(1, pressure)) : 1
        let factor = style.usesPressure ? 0.2 + 0.8 * p : 1
        return max(1, style.size * factor)
    }

    // MARK: Events

    /// Starts the stroke; returns the dirty rect.
    @discardableResult
    public func begin(at p: CGPoint, pressure: Double = 1) -> PixelRect {
        last = p
        lastPressure = pressure
        var dirty = PixelRect.zero
        switch style.kind {
        case .brush(.calligraphyBrush), .brush(.calligraphyPen):
            dirty = nib(at: p, pressure: pressure)
        case .brush(.airbrush):
            dirty = spray(at: p, pressure: pressure, count: sprayCount)
        case .brush(.oilBrush):
            dirty = bristleDab(at: p, pressure: pressure)
        default:
            dirty = dab(at: p, pressure: pressure)
        }
        return commit(dirty)
    }

    /// Continues the stroke to `p`; returns the dirty rect.
    @discardableResult
    public func add(_ p: CGPoint, pressure: Double = 1) -> PixelRect {
        guard let from = last else { return begin(at: p, pressure: pressure) }
        let d = from.distance(to: p)
        if d < 0.01 { return .zero }
        direction = CGVector(dx: (p.x - from.x) / d, dy: (p.y - from.y) / d)
        var dirty = PixelRect.zero
        switch style.kind {
        case .pencil, .eraser:
            dirty = aliasedLine(from: from, to: p)
        case .brush(.calligraphyBrush), .brush(.calligraphyPen):
            dirty = nibSweep(from: from, to: p, p0: lastPressure, p1: pressure)
        case .brush(.oilBrush):
            dirty = bristleSweep(from: from, to: p, p0: lastPressure, p1: pressure)
        case .brush(.airbrush):
            let steps = max(1, Int(d / max(2, width(pressure) / 3)))
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                let q = CGPoint(x: from.x + (p.x - from.x) * t, y: from.y + (p.y - from.y) * t)
                dirty = dirty.union(spray(at: q, pressure: pressure, count: max(1, sprayCount / 3)))
            }
        default:
            dirty = dabLine(from: from, to: p, p0: lastPressure, p1: pressure)
        }
        travelled += d
        last = p
        lastPressure = pressure
        return commit(dirty)
    }

    /// Airbrush keeps spraying while the button is held; call on a timer (~30 Hz).
    @discardableResult
    public func tick() -> PixelRect {
        guard case .brush(.airbrush) = style.kind, let p = last else { return .zero }
        return commit(spray(at: p, pressure: lastPressure, count: sprayCount))
    }

    /// Ends the stroke, clears the scratch buffer and returns the changed bounds.
    @discardableResult
    public func finish() -> PixelRect {
        scratch.clear(bounds)
        return bounds
    }

    // MARK: Compositing

    private func commit(_ dirty: PixelRect) -> PixelRect {
        let r = dirty.intersection(target.bounds)
        guard !r.isEmpty else { return .zero }
        bounds = bounds.union(r)
        let o = PixelMath.opacity256(opacity)
        let tex = texture
        let erase = style.kind == .eraser
        let w = target.width
        let s = scratch.pixels, b = backup.pixels, t = target.pixels
        for y in r.minY..<r.maxY {
            let row = y * w
            for x in r.minX..<r.maxX {
                let i = row + x
                let sp = s[i]
                if sp == 0 {
                    t[i] = b[i]
                    continue
                }
                if let clip, !clip.contains(PixelPoint(x: x, y: y)) {
                    t[i] = b[i]
                    continue
                }
                var f = o
                if case .plain = tex {} else { f = (f * tex.value(x, y)) / 255 }
                if erase {
                    let cov = ((sp >> 24) * f) >> 8
                    t[i] = PixelMath.scale(b[i], 256 - min(256, cov + (cov >> 7)))
                } else {
                    t[i] = PixelMath.over(PixelMath.scale(sp, f), b[i])
                }
            }
        }
        return r
    }

    // MARK: Marks

    private var premultipliedColor: UInt32 {
        // The eraser only needs coverage; any opaque color works.
        style.kind == .eraser ? 0xFFFF_FFFF : style.color.opaque.premultiplied
    }

    /// Aliased square (eraser) or disk (pencil) footprint offsets for the current size.
    private lazy var footprint: [(Int, Int)] = {
        let n = max(1, Int(style.size.rounded()))
        let lo = -(n - 1) / 2, hi = n / 2
        // Disk center relative to the reference pixel (between pixels for even sizes).
        let c = n.isMultiple(of: 2) ? 0.5 : 0
        let r2 = (Double(n) / 2) * (Double(n) / 2) + 0.25
        let square = style.kind == .eraser || n <= 2
        var pts: [(Int, Int)] = []
        for dy in lo...hi {
            for dx in lo...hi {
                let ex = Double(dx) - c, ey = Double(dy) - c
                if square || ex * ex + ey * ey <= r2 { pts.append((dx, dy)) }
            }
        }
        return pts
    }()

    private var footprintRadius: Int { max(1, Int(style.size.rounded())) }

    private func stampAliased(_ x: Int, _ y: Int) {
        let w = scratch.width, h = scratch.height, c = premultipliedColor
        for (dx, dy) in footprint {
            let px = x + dx, py = y + dy
            if px >= 0 && py >= 0 && px < w && py < h { scratch.pixels[py * w + px] = c }
        }
    }

    private func aliasedBounds(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int) -> PixelRect {
        let r = footprintRadius
        return PixelRect(x: min(x0, x1) - r, y: min(y0, y1) - r, width: abs(x1 - x0) + 2 * r + 1, height: abs(y1 - y0) + 2 * r + 1)
    }

    /// Bresenham line of aliased footprints.
    private func aliasedLine(from a: CGPoint, to b: CGPoint) -> PixelRect {
        var x0 = Int(a.x.rounded(.down)), y0 = Int(a.y.rounded(.down))
        let x1 = Int(b.x.rounded(.down)), y1 = Int(b.y.rounded(.down))
        let dirty = aliasedBounds(x0, y0, x1, y1)
        let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
        let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            stampAliased(x0, y0)
            if x0 == x1 && y0 == y1 { break }
            let e2 = 2 * err
            if e2 >= dy {
                err += dy
                x0 += sx
            }
            if e2 <= dx {
                err += dx
                y0 += sy
            }
        }
        return dirty
    }

    /// Single mark at the start of a stroke.
    private func dab(at p: CGPoint, pressure: Double) -> PixelRect {
        switch style.kind {
        case .pencil, .eraser:
            let x = Int(p.x.rounded(.down)), y = Int(p.y.rounded(.down))
            stampAliased(x, y)
            return aliasedBounds(x, y, x, y)
        case .brush(let kind):
            return brushDab(kind, at: p, diameter: width(pressure))
        }
    }

    private func dabLine(from a: CGPoint, to b: CGPoint, p0: Double, p1: Double) -> PixelRect {
        guard case .brush(let kind) = style.kind else { return .zero }
        let d = a.distance(to: b)
        var dirty = PixelRect.zero
        var t = residual
        while t <= d {
            let f = d > 0 ? t / d : 0
            let q = CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
            let pressure = p0 + (p1 - p0) * f
            let diameter = width(pressure)
            dirty = dirty.union(brushDab(kind, at: q, diameter: diameter))
            t += max(0.5, diameter * spacing(kind))
        }
        residual = t - d
        return dirty
    }

    private func spacing(_ kind: BrushKind) -> Double {
        switch kind {
        case .watercolor: 0.12
        case .marker: 0.1
        case .crayon, .naturalPencil: 0.15
        default: 0.15
        }
    }

    private func brushDab(_ kind: BrushKind, at p: CGPoint, diameter: Double) -> PixelRect {
        let ctx = scratch.context
        let color = style.color.opaque.cgColor
        let r = diameter / 2
        let rect = CGRect(x: p.x - r, y: p.y - r, width: diameter, height: diameter)
        ctx.saveGState()
        ctx.setShouldAntialias(true)
        ctx.setFillColor(color)
        switch kind {
        case .marker:
            // Chisel-tip marker: slightly rounded square nib.
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r * 0.35, cornerHeight: r * 0.35, transform: nil))
            ctx.fillPath()
        case .watercolor:
            // Soft round dab: opaque core fading to the edge.
            let comps = [style.color.cgColor, style.color.opaque.cgColor.copy(alpha: 0)!] as CFArray
            if let g = CGGradient(colorsSpace: Bitmap.colorSpace, colors: comps, locations: [0.35, 1]) {
                ctx.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
            }
        case .naturalPencil:
            let small = CGRect(x: p.x - r * 0.8, y: p.y - r * 0.8, width: diameter * 0.8, height: diameter * 0.8)
            ctx.fillEllipse(in: small)
        default:
            ctx.fillEllipse(in: rect)
        }
        ctx.restoreGState()
        return PixelRect(enclosing: rect.insetBy(dx: -1, dy: -1))
    }

    // MARK: Calligraphy

    /// Nib half-vector: "/" for the brush, "\" for the pen.
    private func nibVector(_ pressure: Double) -> CGVector {
        let half = width(pressure) / 2
        let s = 1 / 2.0.squareRoot()
        switch style.kind {
        case .brush(.calligraphyPen): return CGVector(dx: half * s, dy: half * s)
        default: return CGVector(dx: half * s, dy: -half * s)
        }
    }

    private var nibThickness: Double {
        if case .brush(.calligraphyPen) = style.kind { return 1 }
        return max(1.5, style.size * 0.22)
    }

    /// Corners of the flat nib at `p`: a thin rectangle along the nib vector.
    private func nibCorners(at p: CGPoint, pressure: Double) -> [CGPoint] {
        let v = nibVector(pressure)
        let len = max(0.001, hypot(v.dx, v.dy))
        let t = nibThickness / 2
        let n = CGVector(dx: -v.dy / len * t, dy: v.dx / len * t)
        return [
            CGPoint(x: p.x - v.dx - n.dx, y: p.y - v.dy - n.dy), CGPoint(x: p.x + v.dx - n.dx, y: p.y + v.dy - n.dy),
            CGPoint(x: p.x + v.dx + n.dx, y: p.y + v.dy + n.dy), CGPoint(x: p.x - v.dx + n.dx, y: p.y - v.dy + n.dy),
        ]
    }

    /// Fills the convex hull of `points` on the scratch buffer and returns its pixel bounds.
    private func fillHull(_ points: [CGPoint]) -> PixelRect {
        let hull = StrokeSession.convexHull(points)
        guard hull.count >= 3 else { return .zero }
        let ctx = scratch.context
        ctx.saveGState()
        ctx.setFillColor(style.color.opaque.cgColor)
        ctx.addLines(between: hull)
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
        let xs = hull.map(\.x), ys = hull.map(\.y)
        return PixelRect(enclosing: CGRect(x: xs.min()! - 1, y: ys.min()! - 1, width: xs.max()! - xs.min()! + 2, height: ys.max()! - ys.min()! + 2))
    }

    /// Monotone-chain convex hull, counter-clockwise.
    static func convexHull(_ points: [CGPoint]) -> [CGPoint] {
        let pts = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
        guard pts.count >= 3 else { return pts }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in pts {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        for p in pts.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }

    private func nib(at p: CGPoint, pressure: Double) -> PixelRect {
        fillHull(nibCorners(at: p, pressure: pressure))
    }

    /// Sweeps the flat nib from `a` to `b`: the convex hull of the nib at both ends, which is
    /// exactly the area a rigid flat nib covers along a straight segment.
    private func nibSweep(from a: CGPoint, to b: CGPoint, p0: Double, p1: Double) -> PixelRect {
        fillHull(nibCorners(at: a, pressure: p0) + nibCorners(at: b, pressure: p1))
    }

    // MARK: Airbrush

    private var sprayCount: Int { max(6, Int(style.size * style.size / 6)) }

    private func spray(at p: CGPoint, pressure: Double, count: Int) -> PixelRect {
        let radius = max(2, width(pressure))
        let w = scratch.width, h = scratch.height
        let c = premultipliedColor
        let n = style.usesPressure ? max(1, Int(Double(count) * max(0.1, pressure))) : count
        for _ in 0..<n {
            let angle = Double.random(in: 0..<(2 * .pi), using: &rng)
            let dist = radius * Double.random(in: 0...1, using: &rng).squareRoot()
            let x = Int((p.x + cos(angle) * dist).rounded(.down)), y = Int((p.y + sin(angle) * dist).rounded(.down))
            if x >= 0 && y >= 0 && x < w && y < h { scratch.pixels[y * w + x] = c }
        }
        let rr = Int(radius.rounded(.up)) + 1
        return PixelRect(x: Int(p.x) - rr, y: Int(p.y) - rr, width: 2 * rr + 1, height: 2 * rr + 1)
    }

    // MARK: Oil brush

    private func makeBristles() {
        let n = max(4, min(28, Int(style.size / 1.3)))
        bristles = (0..<n).map { i in
            let offset = (Double(i) + 0.5) / Double(n) - 0.5
            return (
                offset + Double.random(in: -0.15...0.15, using: &rng) / Double(n),
                Double.random(in: 0.55...1, using: &rng),
                Double.random(in: -0.22...0.22, using: &rng)
            )
        }
    }

    /// Paint load: the brush runs dry along the stroke, down to 45%.
    private var load: Double { max(0.45, 1 - travelled / 900) }

    private func bristleColor(_ tint: Double) -> CGColor {
        let base = style.color.opaque
        let mixed = tint >= 0 ? base.mixed(with: .white, tint) : base.mixed(with: .black, -tint)
        return mixed.cgColor
    }

    private func bristleDab(at p: CGPoint, pressure: Double) -> PixelRect {
        bristleSweep(from: CGPoint(x: p.x - 0.5, y: p.y), to: p, p0: pressure, p1: pressure)
    }

    private func bristleSweep(from a: CGPoint, to b: CGPoint, p0: Double, p1: Double) -> PixelRect {
        let wa = width(p0), wb = width(p1)
        // Bristles spread across a flat brush held at 45°, rotated slightly with direction.
        let perp = CGVector(dx: -direction.dy * 0.6 + 0.4 * 0.7071, dy: direction.dx * 0.6 + 0.4 * 0.7071)
        let len = max(0.01, hypot(perp.dx, perp.dy))
        let n = CGVector(dx: perp.dx / len, dy: perp.dy / len)
        let ctx = scratch.context
        ctx.saveGState()
        ctx.setLineCap(.round)
        let lineWidth = max(1, wb / Double(max(1, bristles.count)) * 1.9)
        ctx.setLineWidth(lineWidth)
        for br in bristles {
            let from = CGPoint(x: a.x + n.dx * br.offset * wa, y: a.y + n.dy * br.offset * wa)
            let to = CGPoint(x: b.x + n.dx * br.offset * wb, y: b.y + n.dy * br.offset * wb)
            ctx.setStrokeColor(bristleColor(br.tint).copy(alpha: br.alpha * load)!)
            ctx.move(to: from)
            ctx.addLine(to: to)
            ctx.strokePath()
        }
        ctx.restoreGState()
        let pad = max(wa, wb) / 2 + lineWidth + 2
        let box = CGRect(
            x: min(a.x, b.x) - pad, y: min(a.y, b.y) - pad, width: abs(a.x - b.x) + 2 * pad, height: abs(a.y - b.y) + 2 * pad)
        return PixelRect(enclosing: box)
    }
}

/// Renders a stroke along a polyline into a bitmap (used for shape outlines and tests).
public enum StrokeRasterizer {
    /// Strokes `points` with `style` on top of `bitmap`'s current pixels.
    @discardableResult
    public static func stroke(_ points: [CGPoint], style: StrokeStyle, into bitmap: Bitmap, closed: Bool = false) -> PixelRect {
        guard let first = points.first else { return .zero }
        let backup = Bitmap(size: bitmap.size)
        let scratch = Bitmap(size: bitmap.size)
        let session = StrokeSession(style: style, target: bitmap, backup: backup, scratch: scratch)
        session.begin(at: first)
        for p in points.dropFirst() { session.add(p) }
        if closed { session.add(first) }
        if case .brush(.airbrush) = style.kind {
            for _ in 0..<3 { session.tick() }
        }
        return session.finish()
    }
}
