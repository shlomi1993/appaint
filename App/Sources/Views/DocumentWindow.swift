import AppKit
import AppaintCore
import SwiftUI

/// One document window: toolbar, canvas (with size slider), layers panel and status bar.
struct DocumentWindow: View {
    @ObservedObject var model: EditorModel
    let fileURL: URL?

    var body: some View {
        VStack(spacing: 0) {
            PaintToolbar(model: model)
            Divider()
            HStack(spacing: 0) {
                ZStack(alignment: .leading) {
                    CanvasRepresentable(model: model)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Canvas")
                    if model.tool.usesSize && model.showSizeSlider {
                        SizeSlider(model: model)
                            .padding(.leading, model.showRulers ? 28 : 8)
                    }
                }
                if model.showLayers {
                    Divider()
                    LayersPanel(model: model)
                        .frame(width: 220)
                        .transition(.move(edge: .trailing))
                }
            }
            if model.showStatusBar {
                Divider()
                StatusBar(model: model, status: model.status)
            }
        }
        .frame(minWidth: 820, minHeight: 520)
        .focusedSceneObject(model)
        .background(
            WindowAccessor { window in
                model.hostDocument = NSDocumentController.shared.document(for: window)
                window.tabbingMode = .preferred
                if SnapshotSupport.isAutomatedRun { window.isRestorable = false }
                // UI tests run in a window that fits CI's 1024×768 screen, so they see the same
                // (partly folded) toolbar locally and on CI.
                if SnapshotSupport.isUITesting, !model.didSizeTestWindow {
                    model.didSizeTestWindow = true
                    window.setContentSize(NSSize(width: 1000, height: 680))
                    window.center()
                }
            }
        )
        .onAppear {
            model.fileURL = fileURL
            model.refreshFileInfo()
            SnapshotSupport.scheduleIfRequested(model: model)
        }
        .onChange(of: fileURL) { _, url in
            model.fileURL = url
            model.refreshFileInfo()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            model.refreshFileInfo()
        }
        .onReceive(Timer.publish(every: 3, on: .main, in: .common).autoconnect()) { _ in
            model.refreshFileInfo()
        }
        .sheet(isPresented: $model.showResizeDialog) { ResizeSkewDialog(model: model) }
        .sheet(isPresented: $model.showPropertiesDialog) { ImagePropertiesDialog(model: model) }
        .sheet(isPresented: $model.showEditColors) { EditColorsDialog(model: model) }
        .alert(item: $model.alert) { item in
            Alert(title: Text(item.title), message: Text(item.message))
        }
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    NSApp.sendAction(#selector(NSDocument.save(_:)), to: nil, from: nil)
                } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .help("Save (⌘S)")
                Button {
                    model.undo()
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .help("Undo (⌘Z)")
                .disabled(!model.editor.canUndo)
                Button {
                    model.redo()
                } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward")
                }
                .help("Redo (⇧⌘Z)")
                .disabled(!model.editor.canRedo)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.showLayers)
    }
}

extension EditorModel {
    /// Updates the status bar's file size and Image Properties' last-saved date.
    func refreshFileInfo() {
        guard let url = fileURL, let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            if fileSize != nil { fileSize = nil }
            return
        }
        let size = (attrs[.size] as? NSNumber)?.intValue
        if size != fileSize { fileSize = size }
        let date = attrs[.modificationDate] as? Date
        if date != lastSaved { lastSaved = date }
    }
}

/// Gives access to the hosting NSWindow.
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let v = AccessorView()
        v.onWindow = onWindow
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class AccessorView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async { [weak self] in self?.onWindow?(window) }
        }
    }
}
