import AppKit
import AppaintCore
import SwiftUI

/// The menu bar. File/Window/Help come from DocumentGroup; Edit, Image, Layers, View and the
/// app menu are customized here. Shortcuts follow macOS conventions (see docs/research.md §3).
struct AppCommands: Commands {
    @FocusedObject private var model: EditorModel?

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Appaint") { AboutPanel.show() }
        }

        // File
        CommandGroup(after: .newItem) {
            Button("Import to Canvas…") { model?.importToCanvas() }
                .keyboardShortcut("i", modifiers: [.command, .option])
                .disabled(model == nil)
        }
        CommandGroup(after: .saveItem) {
            Button("Export…") { model?.export() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(model == nil)
            Divider()
            Button("Image Properties…") { model?.showPropertiesDialog = true }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(model == nil)
        }
        CommandGroup(replacing: .printItem) {
            Button("Page Setup…") { NSApp.runPageLayout(nil) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            Button("Print…") { model?.print() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(model == nil)
        }

        // Edit
        CommandGroup(replacing: .undoRedo) {
            Button(undoTitle) { routed("undo:") { model?.undo() } }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(model == nil)
            Button(redoTitle) { routed("redo:") { model?.redo() } }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(model == nil)
            Button("Redo") { routed("redo:") { model?.redo() } }
                .keyboardShortcut("y", modifiers: .command)
                .disabled(model == nil)
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { routed("cut:") { model?.cut() } }.keyboardShortcut("x", modifiers: .command)
            Button("Copy") { routed("copy:") { model?.copy() } }.keyboardShortcut("c", modifiers: .command)
            Button("Copy Visible Layers") { model?.copyVisible() }.keyboardShortcut("c", modifiers: [.command, .shift])
            Button("Paste") { routed("paste:") { model?.paste() } }.keyboardShortcut("v", modifiers: .command)
            Button("Delete") { routed("delete:") { model?.editor.deleteSelection() } }
            Divider()
            Button("Select All") { routed("selectAll:") { model?.editor.selectAll() } }.keyboardShortcut("a", modifiers: .command)
            Button("Deselect") { model?.editor.escape() }.keyboardShortcut("d", modifiers: .command)
            Button("Invert Selection") { model?.editor.invertSelection() }.keyboardShortcut("i", modifiers: [.command, .shift])
        }

        // Image
        CommandMenu("Image") {
            Button("Crop to Selection") { model?.editor.cropToSelection() }
                .keyboardShortcut("x", modifiers: [.command, .shift])
            Button("Resize and Skew…") { model?.showResizeDialog = true }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            Divider()
            Button("Rotate Right 90°") { model?.editor.rotate(.right90) }
                .keyboardShortcut("r", modifiers: [.command, .option])
            Button("Rotate Left 90°") { model?.editor.rotate(.left90) }
                .keyboardShortcut("l", modifiers: [.command, .option, .shift])
            Button("Rotate 180°") { model?.editor.rotate(.half) }
            Button("Flip Vertical") { model?.editor.flip(.vertical) }
            Button("Flip Horizontal") { model?.editor.flip(.horizontal) }
            Divider()
            Button("Remove Background") { model?.removeBackground() }
                .disabled(model?.isRemovingBackground ?? true)
            Button("Flatten Image") { model?.editor.flattenLayers() }
        }
        .disabledWhenNoDocument(model)

        // Tools (single-key shortcuts work on the canvas; listed here for discoverability)
        CommandMenu("Tools") {
            ForEach(ToolKind.allCases) { tool in
                Button(tool.displayName + (tool.shortcutKey.map { "  (\(String($0).uppercased()))" } ?? "")) {
                    model?.editor.setTool(tool)
                }
            }
            Divider()
            Menu("Brushes") {
                ForEach(BrushKind.allCases) { b in Button(b.displayName) { model?.editor.selectBrush(b) } }
            }
            Menu("Shapes") {
                ForEach(ShapeKind.allCases) { s in Button(s.displayName) { model?.editor.selectShape(s) } }
            }
            Divider()
            Button("Swap Colors  (X)") { model?.editor.swapColors() }
            Button("Edit Colors…") { model?.editColors(for: model?.activeSlot ?? .primary) }
            Button("Increase Size  (])") { if let m = model { m.editor.setSize(m.editor.currentSize + 1) } }
            Button("Decrease Size  ([)") { if let m = model { m.editor.setSize(m.editor.currentSize - 1) } }
        }
        .disabledWhenNoDocument(model)

        // Layers
        CommandMenu("Layers") {
            Button("New Layer") { model?.editor.addLayer() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Duplicate Layer") { if let m = model { m.editor.duplicateLayer(m.document.activeLayerIndex) } }
                .keyboardShortcut("j", modifiers: .command)
            Button("Delete Layer") { if let m = model { m.editor.deleteLayer(m.document.activeLayerIndex) } }
            Button("Merge Down") { if let m = model { m.editor.mergeDown(m.document.activeLayerIndex) } }
                .keyboardShortcut("e", modifiers: [.command, .option])
            Divider()
            Button("Show or Hide Layers Panel") { model?.showLayers.toggle() }
                .keyboardShortcut("l", modifiers: [.command, .option])
        }
        .disabledWhenNoDocument(model)

        // View
        CommandGroup(before: .toolbar) {
            Button("Zoom In") { model?.zoomStep(1) }.keyboardShortcut("+", modifiers: .command)
            Button("Zoom In") { model?.zoomStep(1) }.keyboardShortcut("=", modifiers: .command)
            Button("Zoom Out") { model?.zoomStep(-1) }.keyboardShortcut("-", modifiers: .command)
            Button("Actual Size") { model?.setZoom(1) }.keyboardShortcut("0", modifiers: .command)
            Button("Fit to Window") { model?.zoomToFit() }.keyboardShortcut("9", modifiers: .command)
            Divider()
            Toggle("Rulers", isOn: binding(\.showRulers)).keyboardShortcut("r", modifiers: .command)
            Toggle("Gridlines", isOn: binding(\.showGrid)).keyboardShortcut("'", modifiers: .command)
            Toggle("Status Bar", isOn: binding(\.showStatusBar)).keyboardShortcut("/", modifiers: .command)
            Toggle("Size Slider", isOn: binding(\.showSizeSlider))
            Divider()
        }
    }

    private var undoTitle: String {
        if let n = model?.editor.history.undoName, model?.editor.canUndo == true { return "Undo \(n.capitalizedFirst)" }
        return "Undo"
    }

    private var redoTitle: String {
        if let n = model?.editor.history.redoName, model?.editor.canRedo == true { return "Redo \(n.capitalizedFirst)" }
        return "Redo"
    }

    private func binding(_ keyPath: ReferenceWritableKeyPath<EditorModel, Bool>) -> Binding<Bool> {
        Binding(get: { model?[keyPath: keyPath] ?? false }, set: { model?[keyPath: keyPath] = $0 })
    }

    /// Text fields (layer rename, the Text tool, dialogs) keep their own editing commands.
    private func routed(_ action: String, fallback: () -> Void) {
        if let responder = NSApp.keyWindow?.firstResponder, responder is NSText, responder.responds(to: Selector(action)) {
            NSApp.sendAction(Selector(action), to: nil, from: nil)
        } else {
            fallback()
        }
    }
}

extension View {
    func disabledWhenNoDocument(_ model: EditorModel?) -> some View { disabled(model == nil) }
}

extension Commands {
    func disabledWhenNoDocument(_ model: EditorModel?) -> some Commands { self }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

enum AboutPanel {
    @MainActor static func show() {
        let credits = NSAttributedString(
            string: "A raster paint app for macOS modeled on the layout and behavior of the classic Windows paint program.\n"
                + "Independent project. Not affiliated with or endorsed by Microsoft or Apple.\n"
                + "Icons are SF Symbols or original artwork. MIT License.",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "Appaint", .credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
}
