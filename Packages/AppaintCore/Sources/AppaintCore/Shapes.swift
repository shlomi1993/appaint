import CoreGraphics
import Foundation

/// The 23 shapes in Paint's Shapes gallery, in gallery order.
public enum ShapeKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case line, curve, oval, rectangle, roundedRectangle, polygon, triangle, rightTriangle, diamond, pentagon, hexagon
    case rightArrow, leftArrow, upArrow, downArrow
    case fourPointStar, fivePointStar, sixPointStar
    case roundedRectangularCallout, ovalCallout, cloudCallout, heart, lightning

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .line: "Line"
        case .curve: "Curve"
        case .oval: "Oval"
        case .rectangle: "Rectangle"
        case .roundedRectangle: "Rounded rectangle"
        case .polygon: "Polygon"
        case .triangle: "Triangle"
        case .rightTriangle: "Right triangle"
        case .diamond: "Diamond"
        case .pentagon: "Pentagon"
        case .hexagon: "Hexagon"
        case .rightArrow: "Right arrow"
        case .leftArrow: "Left arrow"
        case .upArrow: "Up arrow"
        case .downArrow: "Down arrow"
        case .fourPointStar: "Four-point star"
        case .fivePointStar: "Five-point star"
        case .sixPointStar: "Six-point star"
        case .roundedRectangularCallout: "Rounded rectangular callout"
        case .ovalCallout: "Oval callout"
        case .cloudCallout: "Cloud callout"
        case .heart: "Heart"
        case .lightning: "Lightning"
        }
    }

    /// Shapes defined by a bounding box (everything except line, curve and polygon).
    public var isBoxShape: Bool {
        switch self {
        case .line, .curve, .polygon: false
        default: true
        }
    }

    /// Line and curve can't be filled.
    public var isFillable: Bool { self != .line && self != .curve }

    /// The outline in the unit square (0…1, y down) for box shapes.
    public func unitPath() -> CGPath {
        let p = CGMutablePath()
        func poly(_ pts: [(Double, Double)]) {
            p.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) })
            p.closeSubpath()
        }
        switch self {
        case .line, .curve, .polygon:
            break
        case .oval:
            p.addEllipse(in: CGRect(x: 0, y: 0, width: 1, height: 1))
        case .rectangle:
            p.addRect(CGRect(x: 0, y: 0, width: 1, height: 1))
        case .roundedRectangle:
            // Corner radius is fixed in the unit square and rescaled per box in `path(in:)`.
            p.addRect(CGRect(x: 0, y: 0, width: 1, height: 1))
        case .triangle:
            poly([(0.5, 0), (1, 1), (0, 1)])
        case .rightTriangle:
            poly([(0, 0), (1, 1), (0, 1)])
        case .diamond:
            poly([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)])
        case .pentagon:
            poly(ShapeKind.regular(points: 5, inner: nil))
        case .hexagon:
            poly([(0.25, 0), (0.75, 0), (1, 0.5), (0.75, 1), (0.25, 1), (0, 0.5)])
        case .rightArrow:
            poly([(0, 0.25), (0.55, 0.25), (0.55, 0), (1, 0.5), (0.55, 1), (0.55, 0.75), (0, 0.75)])
        case .leftArrow:
            poly([(1, 0.25), (0.45, 0.25), (0.45, 0), (0, 0.5), (0.45, 1), (0.45, 0.75), (1, 0.75)])
        case .upArrow:
            poly([(0.25, 1), (0.25, 0.45), (0, 0.45), (0.5, 0), (1, 0.45), (0.75, 0.45), (0.75, 1)])
        case .downArrow:
            poly([(0.25, 0), (0.25, 0.55), (0, 0.55), (0.5, 1), (1, 0.55), (0.75, 0.55), (0.75, 0)])
        case .fourPointStar:
            poly(ShapeKind.regular(points: 4, inner: 0.32))
        case .fivePointStar:
            poly(ShapeKind.regular(points: 5, inner: 0.382))
        case .sixPointStar:
            poly(ShapeKind.regular(points: 6, inner: 0.577))
        case .roundedRectangularCallout, .ovalCallout, .cloudCallout:
            break  // built per box in `path(in:)` so corners and bumps stay round
        case .heart:
            p.move(to: CGPoint(x: 0.5, y: 0.25))
            p.addCurve(to: CGPoint(x: 0, y: 0.3), control1: CGPoint(x: 0.4, y: -0.05), control2: CGPoint(x: 0, y: 0))
            p.addCurve(to: CGPoint(x: 0.5, y: 1), control1: CGPoint(x: 0, y: 0.62), control2: CGPoint(x: 0.35, y: 0.78))
            p.addCurve(to: CGPoint(x: 1, y: 0.3), control1: CGPoint(x: 0.65, y: 0.78), control2: CGPoint(x: 1, y: 0.62))
            p.addCurve(to: CGPoint(x: 0.5, y: 0.25), control1: CGPoint(x: 1, y: 0), control2: CGPoint(x: 0.6, y: -0.05))
            p.closeSubpath()
        case .lightning:
            poly([
                (0.38, 0), (0.6, 0.27), (0.52, 0.31), (0.78, 0.55), (0.69, 0.6), (1, 1), (0.42, 0.68), (0.53, 0.63),
                (0.2, 0.43), (0.3, 0.38), (0, 0.19),
            ])
        }
        return p
    }

    /// Regular polygon or star inscribed in the unit square, first point at the top.
    static func regular(points n: Int, inner: Double?) -> [(Double, Double)] {
        var pts: [(Double, Double)] = []
        let count = inner == nil ? n : 2 * n
        for i in 0..<count {
            let angle = -Double.pi / 2 + Double(i) * 2 * .pi / Double(count)
            let r = (inner != nil && i % 2 == 1) ? inner! : 1
            pts.append((cos(angle) * r, sin(angle) * r))
        }
        // Normalize to fill the unit square exactly.
        let xs = pts.map(\.0), ys = pts.map(\.1)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        return pts.map { (($0.0 - minX) / (maxX - minX), ($0.1 - minY) / (maxY - minY)) }
    }
}

public enum OutlineStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case none, solid, crayon, marker, oil, naturalPencil, watercolor
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "No outline"
        case .solid: "Solid color"
        case .crayon: "Crayon"
        case .marker: "Marker"
        case .oil: "Oil"
        case .naturalPencil: "Natural pencil"
        case .watercolor: "Watercolor"
        }
    }

    var brush: BrushKind? {
        switch self {
        case .none, .solid: nil
        case .crayon: .crayon
        case .marker: .marker
        case .oil: .oilBrush
        case .naturalPencil: .naturalPencil
        case .watercolor: .watercolor
        }
    }
}

public enum FillStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case none, solid, crayon, marker, oil, naturalPencil, watercolor
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: "No fill"
        case .solid: "Solid color"
        case .crayon: "Crayon"
        case .marker: "Marker"
        case .oil: "Oil"
        case .naturalPencil: "Natural pencil"
        case .watercolor: "Watercolor"
        }
    }
}

/// Everything needed to draw one shape. Box shapes use `rect` and `rotation`; line, curve and
/// polygon use `points` (curve: start, control 1, control 2, end).
public struct ShapeSpec: Equatable {
    public var kind: ShapeKind
    public var rect: CGRect
    /// Radians, clockwise on screen, around the rect center.
    public var rotation: Double
    public var points: [CGPoint]
    public var closed: Bool
    public var outline: OutlineStyle
    public var fill: FillStyle
    public var outlineColor: RGBA8
    public var fillColor: RGBA8
    public var lineWidth: Double

    public init(
        kind: ShapeKind, rect: CGRect = .zero, rotation: Double = 0, points: [CGPoint] = [], closed: Bool = true,
        outline: OutlineStyle = .solid, fill: FillStyle = .none, outlineColor: RGBA8 = .black, fillColor: RGBA8 = .white,
        lineWidth: Double = 1
    ) {
        self.kind = kind
        self.rect = rect
        self.rotation = rotation
        self.points = points
        self.closed = closed
        self.outline = outline
        self.fill = fill
        self.outlineColor = outlineColor
        self.fillColor = fillColor
        self.lineWidth = lineWidth
    }

    var center: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

    /// Maps unrotated shape coordinates to the canvas.
    public var transform: CGAffineTransform {
        guard rotation != 0 else { return .identity }
        let c = center
        return CGAffineTransform(translationX: c.x, y: c.y).rotated(by: rotation).translatedBy(x: -c.x, y: -c.y)
    }

    /// The shape's outline in canvas coordinates.
    public var path: CGPath {
        let p = CGMutablePath()
        switch kind {
        case .line:
            if points.count >= 2 {
                p.move(to: points[0])
                p.addLine(to: points[1])
            }
            return p
        case .curve:
            if points.count >= 4 {
                p.move(to: points[0])
                p.addCurve(to: points[3], control1: points[1], control2: points[2])
            }
            return p
        case .polygon:
            guard let first = points.first else { return p }
            p.move(to: first)
            for q in points.dropFirst() { p.addLine(to: q) }
            if closed && points.count > 2 { p.closeSubpath() }
            return p
        default:
            let r = rect.standardized
            var t = transform
            if let built = boxPath(in: r) {
                return built.copy(using: &t) ?? built
            }
            var m = CGAffineTransform(translationX: r.minX, y: r.minY).scaledBy(x: max(r.width, 0.001), y: max(r.height, 0.001))
                .concatenating(t)
            return kind.unitPath().copy(using: &m) ?? p
        }
    }

    /// Shapes whose geometry depends on absolute size.
    private func boxPath(in r: CGRect) -> CGPath? {
        switch kind {
        case .roundedRectangle:
            let radius = min(r.width, r.height) * 0.18
            return CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .roundedRectangularCallout:
            let body = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.76)
            let radius = min(body.width, body.height) * 0.18
            let bubble = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)
            return bubble.union(tail(r, from: body.maxY - 1), using: .winding)
        case .ovalCallout:
            let body = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.8)
            let bubble = CGPath(ellipseIn: body, transform: nil)
            return bubble.union(tail(r, from: body.maxY - body.height * 0.12), using: .winding)
        case .cloudCallout:
            let body = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height * 0.78)
            let bumps: [(Double, Double, Double)] = [
                (0.2, 0.32, 0.24), (0.42, 0.2, 0.27), (0.68, 0.22, 0.25), (0.84, 0.45, 0.2), (0.7, 0.72, 0.24),
                (0.42, 0.78, 0.25), (0.18, 0.66, 0.22), (0.5, 0.5, 0.33),
            ]
            var merged: CGPath = CGPath(rect: .zero, transform: nil)
            for (bx, by, br) in bumps {
                let cx = body.minX + bx * body.width, cy = body.minY + by * body.height
                let e = CGRect(x: cx - br * body.width, y: cy - br * body.height, width: 2 * br * body.width, height: 2 * br * body.height)
                merged = merged.union(CGPath(ellipseIn: e, transform: nil), using: .winding)
            }
            // Thought-bubble dots trailing down-left.
            for (dx, dy, dr) in [(0.22, 0.86, 0.06), (0.14, 0.95, 0.04)] {
                let d = CGRect(
                    x: r.minX + (dx - dr) * r.width, y: r.minY + dy * r.height - dr * r.height,
                    width: 2 * dr * r.width, height: 2 * dr * r.height)
                merged = merged.union(CGPath(ellipseIn: d, transform: nil), using: .winding)
            }
            return merged
        default:
            return nil
        }
    }

    /// Speech tail pointing down-left from the bubble.
    private func tail(_ r: CGRect, from y: CGFloat) -> CGPath {
        let t = CGMutablePath()
        t.move(to: CGPoint(x: r.minX + r.width * 0.22, y: y))
        t.addLine(to: CGPoint(x: r.minX + r.width * 0.1, y: r.maxY))
        t.addLine(to: CGPoint(x: r.minX + r.width * 0.42, y: y))
        t.closeSubpath()
        return t
    }

    /// Canvas-space bounds including the stroke.
    public var renderBounds: CGRect {
        let b = path.boundingBoxOfPath
        guard !b.isNull else { return .null }
        let pad = (outline == .none ? 0 : lineWidth) + 3
        return b.insetBy(dx: -pad, dy: -pad)
    }
}

/// Rasterizes shapes into bitmaps.
public enum ShapeRenderer {
    /// Renders `spec` clipped to `canvas`; returns the bitmap and where it goes, or nil if it
    /// is entirely outside.
    public static func render(_ spec: ShapeSpec, canvas: PixelRect) -> (Bitmap, PixelRect)? {
        let area = PixelRect(enclosing: spec.renderBounds).intersection(canvas)
        guard !area.isEmpty else { return nil }
        let out = Bitmap(width: area.width, height: area.height)
        draw(spec, into: out, offset: CGPoint(x: -area.x, y: -area.y))
        return (out, area)
    }

    /// Draws `spec` on top of `bitmap`, translating canvas coordinates by `offset`.
    public static func draw(_ spec: ShapeSpec, into bitmap: Bitmap, offset: CGPoint = .zero) {
        var t = CGAffineTransform(translationX: offset.x, y: offset.y)
        guard let path = spec.path.copy(using: &t), !path.isEmpty else { return }
        let ctx = bitmap.context

        if spec.kind.isFillable && spec.fill != .none && (spec.kind != .polygon || spec.closed) {
            if spec.fill == .solid {
                ctx.saveGState()
                ctx.setFillColor(spec.fillColor.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                ctx.restoreGState()
            } else {
                texturedFill(path, style: spec.fill, color: spec.fillColor, into: bitmap, offset: offset)
            }
        }

        switch spec.outline {
        case .none:
            break
        case .solid:
            ctx.saveGState()
            ctx.setStrokeColor(spec.outlineColor.cgColor)
            ctx.setLineWidth(spec.lineWidth)
            ctx.setLineJoin(spec.kind == .line || spec.kind == .curve ? .round : .miter)
            ctx.setLineCap(spec.kind == .line || spec.kind == .curve ? .round : .butt)
            ctx.setMiterLimit(4)
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
        default:
            let style = StrokeStyle(kind: .brush(spec.outline.brush!), color: spec.outlineColor, size: max(2, spec.lineWidth))
            for poly in flatten(path) where poly.points.count > 1 {
                StrokeRasterizer.stroke(poly.points, style: style, into: bitmap, closed: poly.closed)
            }
        }
    }

    /// A path as polylines (curves subdivided).
    public static func flatten(_ path: CGPath, segments: Int = 24) -> [(points: [CGPoint], closed: Bool)] {
        var result: [(points: [CGPoint], closed: Bool)] = []
        var current: [CGPoint] = []
        var start = CGPoint.zero
        func flush(_ closed: Bool) {
            if current.count > 1 { result.append((current, closed)) }
            current = []
        }
        path.applyWithBlock { el in
            let e = el.pointee
            switch e.type {
            case .moveToPoint:
                flush(false)
                start = e.points[0]
                current = [start]
            case .addLineToPoint:
                current.append(e.points[0])
            case .addQuadCurveToPoint:
                let p0 = current.last ?? start, c = e.points[0], p1 = e.points[1]
                for i in 1...segments {
                    current.append(quadPoint(p0, c, p1, CGFloat(i) / CGFloat(segments)))
                }
            case .addCurveToPoint:
                let p0 = current.last ?? start, c1 = e.points[0], c2 = e.points[1], p1 = e.points[2]
                for i in 1...segments {
                    current.append(cubicPoint(p0, c1, c2, p1, CGFloat(i) / CGFloat(segments)))
                }
            case .closeSubpath:
                flush(true)
            @unknown default:
                break
            }
        }
        flush(false)
        return result
    }

    static func quadPoint(_ p0: CGPoint, _ c: CGPoint, _ p1: CGPoint, _ t: CGFloat) -> CGPoint {
        let u: CGFloat = 1 - t
        let a: CGFloat = u * u, b: CGFloat = 2 * u * t, d: CGFloat = t * t
        let x: CGFloat = a * p0.x + b * c.x + d * p1.x
        let y: CGFloat = a * p0.y + b * c.y + d * p1.y
        return CGPoint(x: x, y: y)
    }

    static func cubicPoint(_ p0: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ p1: CGPoint, _ t: CGFloat) -> CGPoint {
        let u: CGFloat = 1 - t
        let a: CGFloat = u * u * u, b: CGFloat = 3 * u * u * t, c: CGFloat = 3 * u * t * t, d: CGFloat = t * t * t
        let x: CGFloat = a * p0.x + b * c1.x + c * c2.x + d * p1.x
        let y: CGFloat = a * p0.y + b * c1.y + c * c2.y + d * p1.y
        return CGPoint(x: x, y: y)
    }

    /// Fills `path` with a brush-like texture.
    static func texturedFill(_ path: CGPath, style: FillStyle, color: RGBA8, into bitmap: Bitmap, offset: CGPoint) {
        let area = PixelRect(enclosing: path.boundingBoxOfPath.insetBy(dx: -1, dy: -1)).intersection(bitmap.bounds)
        guard !area.isEmpty else { return }
        let mask = Bitmap(width: area.width, height: area.height)
        let mctx = mask.context
        mctx.translateBy(x: CGFloat(-area.x), y: CGFloat(-area.y))
        mctx.setFillColor(color.opaque.cgColor)
        mctx.addPath(path)
        mctx.fillPath()
        let ox = Int(-offset.x), oy = Int(-offset.y)
        for y in 0..<area.height {
            for x in 0..<area.width {
                let s = mask.pixels[y * area.width + x]
                if s == 0 { continue }
                let cx = area.x + x + ox, cy = area.y + y + oy
                let f: UInt32
                switch style {
                case .crayon: f = StrokeTexture.crayon.value(cx, cy) * 256 / 255
                case .marker: f = 141
                case .watercolor: f = StrokeTexture.wash.value(cx, cy) * 128 / 255
                case .naturalPencil:
                    // Diagonal hatching with graphite grain.
                    let hatch = (cx + cy) % 4 < 2
                    f = hatch ? StrokeTexture.graphite.value(cx, cy) * 230 / 255 : 0
                case .oil:
                    // Horizontal streaks with varying density.
                    let streak = Noise.value(0, cy) & 0xFF
                    f = 150 + (streak * 106) / 255
                case .none, .solid: f = 256
                }
                let i = (area.y + y) * bitmap.width + area.x + x
                bitmap.pixels[i] = PixelMath.over(PixelMath.scale(s, f), bitmap.pixels[i])
            }
        }
    }
}
