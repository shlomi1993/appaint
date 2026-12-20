import AppKit
import AppaintCore
import UniformTypeIdentifiers

/// Images to and from the system pasteboard.
enum Pasteboard {
    static func write(_ bitmap: Bitmap, to pb: NSPasteboard = .general) {
        pb.clearContents()
        let item = NSPasteboardItem()
        if let png = try? ImageCodec.encode(bitmap, as: .png) { item.setData(png, forType: .png) }
        if let tiff = try? ImageCodec.encode(bitmap, as: .tiff) { item.setData(tiff, forType: .tiff) }
        pb.writeObjects([item])
    }

    static func readBitmap(from pb: NSPasteboard = .general) -> Bitmap? {
        // File URLs first: a file copied in Finder also puts the file's icon on the pasteboard
        // as TIFF, and pasting should bring in the picture, not its icon.
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            for url in urls {
                if let data = try? Data(contentsOf: url), let b = try? ImageCodec.decodeBitmap(data) { return b }
            }
            return nil
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            if let data = pb.data(forType: type), let b = try? ImageCodec.decodeBitmap(data) { return b }
        }
        if let image = NSImage(pasteboard: pb), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return Bitmap(image: cg)
        }
        return nil
    }

    static var hasImage: Bool {
        let pb = NSPasteboard.general
        if pb.availableType(from: [.png, .tiff]) != nil { return true }
        return NSImage.canInit(with: pb)
    }
}
