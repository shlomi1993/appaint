import AppKit
import AppaintCore
import SwiftUI

/// Small images rendered with the real core rasterizers, so galleries show exactly what each
/// brush, shape and size draws (and no third-party artwork is needed).
@MainActor
enum Previews {
    private static var cache: [String: NSImage] = [:]

    static func image(_ bitmap: Bitmap, scale: CGFloat = 2) -> NSImage {
        NSImage(cgImage: bitmap.makeImage(), size: NSSize(width: CGFloat(bitmap.width) / scale, height: CGFloat(bitmap.height) / scale))
    }

    /// A wavy sample stroke for a brush.
    static func brush(_ kind: BrushKind, color: RGBA8, dark: Bool) -> NSImage {
        let key = "brush-\(kind.rawValue)-\(color.hexString)"
        if let img = cache[key] { return img }
        let b = Bitmap(width: 160, height: 40)
        var pts: [CGPoint] = []
        for i in 0...60 {
            let x = 12 + Double(i) * 2.27
            pts.append(CGPoint(x: x, y: 20 + sin(Double(i) / 60 * 2 * .pi) * 9))
        }
        StrokeRasterizer.stroke(pts, style: StrokeStyle(kind: .brush(kind), color: color, size: 10), into: b)
        let img = image(b)
        cache[key] = img
        return img
    }

    /// Outline icon for a shape in the gallery.
    static func shape(_ kind: ShapeKind, dark: Bool) -> NSImage {
        let key = "shape-\(kind.rawValue)-\(dark)"
        if let img = cache[key] { return img }
        let b = Bitmap(width: 40, height: 40)
        let color = dark ? RGBA8(r: 235, g: 235, b: 235) : RGBA8(r: 40, g: 40, b: 40)
        var spec = ShapeSpec(kind: kind, rect: CGRect(x: 5, y: 7, width: 30, height: 26), outline: .solid, fill: .none, outlineColor: color, lineWidth: 2.4)
        switch kind {
        case .line: spec.points = [CGPoint(x: 7, y: 33), CGPoint(x: 33, y: 7)]
        case .curve: spec.points = [CGPoint(x: 6, y: 30), CGPoint(x: 14, y: 2), CGPoint(x: 26, y: 38), CGPoint(x: 34, y: 10)]
        case .polygon:
            spec.points = [CGPoint(x: 8, y: 30), CGPoint(x: 12, y: 8), CGPoint(x: 26, y: 12), CGPoint(x: 33, y: 24), CGPoint(x: 20, y: 33)]
            spec.closed = true
        default: break
        }
        ShapeRenderer.draw(spec, into: b)
        let img = image(b)
        cache[key] = img
        return img
    }

    /// A horizontal line of the given width for the Size menu.
    static func sizeLine(_ px: Double, dark: Bool) -> NSImage {
        let key = "size-\(px)-\(dark)"
        if let img = cache[key] { return img }
        let b = Bitmap(width: 120, height: 24)
        let color = dark ? RGBA8(r: 235, g: 235, b: 235) : RGBA8(r: 30, g: 30, b: 30)
        b.fill(color, in: PixelRect(x: 8, y: 12 - Int(px) / 2, width: 104, height: max(1, Int(px))))
        let img = NSImage(cgImage: b.makeImage(), size: NSSize(width: 60, height: 12))
        cache[key] = img
        return img
    }
}

/// Paint's round color swatch.
struct ColorSwatch: View {
    let color: RGBA8?
    var size: CGFloat = 18
    var selected = false

    var body: some View {
        ZStack {
            if let color {
                Circle().fill(Color(cgColor: color.cgColor))
            } else {
                Circle().fill(Color.clear)
            }
            Circle().strokeBorder(Color.primary.opacity(color == nil ? 0.25 : 0.18), lineWidth: 1)
            if selected {
                Circle().strokeBorder(Color.accentColor, lineWidth: 2).padding(-3)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
    }
}
