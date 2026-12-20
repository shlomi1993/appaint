import AppKit
import AppaintCore
import Combine
import SwiftUI

/// Status bar values that change on every mouse move, kept apart from `EditorModel` so the
/// toolbar doesn't re-render while the pointer moves.
@MainActor
final class StatusModel: ObservableObject {
    @Published var cursor: PixelPoint?
    @Published var selectionSize: PixelSize?
}

/// The zoom level, kept apart from `EditorModel` because it changes on every pinch event and
/// only the zoom controls show it.
@MainActor
final class ZoomModel: ObservableObject {
    @Published var value: Double = 1
}

/// The window's editing state: wraps the core `Editor` and adds view state (zoom, panels,
/// rulers). Owned by `PaintDocument`.
@MainActor
final class EditorModel: ObservableObject {
    let editor: Editor
    let status = StatusModel()
    let zoomState = ZoomModel()

    /// Zoom: screen points per canvas pixel. Not published here: views that show it observe
    /// `zoomState`, so pinching doesn't re-render the toolbar and panels.
    var zoom: Double {
        get { zoomState.value }
        set {
            zoomState.value = newValue
            editor.viewScale = newValue
        }
    }
    @Published var showRulers = false
    @Published var showGrid = false
    @Published var showStatusBar = true
    @Published var showLayers = false
    @Published var showSizeSlider = true
    @Published var customColors: [RGBA8?] = Array(repeating: nil, count: Palette.customSlotCount)
    @Published var fileURL: URL?
    @Published var fileSize: Int?
    @Published var lastSaved: Date?
    @Published var alert: AlertItem?
    /// Bumped when layer pixels change, so thumbnails refresh.
    @Published var thumbnailVersion = 0

    /// Presented sheets.
    @Published var showResizeDialog = false
    @Published var showPropertiesDialog = false
    @Published var showEditColors = false
    @Published var editColorsTarget: ColorSlot = .primary
    /// Which color slot a left click on the palette sets (Paint's Color 1 / Color 2).
    @Published var activeSlot: ColorSlot = .primary
    @Published var isRemovingBackground = false
    /// UI tests size each window once (see `DocumentWindow`).
    var didSizeTestWindow = false

    enum ColorSlot { case primary, secondary }

    struct AlertItem: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    /// The canvas view, for redraws and zoom requests.
    weak var canvas: CanvasView?
    /// The NSDocument behind the SwiftUI document, for change counting.
    weak var hostDocument: NSDocument?

    static let zoomPresets: [Double] = [0.125, 0.25, 0.5, 1, 2, 3, 4, 5, 6, 7, 8, 12, 16]
    static let zoomRange: ClosedRange<Double> = 0.125...16

    init(document: Document) {
        let limitMB = UserDefaults.standard.integer(forKey: SettingsKeys.historyLimitMB)
        editor = Editor(document: document, historyLimit: (limitMB > 0 ? limitMB : 1024) << 20)
        editor.settings.trackpadPressure = UserDefaults.standard.bool(forKey: SettingsKeys.trackpadPressure)
        if let data = UserDefaults.standard.array(forKey: SettingsKeys.customColors) as? [String] {
            customColors = (0..<Palette.customSlotCount).map { i in i < data.count ? RGBA8(hexString: data[i]) : nil }
        }
        editor.onChange = { [weak self] change in self?.editorChanged(change) }
        editor.onHistory = { [weak self] event in self?.historyEvent(event) }
        editor.onZoomRequest = { [weak self] request in self?.handleZoomRequest(request) }
    }

    // MARK: Editor callbacks

    private func editorChanged(_ change: EditorChange) {
        switch change {
        case .pixels(let rect):
            canvas?.canvasPixelsChanged(rect)
        case .structure:
            canvas?.documentStructureChanged()
            thumbnailVersion &+= 1
        case .overlay:
            canvas?.overlayChanged()
            status.selectionSize = editor.selectionBounds?.size
        case .settings, .tool:
            objectWillChange.send()
            canvas?.toolChanged()
        }
    }

    private func historyEvent(_ event: HistoryEvent) {
        // Drives the window's "Edited" state: done/undone/redone keep the count balanced so
        // undoing back to the saved state clears it.
        switch event {
        case .pushed: hostDocument?.updateChangeCount(.changeDone)
        case .undone: hostDocument?.updateChangeCount(.changeUndone)
        case .redone: hostDocument?.updateChangeCount(.changeRedone)
        }
        thumbnailVersion &+= 1
    }

    private func handleZoomRequest(_ request: ZoomRequest) {
        switch request {
        case .zoomIn(let p): zoomStep(1, around: p)
        case .zoomOut(let p): zoomStep(-1, around: p)
        }
    }

    // MARK: Convenience

    var document: Document { editor.document }
    var settings: ToolSettings {
        get { editor.settings }
        set { editor.settings = newValue }
    }
    var tool: ToolKind { editor.tool }

    func binding<T>(_ keyPath: WritableKeyPath<ToolSettings, T>) -> Binding<T> {
        Binding(get: { self.editor.settings[keyPath: keyPath] }, set: { self.editor.settings[keyPath: keyPath] = $0 })
    }

    // MARK: Zoom

    func setZoom(_ value: Double, around canvasPoint: CGPoint? = nil) {
        let z = min(Self.zoomRange.upperBound, max(Self.zoomRange.lowerBound, value))
        canvas?.setZoom(z, anchor: canvasPoint)
        if canvas == nil { zoom = z }
    }

    func zoomStep(_ direction: Int, around p: CGPoint? = nil) {
        let next: Double
        if direction > 0 {
            next = Self.zoomPresets.first { $0 > zoom + 0.0001 } ?? Self.zoomRange.upperBound
        } else {
            next = Self.zoomPresets.last { $0 < zoom - 0.0001 } ?? Self.zoomRange.lowerBound
        }
        setZoom(next, around: p)
    }

    func zoomToFit() {
        canvas?.zoomToFit()
    }

    // MARK: Commands

    func undo() {
        editor.undo()
    }

    func redo() {
        editor.redo()
    }

    func copy() {
        guard let b = editor.copySelection() else { return }
        Pasteboard.write(b)
    }

    func copyVisible() {
        guard let b = editor.copyVisible() else { return }
        Pasteboard.write(b)
    }

    func cut() {
        guard let b = editor.cutSelection() else { return }
        Pasteboard.write(b)
    }

    func paste() {
        guard let b = Pasteboard.readBitmap() else { return }
        paste(b)
    }

    /// Pastes at the top-left of the visible area (as Paint does).
    func paste(_ bitmap: Bitmap, at origin: PixelPoint? = nil) {
        editor.paste(bitmap, at: origin ?? canvas?.visibleCanvasOrigin ?? PixelPoint(x: 0, y: 0))
    }

    func newLayer() { editor.addLayer() }

    func pickColor(_ color: RGBA8, secondary: Bool) {
        if secondary { editor.settings.secondary = color } else { editor.settings.primary = color }
    }

    func addCustomColor(_ color: RGBA8) {
        if let i = customColors.firstIndex(where: { $0 == nil }) {
            customColors[i] = color
        } else {
            customColors.removeFirst()
            customColors.append(color)
        }
        // Scripted runs (UI tests, screenshots) must not change the user's saved colors.
        guard !SnapshotSupport.isAutomatedRun else { return }
        UserDefaults.standard.set(customColors.map { $0?.hexString ?? "" }, forKey: SettingsKeys.customColors)
    }

    func showError(_ title: String, _ error: Error) {
        alert = AlertItem(title: title, message: error.localizedDescription)
    }

    /// Opens an image file as a new document window via the document controller.
    static func openInNewWindow(_ url: URL) {
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error { NSApp.presentError(error) }
        }
    }
}
