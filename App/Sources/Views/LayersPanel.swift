import AppKit
import AppaintCore
import SwiftUI

/// Paint's Layers panel: top of the list is the topmost layer.
struct LayersPanel: View {
    @ObservedObject var model: EditorModel
    @State private var renaming: UUID?
    @State private var renameText = ""

    private var layers: [Layer] { model.document.layers }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Layers").font(.headline)
                Spacer()
                Button {
                    model.editor.addLayer()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("New layer (⇧⌘N)")
                .accessibilityLabel("Add layer")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Divider()
            List {
                ForEach(Array(layers.enumerated().reversed()), id: \.element.id) { index, layer in
                    row(layer, index: index)
                        .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
                }
                .onMove { source, destination in
                    // List order is reversed (top first); convert to document indices.
                    guard let s = source.first else { return }
                    let n = layers.count
                    let finalDisplay = destination > s ? destination - 1 : destination
                    let from = n - 1 - s
                    let to = max(0, min(n - 1, n - 1 - finalDisplay))
                    model.editor.moveLayer(from: from, to: to)
                }
            }
            .listStyle(.sidebar)
            .accessibilityLabel("Layer list")
            Divider()
            opacityControl
            HStack(spacing: 14) {
                Button {
                    model.editor.duplicateLayer(model.document.activeLayerIndex)
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .help("Duplicate layer (⌘J)")
                .accessibilityLabel("Duplicate layer")
                Button {
                    model.editor.mergeDown(model.document.activeLayerIndex)
                } label: {
                    Image(systemName: "arrow.down.square")
                }
                .help("Merge down")
                .accessibilityLabel("Merge down")
                .disabled(model.document.activeLayerIndex == 0)
                Button {
                    model.editor.deleteLayer(model.document.activeLayerIndex)
                } label: {
                    Image(systemName: "trash")
                }
                .help("Delete layer")
                .accessibilityLabel("Delete layer")
                .disabled(layers.count < 2)
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
        .background(.background)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Layers panel")
    }

    private var opacityControl: some View {
        let index = model.document.activeLayerIndex
        let layer = model.document.activeLayer
        return VStack(alignment: .leading, spacing: 2) {
            Text("Opacity \(Int((layer.opacity * 100).rounded()))%").font(.caption).foregroundStyle(.secondary)
            Slider(
                value: Binding(get: { layer.opacity }, set: { model.editor.setLayerOpacity(index, $0, final: false) }),
                in: 0...1
            ) { editing in
                if !editing { model.editor.setLayerOpacity(index, layer.opacity, final: true) }
            }
            .controlSize(.small)
            .accessibilityLabel("Layer opacity")
            .accessibilityValue("\(Int((layer.opacity * 100).rounded())) percent")
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    @ViewBuilder
    private func row(_ layer: Layer, index: Int) -> some View {
        let active = index == model.document.activeLayerIndex
        HStack(spacing: 8) {
            LayerThumbnail(layer: layer, version: model.thumbnailVersion)
                .frame(width: 56, height: 38)
            if renaming == layer.id {
                TextField("Name", text: $renameText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        model.editor.renameLayer(index, to: renameText)
                        renaming = nil
                    }
                    .onExitCommand { renaming = nil }
            } else {
                Text(layer.name)
                    .lineLimit(1)
                    .opacity(layer.isVisible ? 1 : 0.5)
                    .onTapGesture(count: 2) {
                        renameText = layer.name
                        renaming = layer.id
                    }
            }
            Spacer(minLength: 0)
            Button {
                model.editor.setLayerVisible(index, !layer.isVisible)
            } label: {
                Image(systemName: layer.isVisible ? "eye" : "eye.slash").foregroundStyle(layer.isVisible ? .primary : .secondary)
            }
            .buttonStyle(.borderless)
            .help(layer.isVisible ? "Hide layer" : "Show layer")
            .accessibilityLabel(layer.isVisible ? "Hide \(layer.name)" : "Show \(layer.name)")
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 6).fill(active ? Color.accentColor.opacity(0.2) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { model.editor.selectLayer(index) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(layer.name)\(layer.isVisible ? "" : ", hidden")\(active ? ", selected" : "")")
        .accessibilityAction { model.editor.selectLayer(index) }
        .contextMenu {
            Button("Rename") {
                renameText = layer.name
                renaming = layer.id
            }
            Button("Duplicate") { model.editor.duplicateLayer(index) }
            Button("Merge down") { model.editor.mergeDown(index) }.disabled(index == 0)
            Button(layer.isVisible ? "Hide" : "Show") { model.editor.setLayerVisible(index, !layer.isVisible) }
            Divider()
            Button("Delete", role: .destructive) { model.editor.deleteLayer(index) }.disabled(layers.count < 2)
        }
    }
}

/// Layer preview on a checkerboard, sampled straight from the pixels (cheap at any size).
struct LayerThumbnail: View {
    let layer: Layer
    let version: Int

    var body: some View {
        Image(nsImage: Self.cachedImage(for: layer, version: version))
            .resizable()
            .aspectRatio(contentMode: .fit)
            .background(Image(nsImage: Self.checker).resizable(resizingMode: .tile))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.primary.opacity(0.2)))
            .accessibilityHidden(true)
    }

    static let checker: NSImage = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { _ in
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 8, height: 8).fill()
        NSColor(white: 0.82, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 4, height: 4).fill()
        NSRect(x: 4, y: 4, width: 4, height: 4).fill()
        return true
    }

    /// Rendered thumbnails by layer, reused until the pixels may have changed (`version`), so
    /// re-renders for tool or color changes don't resample every layer.
    @MainActor private static var cache: [UUID: (version: Int, size: PixelSize, image: NSImage)] = [:]

    @MainActor static func cachedImage(for layer: Layer, version: Int) -> NSImage {
        if let hit = cache[layer.id], hit.version == version, hit.size == layer.bitmap.size { return hit.image }
        let image = render(layer.bitmap, maxSize: CGSize(width: 112, height: 76))
        if cache.count > 256 { cache.removeAll() }
        cache[layer.id] = (version, layer.bitmap.size, image)
        return image
    }

    static func render(_ b: Bitmap, maxSize: CGSize) -> NSImage {
        let scale = min(maxSize.width / CGFloat(b.width), maxSize.height / CGFloat(b.height), 1)
        let w = max(1, Int(CGFloat(b.width) * scale)), h = max(1, Int(CGFloat(b.height) * scale))
        let out = Bitmap(width: w, height: h)
        for y in 0..<h {
            let sy = min(b.height - 1, Int((Double(y) + 0.5) / Double(h) * Double(b.height)))
            for x in 0..<w {
                let sx = min(b.width - 1, Int((Double(x) + 0.5) / Double(w) * Double(b.width)))
                out.pixels[y * w + x] = b.pixels[sy * b.width + sx]
            }
        }
        return NSImage(cgImage: out.makeImage(), size: NSSize(width: w, height: h))
    }
}
