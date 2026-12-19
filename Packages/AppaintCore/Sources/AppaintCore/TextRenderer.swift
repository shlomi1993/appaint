import CoreGraphics
import CoreText
import Foundation

/// Formatting of the Text tool.
public struct TextStyle: Equatable, Codable, Sendable {
    public enum Alignment: String, CaseIterable, Codable, Sendable {
        case left, center, right
    }

    public var fontName: String
    /// Size in points; Paint renders text at 96 DPI, so 1 pt = 96/72 px.
    public var pointSize: Double
    public var bold: Bool
    public var italic: Bool
    public var underline: Bool
    public var strikethrough: Bool
    public var alignment: Alignment
    /// When true the text box is filled with the secondary color.
    public var fillBackground: Bool

    public init(
        fontName: String = "Helvetica Neue", pointSize: Double = 11, bold: Bool = false, italic: Bool = false,
        underline: Bool = false, strikethrough: Bool = false, alignment: Alignment = .left, fillBackground: Bool = false
    ) {
        self.fontName = fontName
        self.pointSize = pointSize
        self.bold = bold
        self.italic = italic
        self.underline = underline
        self.strikethrough = strikethrough
        self.alignment = alignment
        self.fillBackground = fillBackground
    }

    public static let presetSizes: [Double] = [8, 9, 10, 11, 12, 14, 16, 18, 20, 22, 24, 26, 28, 36, 48, 72]

    public var pixelSize: Double { pointSize * 96 / 72 }

    /// The Core Text font with bold and italic applied when the family has those faces.
    public func ctFont(scale: Double = 1) -> CTFont {
        let base = CTFontCreateWithName(fontName as CFString, pixelSize * scale, nil)
        var traits: CTFontSymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        guard !traits.isEmpty else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, pixelSize * scale, nil, traits, traits) ?? base
    }
}

public enum TextRenderer {
    /// Attributed string as the Text tool lays it out.
    public static func attributedString(_ text: String, style: TextStyle, color: RGBA8) -> NSAttributedString {
        var alignment: CTTextAlignment
        switch style.alignment {
        case .left: alignment = .left
        case .center: alignment = .center
        case .right: alignment = .right
        }
        let para = withUnsafeBytes(of: &alignment) { ptr -> CTParagraphStyle in
            var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: ptr.baseAddress!)
            return CTParagraphStyleCreate(&setting, 1)
        }
        var attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): style.ctFont(),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cgColor,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): para,
        ]
        if style.underline {
            attrs[NSAttributedString.Key(kCTUnderlineStyleAttributeName as String)] = CTUnderlineStyle.single.rawValue
        }
        return NSAttributedString(string: text, attributes: attrs)
    }

    /// Height needed to show `text` at `width`.
    public static func fittingHeight(_ text: String, style: TextStyle, width: Double) -> Double {
        let s = attributedString(text.isEmpty ? " " : text, style: style, color: .black)
        let setter = CTFramesetterCreateWithAttributedString(s)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(
            setter, CFRange(location: 0, length: 0), nil, CGSize(width: width, height: .greatestFiniteMagnitude), nil)
        return ceil(size.height)
    }

    /// Renders text into a new bitmap of `size` (the text box), optionally on a background.
    public static func render(_ text: String, style: TextStyle, color: RGBA8, background: RGBA8?, size: PixelSize) -> Bitmap {
        let out = Bitmap(size: size)
        if let background, style.fillBackground { out.fill(background.opaque) }
        draw(text, style: style, color: color, in: CGRect(origin: .zero, size: size.cgSize), into: out)
        return out
    }

    /// Draws `text` into `rect` (top-left coordinates) of `bitmap`.
    public static func draw(_ text: String, style: TextStyle, color: RGBA8, in rect: CGRect, into bitmap: Bitmap) {
        guard !text.isEmpty else { return }
        let s = attributedString(text, style: style, color: color)
        let setter = CTFramesetterCreateWithAttributedString(s)
        // Lay out in a tall frame so text overflowing the box is clipped, not dropped.
        let layoutHeight = max(rect.height, fittingHeight(text, style: style, width: rect.width))
        let framePath = CGPath(rect: CGRect(x: 0, y: 0, width: rect.width, height: layoutHeight), transform: nil)
        let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), framePath, nil)
        let ctx = bitmap.context
        ctx.saveGState()
        ctx.clip(to: rect)
        // Back to Core Text's y-up space with the frame's top at rect.minY.
        ctx.translateBy(x: rect.minX, y: rect.minY + layoutHeight)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textMatrix = .identity
        ctx.setShouldSmoothFonts(false)
        CTFrameDraw(frame, ctx)
        if style.strikethrough { drawStrikethrough(frame, style: style, color: color, ctx: ctx) }
        ctx.restoreGState()
    }

    private static func drawStrikethrough(_ frame: CTFrame, style: TextStyle, color: RGBA8, ctx: CGContext) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        let font = style.ctFont()
        let y = CTFontGetXHeight(font) / 2
        let thickness = max(1, CTFontGetUnderlineThickness(font))
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(thickness)
        for (line, origin) in zip(lines, origins) {
            let width = CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line)
            guard width > 0 else { continue }
            ctx.move(to: CGPoint(x: origin.x, y: origin.y + y))
            ctx.addLine(to: CGPoint(x: origin.x + width, y: origin.y + y))
            ctx.strokePath()
        }
    }
}
