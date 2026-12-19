import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// File formats Appaint reads and writes.
public enum ImageFormat: String, CaseIterable, Identifiable, Sendable {
    case png, jpeg, bmp, gif, tiff, heic

    public var id: String { rawValue }

    public var utType: UTType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        case .bmp: .bmp
        case .gif: .gif
        case .tiff: .tiff
        case .heic: .heic
        }
    }

    public var displayName: String {
        switch self {
        case .png: "PNG"
        case .jpeg: "JPEG"
        case .bmp: "BMP"
        case .gif: "GIF"
        case .tiff: "TIFF"
        case .heic: "HEIC"
        }
    }

    public var fileExtension: String {
        switch self {
        case .jpeg: "jpg"
        default: rawValue
        }
    }

    /// Formats without an alpha channel get composited over white when saved.
    public var supportsTransparency: Bool {
        switch self {
        case .jpeg, .bmp: false
        default: true
        }
    }

    public var supportsQuality: Bool { self == .jpeg || self == .heic }

    public init?(utType: UTType) {
        guard let f = ImageFormat.allCases.first(where: { utType.conforms(to: $0.utType) }) else { return nil }
        self = f
    }

    public init?(fileExtension ext: String) {
        switch ext.lowercased() {
        case "png": self = .png
        case "jpg", "jpeg", "jpe": self = .jpeg
        case "bmp", "dib": self = .bmp
        case "gif": self = .gif
        case "tif", "tiff": self = .tiff
        case "heic", "heif": self = .heic
        default: return nil
        }
    }
}

public enum ImageCodecError: Error, LocalizedError, Equatable {
    case unreadable
    case tooLarge(PixelSize)
    case encodeFailed(ImageFormat)

    public var errorDescription: String? {
        switch self {
        case .unreadable: "The file isn't a picture Appaint can open, or it's damaged."
        case .tooLarge(let s): "The picture is too large (\(s)). The maximum is \(Document.maxDimension) pixels on a side."
        case .encodeFailed(let f): "The picture couldn't be saved as \(f.displayName)."
        }
    }
}

/// Reads and writes images with ImageIO.
public enum ImageCodec {
    public static func decode(_ data: Data) throws -> CGImage {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) > 0,
            let image = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCache: true] as CFDictionary)
        else { throw ImageCodecError.unreadable }
        let size = PixelSize(width: image.width, height: image.height)
        if size.width > Document.maxDimension || size.height > Document.maxDimension {
            throw ImageCodecError.tooLarge(size)
        }
        return applyingOrientation(image, source: src)
    }

    /// Bitmap from encoded data.
    public static func decodeBitmap(_ data: Data) throws -> Bitmap {
        Bitmap(image: try decode(data))
    }

    /// Encodes a bitmap. Formats without alpha are composited over white.
    public static func encode(_ bitmap: Bitmap, as format: ImageFormat, quality: Double = 0.9, dpi: Double = 96) throws -> Data {
        let source = format.supportsTransparency ? bitmap : bitmap.flattenedOver(.white)
        let image = source.makeImage()
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else {
            throw ImageCodecError.encodeFailed(format)
        }
        var props: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        if format.supportsQuality { props[kCGImageDestinationLossyCompressionQuality] = max(0, min(1, quality)) }
        CGImageDestinationAddImage(dest, opaqueIfNeeded(image, format: format), props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ImageCodecError.encodeFailed(format) }
        return data as Data
    }

    private static func opaqueIfNeeded(_ image: CGImage, format: ImageFormat) -> CGImage {
        guard !format.supportsTransparency,
            let ctx = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: Bitmap.colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return image }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return ctx.makeImage() ?? image
    }

    /// Rotates camera images so pixels match how they're displayed.
    private static func applyingOrientation(_ image: CGImage, source: CGImageSource) -> CGImage {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let raw = props[kCGImagePropertyOrientation] as? UInt32, raw > 1, raw <= 8
        else { return image }
        let b = Bitmap(image: image)
        let out: Bitmap
        switch raw {
        case 2: out = ImageOps.flip(b, .horizontal)
        case 3: out = ImageOps.rotate(b, .half)
        case 4: out = ImageOps.flip(b, .vertical)
        case 5: out = ImageOps.flip(ImageOps.rotate(b, .right90), .horizontal)
        case 6: out = ImageOps.rotate(b, .right90)
        case 7: out = ImageOps.flip(ImageOps.rotate(b, .left90), .horizontal)
        case 8: out = ImageOps.rotate(b, .left90)
        default: out = b
        }
        return out.makeImage()
    }
}
