import CoreGraphics
import Foundation

/// A straight (non-premultiplied) 8-bit sRGB color.
public struct RGBA8: Hashable, Codable, Sendable, CustomStringConvertible {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8
    public var a: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public init(hex: UInt32) {
        self.init(r: UInt8((hex >> 16) & 0xFF), g: UInt8((hex >> 8) & 0xFF), b: UInt8(hex & 0xFF))
    }

    /// Parses "#RRGGBB", "RRGGBB" or "#RGB". Returns nil on bad input.
    public init?(hexString: String) {
        var s = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(hex: v)
    }

    public static let black = RGBA8(r: 0, g: 0, b: 0)
    public static let white = RGBA8(r: 255, g: 255, b: 255)
    public static let clear = RGBA8(r: 0, g: 0, b: 0, a: 0)

    public var hexString: String { String(format: "#%02X%02X%02X", r, g, b) }
    public var description: String { a == 255 ? hexString : "\(hexString)@\(a)" }

    /// Premultiplied pixel in the bitmap's memory layout (R, G, B, A bytes).
    public var premultiplied: UInt32 {
        let a32 = UInt32(a)
        if a32 == 255 { return UInt32(r) | UInt32(g) << 8 | UInt32(b) << 16 | 0xFF00_0000 }
        let pr = (UInt32(r) * a32 + 127) / 255
        let pg = (UInt32(g) * a32 + 127) / 255
        let pb = (UInt32(b) * a32 + 127) / 255
        return pr | pg << 8 | pb << 16 | a32 << 24
    }

    /// Converts a premultiplied pixel back to a straight color.
    public init(premultiplied p: UInt32) {
        let a = UInt8(p >> 24)
        let r = UInt8(p & 0xFF), g = UInt8((p >> 8) & 0xFF), b = UInt8((p >> 16) & 0xFF)
        if a == 255 || a == 0 {
            self.init(r: a == 0 ? 0 : r, g: a == 0 ? 0 : g, b: a == 0 ? 0 : b, a: a)
        } else {
            func un(_ c: UInt8) -> UInt8 { UInt8(min(255, (UInt32(c) * 255 + UInt32(a) / 2) / UInt32(a))) }
            self.init(r: un(r), g: un(g), b: un(b), a: a)
        }
    }

    public var opaque: RGBA8 { RGBA8(r: r, g: g, b: b, a: 255) }

    public var cgColor: CGColor {
        CGColor(
            colorSpace: Bitmap.colorSpace,
            components: [CGFloat(r) / 255, CGFloat(g) / 255, CGFloat(b) / 255, CGFloat(a) / 255]
        ) ?? CGColor(gray: 0, alpha: 1)
    }

    public init?(cgColor: CGColor) {
        guard let c = cgColor.converted(to: Bitmap.colorSpace, intent: .defaultIntent, options: nil),
            let comps = c.components, comps.count >= 3
        else { return nil }
        func q(_ v: CGFloat) -> UInt8 { UInt8(max(0, min(255, (v * 255).rounded()))) }
        self.init(r: q(comps[0]), g: q(comps[1]), b: q(comps[2]), a: comps.count > 3 ? q(comps[3]) : 255)
    }

    /// Mixes toward `other` by `t` (0…1).
    public func mixed(with other: RGBA8, _ t: Double) -> RGBA8 {
        func m(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(max(0, min(255, (Double(a) * (1 - t) + Double(b) * t).rounded()))) }
        return RGBA8(r: m(r, other.r), g: m(g, other.g), b: m(b, other.b), a: m(a, other.a))
    }
}

/// Hue (0…360), saturation and value (0…1).
public struct HSV: Hashable, Sendable {
    public var h: Double
    public var s: Double
    public var v: Double

    public init(h: Double, s: Double, v: Double) {
        self.h = h
        self.s = s
        self.v = v
    }

    public init(_ c: RGBA8) {
        let r = Double(c.r) / 255, g = Double(c.g) / 255, b = Double(c.b) / 255
        let mx = max(r, g, b), mn = min(r, g, b), d = mx - mn
        var h = 0.0
        if d > 0 {
            if mx == r {
                h = 60 * ((g - b) / d).truncatingRemainder(dividingBy: 6)
            } else if mx == g {
                h = 60 * ((b - r) / d + 2)
            } else {
                h = 60 * ((r - g) / d + 4)
            }
        }
        if h < 0 { h += 360 }
        self.init(h: h, s: mx == 0 ? 0 : d / mx, v: mx)
    }

    public var rgb: RGBA8 {
        let c = v * s
        let hh = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let x = c * (1 - abs(hh.truncatingRemainder(dividingBy: 2) - 1))
        let (r1, g1, b1): (Double, Double, Double)
        switch Int(hh) {
        case 0: (r1, g1, b1) = (c, x, 0)
        case 1: (r1, g1, b1) = (x, c, 0)
        case 2: (r1, g1, b1) = (0, c, x)
        case 3: (r1, g1, b1) = (0, x, c)
        case 4: (r1, g1, b1) = (x, 0, c)
        default: (r1, g1, b1) = (c, 0, x)
        }
        let m = v - c
        func q(_ t: Double) -> UInt8 { UInt8(max(0, min(255, ((t + m) * 255).rounded()))) }
        return RGBA8(r: q(r1), g: q(g1), b: q(b1))
    }
}

/// The standard 20-color palette shown in Paint since Windows 7.
public enum Palette {
    public struct Entry: Hashable, Sendable {
        public let name: String
        public let color: RGBA8
    }

    public static let standard: [Entry] = [
        Entry(name: "Black", color: RGBA8(hex: 0x000000)),
        Entry(name: "Gray 50%", color: RGBA8(hex: 0x7F7F7F)),
        Entry(name: "Dark red", color: RGBA8(hex: 0x880015)),
        Entry(name: "Red", color: RGBA8(hex: 0xED1C24)),
        Entry(name: "Orange", color: RGBA8(hex: 0xFF7F27)),
        Entry(name: "Yellow", color: RGBA8(hex: 0xFFF200)),
        Entry(name: "Green", color: RGBA8(hex: 0x22B14C)),
        Entry(name: "Turquoise", color: RGBA8(hex: 0x00A2E8)),
        Entry(name: "Indigo", color: RGBA8(hex: 0x3F48CC)),
        Entry(name: "Purple", color: RGBA8(hex: 0xA349A4)),
        Entry(name: "White", color: RGBA8(hex: 0xFFFFFF)),
        Entry(name: "Gray 25%", color: RGBA8(hex: 0xC3C3C3)),
        Entry(name: "Brown", color: RGBA8(hex: 0xB97A57)),
        Entry(name: "Rose", color: RGBA8(hex: 0xFFAEC9)),
        Entry(name: "Gold", color: RGBA8(hex: 0xFFC90E)),
        Entry(name: "Light yellow", color: RGBA8(hex: 0xEFE4B0)),
        Entry(name: "Lime", color: RGBA8(hex: 0xB5E61D)),
        Entry(name: "Light turquoise", color: RGBA8(hex: 0x99D9EA)),
        Entry(name: "Blue gray", color: RGBA8(hex: 0x7092BE)),
        Entry(name: "Lavender", color: RGBA8(hex: 0xC8BFE7)),
    ]

    public static let customSlotCount = 10
}
