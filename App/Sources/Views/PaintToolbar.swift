import AppKit
import AppaintCore
import SwiftUI

/// Paint's toolbar: Selection · Image · Tools · Brushes · Shapes · Size · Colors · Layers, each
/// group captioned underneath.
struct PaintToolbar: View {
    @ObservedObject var model: EditorModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 0) {
                ToolGroup("Selection") { SelectionGroup(model: model) }
                ToolGroup("Image") { ImageGroup(model: model) }
                ToolGroup("Tools") { ToolsGroup(model: model) }
                if model.tool == .text {
                    ToolGroup("Text") { TextOptionsGroup(model: model) }
                }
                if model.tool == .eraser {
                    ToolGroup("Eraser") { EraserOptionsGroup(model: model) }
                }
                ToolGroup("Brushes") { BrushesGroup(model: model, dark: scheme == .dark) }
                ToolGroup("Shapes") { ShapesGroup(model: model, dark: scheme == .dark) }
                ToolGroup("Size") { SizeGroup(model: model, dark: scheme == .dark) }
                ToolGroup("Colors") { ColorsGroup(model: model) }
                ToolGroup("Layers", divider: false) {
                    BigButton(title: "Layers", systemImage: "square.3.layers.3d", selected: model.showLayers) {
                        model.showLayers.toggle()
                    }
                    .help("Show or hide the Layers panel (⌥⌘L)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .padding(.bottom, 2)
        }
        .frame(height: 96)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Toolbar")
    }
}

/// A captioned toolbar section.
struct ToolGroup<Content: View>: View {
    let title: String
    let divider: Bool
    @ViewBuilder let content: Content

    init(_ title: String, divider: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.divider = divider
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                HStack(alignment: .center, spacing: 6) { content }
                    .frame(height: 66)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
            if divider {
                Divider().frame(height: 74).padding(.top, 2)
            }
        }
    }
}

/// Small square icon button with a selected state.
struct IconButton: View {
    let title: String
    let systemImage: String
    var selected = false
    var size: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .regular))
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: 5).fill(selected ? Color.accentColor.opacity(0.22) : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(selected ? Color.accentColor.opacity(0.7) : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Large button with an icon above a label.
struct BigButton: View {
    let title: String
    let systemImage: String
    var selected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemImage).font(.system(size: 20))
                Text(title).font(.system(size: 10))
            }
            .frame(width: 52, height: 52)
            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor.opacity(0.22) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(selected ? Color.accentColor.opacity(0.7) : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: Selection

struct SelectionGroup: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        let isSelect = model.tool == .select
        let mode = model.settings.selectionMode
        VStack(spacing: 2) {
            IconButton(
                title: "Select (\(mode.displayName))", systemImage: mode == .rectangle ? "rectangle.dashed" : "lasso", selected: isSelect, size: 36
            ) {
                model.editor.setTool(.select)
            }
            .help("Select (S)")
            Menu {
                Picker("Shape", selection: Binding(get: { mode }, set: { model.editor.setSelectionMode($0) })) {
                    Label("Rectangle", systemImage: "rectangle.dashed").tag(SelectionMode.rectangle)
                    Label("Free-form", systemImage: "lasso").tag(SelectionMode.freeform)
                }
                .pickerStyle(.inline)
                Divider()
                Button("Select all") { model.editor.selectAll() }
                Button("Invert selection") { model.editor.invertSelection() }
                Button("Delete") { model.editor.deleteSelection() }
                Divider()
                Toggle("Transparent selection", isOn: model.binding(\.transparentSelection))
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 9))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 36)
            .accessibilityLabel("Selection options")
        }
    }
}

// MARK: Image

struct ImageGroup: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        HStack(spacing: 4) {
            VStack(spacing: 2) {
                IconButton(title: "Crop", systemImage: "crop") { model.editor.cropToSelection() }
                    .help("Crop to selection (⇧⌘X)")
                    .disabled(model.editor.selectionBounds == nil)
                IconButton(title: "Resize and skew", systemImage: "arrow.up.left.and.arrow.down.right") { model.showResizeDialog = true }
                    .help("Resize and skew (⇧⌘R)")
            }
            VStack(spacing: 2) {
                Menu {
                    Button("Rotate right 90°") { model.editor.rotate(.right90) }
                    Button("Rotate left 90°") { model.editor.rotate(.left90) }
                    Button("Rotate 180°") { model.editor.rotate(.half) }
                    Divider()
                    Button("Flip vertical") { model.editor.flip(.vertical) }
                    Button("Flip horizontal") { model.editor.flip(.horizontal) }
                } label: {
                    Image(systemName: "rotate.right").font(.system(size: 14))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 40, height: 26)
                .help("Rotate and flip")
                .accessibilityLabel("Rotate and flip")
                IconButton(title: "Remove background", systemImage: "person.crop.rectangle.badge.plus") { model.removeBackground() }
                    .help("Remove background (uses Apple Vision subject lifting)")
                    .disabled(model.isRemovingBackground)
            }
        }
    }
}

// MARK: Tools

struct ToolsGroup: View {
    @ObservedObject var model: EditorModel

    private let rows: [[(ToolKind, String, String)]] = [
        [(.pencil, "pencil", "Pencil (P)"), (.fill, "drop.fill", "Fill (B)"), (.text, "textformat", "Text (T)")],
        [(.eraser, "eraser", "Eraser (E)"), (.colorPicker, "eyedropper", "Color picker (I)"), (.magnifier, "magnifyingglass", "Magnifier (Z)")],
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(rows[r], id: \.0) { tool, icon, help in
                        IconButton(title: tool.displayName, systemImage: icon, selected: model.tool == tool) { model.editor.setTool(tool) }
                            .help(help)
                    }
                }
            }
        }
    }
}

// MARK: Brushes

struct BrushesGroup: View {
    @ObservedObject var model: EditorModel
    let dark: Bool

    var body: some View {
        VStack(spacing: 2) {
            IconButton(title: "Brush: \(model.settings.brush.displayName)", systemImage: icon(model.settings.brush), selected: model.tool == .brush, size: 36) {
                model.editor.setTool(.brush)
            }
            .help(model.settings.brush.displayName)
            Menu {
                ForEach(BrushKind.allCases) { kind in
                    Button {
                        model.editor.selectBrush(kind)
                    } label: {
                        Label {
                            Text(kind.displayName)
                        } icon: {
                            Image(nsImage: Previews.brush(kind, color: dark ? .white : .black, dark: dark))
                        }
                    }
                }
            } label: {
                Image(systemName: "chevron.down").font(.system(size: 9))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 36)
            .accessibilityLabel("Choose brush")
        }
    }

    func icon(_ kind: BrushKind) -> String {
        switch kind {
        case .brush: "paintbrush"
        case .calligraphyBrush: "paintbrush.pointed"
        case .calligraphyPen: "pencil.tip"
        case .airbrush: "aqi.medium"
        case .oilBrush: "paintbrush.fill"
        case .crayon: "pencil.and.scribble"
        case .marker: "highlighter"
        case .naturalPencil: "pencil.line"
        case .watercolor: "drop.halffull"
        }
    }
}

// MARK: Shapes

struct ShapesGroup: View {
    @ObservedObject var model: EditorModel
    let dark: Bool

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.vertical) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 1), count: 8), spacing: 1) {
                    ForEach(ShapeKind.allCases) { kind in
                        Button {
                            model.editor.selectShape(kind)
                        } label: {
                            Image(nsImage: Previews.shape(kind, dark: dark))
                                .resizable()
                                .frame(width: 18, height: 18)
                                .padding(2)
                                .background(
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(model.tool == .shape && model.settings.shape == kind ? Color.accentColor.opacity(0.25) : .clear))
                        }
                        .buttonStyle(.borderless)
                        .help(kind.displayName)
                        .accessibilityLabel(kind.displayName)
                        .accessibilityAddTraits(model.tool == .shape && model.settings.shape == kind ? .isSelected : [])
                    }
                }
            }
            .frame(width: 186, height: 66)
            .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.04)))
            VStack(alignment: .leading, spacing: 6) {
                Menu {
                    Picker("Outline", selection: model.binding(\.outline)) {
                        ForEach(OutlineStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Outline", systemImage: "square.dashed")
                }
                .menuStyle(.borderlessButton)
                .frame(width: 92)
                .accessibilityLabel("Shape outline: \(model.settings.outline.displayName)")
                Menu {
                    Picker("Fill", selection: model.binding(\.fill)) {
                        ForEach(FillStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Fill", systemImage: "square.fill")
                }
                .menuStyle(.borderlessButton)
                .frame(width: 92)
                .accessibilityLabel("Shape fill: \(model.settings.fill.displayName)")
            }
            .font(.system(size: 11))
        }
    }
}

// MARK: Size

struct SizeGroup: View {
    @ObservedObject var model: EditorModel
    let dark: Bool

    var body: some View {
        let size = model.editor.currentSize
        Menu {
            ForEach(ToolSettings.sizePresets, id: \.self) { px in
                Button {
                    model.editor.setSize(px)
                    model.flashSizePreview()
                } label: {
                    Label {
                        Text("\(Int(px))px")
                    } icon: {
                        Image(nsImage: Previews.sizeLine(px, dark: dark))
                    }
                }
            }
            Divider()
            Toggle("Show size slider", isOn: $model.showSizeSlider)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "line.3.horizontal").font(.system(size: 20))
                Text("\(Int(size))px").font(.system(size: 10)).monospacedDigit()
            }
            .frame(width: 52, height: 52)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 56)
        .disabled(!model.tool.usesSize)
        .help("Size")
        .accessibilityLabel("Size, \(Int(size)) pixels")
    }
}

/// Vertical size slider on the left of the canvas (Paint 2024), 1–248 px.
struct SizeSlider: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        VStack(spacing: 6) {
            Text("\(Int(model.editor.currentSize))")
                .font(.system(size: 10, weight: .medium)).monospacedDigit()
            Slider(
                value: Binding(
                    get: { sqrt(model.editor.currentSize) },
                    set: {
                        model.editor.setSize(($0 * $0).rounded())
                        model.flashSizePreview()
                    }),
                in: sqrt(ToolSettings.sizeRange.lowerBound)...sqrt(ToolSettings.sizeRange.upperBound)
            )
            .frame(width: 160)
            .rotationEffect(.degrees(-90))
            .frame(width: 24, height: 160)
            .accessibilityLabel("Size")
            .accessibilityValue("\(Int(model.editor.currentSize)) pixels")
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(.regularMaterial).shadow(radius: 2))
    }
}

// MARK: Colors

struct ColorsGroup: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        HStack(spacing: 10) {
            VStack(spacing: 4) {
                slot(.primary, model.settings.primary, label: "Color 1")
                slot(.secondary, model.settings.secondary, label: "Color 2")
            }
            VStack(spacing: 3) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(0..<10, id: \.self) { col in
                            let entry = Palette.standard[row * 10 + col]
                            swatch(entry.color, name: entry.name)
                        }
                    }
                }
                HStack(spacing: 3) {
                    ForEach(0..<Palette.customSlotCount, id: \.self) { i in
                        if let c = model.customColors[i] {
                            swatch(c, name: "Custom color \(c.hexString)")
                        } else {
                            ColorSwatch(color: nil).accessibilityHidden(true)
                        }
                    }
                }
            }
            Button {
                model.editColors(for: model.activeSlot)
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "paintpalette").font(.system(size: 20)).symbolRenderingMode(.multicolor)
                    Text("Edit colors").font(.system(size: 10))
                }
                .frame(width: 56, height: 52)
            }
            .buttonStyle(.borderless)
            .help("Edit colors")
            .accessibilityLabel("Edit colors")
        }
    }

    @ViewBuilder
    private func slot(_ which: EditorModel.ColorSlot, _ color: RGBA8, label: String) -> some View {
        Button {
            model.activeSlot = which
        } label: {
            ColorSwatch(color: color, size: 24, selected: model.activeSlot == which)
        }
        .buttonStyle(.borderless)
        .help("\(label) (\(which == .primary ? "left click" : "right click")) — X swaps")
        .accessibilityLabel("\(label), \(color.hexString)")
        .accessibilityAddTraits(model.activeSlot == which ? .isSelected : [])
        .contextMenu {
            Button("Edit color…") { model.editColors(for: which) }
            Button("Swap colors") { model.editor.swapColors() }
        }
    }

    private func swatch(_ color: RGBA8, name: String) -> some View {
        ColorSwatch(color: color)
            .overlay(
                ClickCatcher(
                    left: { model.pickColor(color, secondary: model.activeSlot == .secondary) },
                    right: { model.pickColor(color, secondary: true) })
            )
            .help(name)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.pickColor(color, secondary: model.activeSlot == .secondary) }
            .accessibilityAction(named: "Set as color 2") { model.pickColor(color, secondary: true) }
    }
}

/// Reports left and right clicks (SwiftUI has no right-click gesture on macOS).
struct ClickCatcher: NSViewRepresentable {
    let left: () -> Void
    let right: () -> Void

    func makeNSView(context: Context) -> CatcherView {
        CatcherView()
    }

    func updateNSView(_ v: CatcherView, context: Context) {
        v.left = left
        v.right = right
    }

    final class CatcherView: NSView {
        var left: (() -> Void)?
        var right: (() -> Void)?
        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { right?() } else { left?() }
        }
        override func rightMouseDown(with event: NSEvent) { right?() }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}

extension EditorModel {
    func editColors(for slot: ColorSlot) {
        editColorsTarget = slot
        showEditColors = true
    }

    func flashSizePreview() {
        canvas?.overlay?.sizePreviewUntil = Date().addingTimeInterval(0.8)
        canvas?.overlay?.needsDisplay = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { [weak self] in self?.canvas?.overlay?.needsDisplay = true }
    }
}
