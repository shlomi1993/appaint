import AppaintCore
import SwiftUI
import UniformTypeIdentifiers

/// A picture file. Layers live in memory; saving flattens them into the chosen format.
final class PaintDocument: ReferenceFileDocument {
    static var readableContentTypes: [UTType] { ImageFormat.allCases.map(\.utType) }
    static var writableContentTypes: [UTType] { ImageFormat.allCases.map(\.utType) }

    let initialDocument: AppaintCore.Document
    private var modelStorage: EditorModel?

    /// New blank canvas with the default size from Settings (1152 × 648 white, like Paint).
    init() {
        initialDocument = AppaintCore.Document(size: SettingsKeys.defaultCanvasSize, background: .white)
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        let image = try ImageCodec.decode(data)
        initialDocument = AppaintCore.Document(image: image)
    }

    /// Created lazily on the main actor by the window.
    @MainActor var model: EditorModel {
        if let m = modelStorage { return m }
        let m = EditorModel(document: initialDocument)
        modelStorage = m
        return m
    }

    /// The flattened picture, taken on the main thread; encoding happens in `fileWrapper`.
    struct Snapshot {
        let bitmap: Bitmap
        let quality: Double
    }

    func snapshot(contentType: UTType) throws -> Snapshot {
        let flat: Bitmap = MainActor.assumeIsolated { model.editor.document.flattened() }
        let q = UserDefaults.standard.object(forKey: SettingsKeys.jpegQuality) as? Double ?? 0.9
        return Snapshot(bitmap: flat, quality: q)
    }

    func fileWrapper(snapshot: Snapshot, configuration: WriteConfiguration) throws -> FileWrapper {
        let format = ImageFormat(utType: configuration.contentType) ?? .png
        let data = try ImageCodec.encode(snapshot.bitmap, as: format, quality: snapshot.quality)
        return FileWrapper(regularFileWithContents: data)
    }
}

enum SettingsKeys {
    static let defaultWidth = "defaultCanvasWidth"
    static let defaultHeight = "defaultCanvasHeight"
    static let theme = "theme"
    static let jpegQuality = "jpegQuality"
    static let trackpadPressure = "trackpadPressure"
    static let historyLimitMB = "historyLimitMB"
    static let customColors = "customColors"

    static var defaultCanvasSize: PixelSize {
        let d = UserDefaults.standard
        let w = d.integer(forKey: defaultWidth), h = d.integer(forKey: defaultHeight)
        return PixelSize(
            width: w > 0 ? min(w, AppaintCore.Document.maxDimension) : PixelSize.paintDefault.width,
            height: h > 0 ? min(h, AppaintCore.Document.maxDimension) : PixelSize.paintDefault.height)
    }
}
