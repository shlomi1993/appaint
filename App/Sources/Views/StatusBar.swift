import AppaintCore
import SwiftUI

/// Bottom bar: cursor position, selection size, canvas size, file size, and zoom controls.
struct StatusBar: View {
    @ObservedObject var model: EditorModel
    @ObservedObject var status: StatusModel

    var body: some View {
        HStack(spacing: 18) {
            item("cursorarrow.rays", status.cursor.map { "\($0.x), \($0.y)px" } ?? "", label: "Cursor position")
                .frame(width: 110, alignment: .leading)
            item("rectangle.dashed", status.selectionSize.map { "\($0.width) × \($0.height)px" } ?? "", label: "Selection size")
                .frame(width: 120, alignment: .leading)
            item("rectangle", "\(model.document.size.width) × \(model.document.size.height)px", label: "Canvas size")
                .frame(width: 130, alignment: .leading)
            item("internaldrive", model.fileSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "", label: "File size")
                .frame(width: 100, alignment: .leading)
            Spacer(minLength: 8)
            ZoomControls(model: model, zoom: model.zoomState)
        }
        .font(.system(size: 11))
        .monospacedDigit()
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Status bar")
    }

    private func item(_ icon: String, _ text: String, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(text).lineLimit(1)
        }
        // macOS doesn't surface accessibilityValue for plain groups, so the reading goes in the
        // label ("Canvas size: 1152 × 648px").
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(text.isEmpty ? "none" : text)")
        .accessibilityIdentifier("status.\(label)")
        .help(label)
    }
}

struct ZoomControls: View {
    let model: EditorModel
    @ObservedObject var zoom: ZoomModel

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(EditorModel.zoomPresets.reversed(), id: \.self) { z in
                    Button(Self.format(z)) { model.setZoom(z) }
                }
                Divider()
                Button("Fit to window") { model.zoomToFit() }
            } label: {
                Text(Self.format(zoom.value)).frame(width: 52, alignment: .trailing)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Zoom level")
            .accessibilityValue(Self.format(zoom.value))
            Button {
                model.zoomStep(-1)
            } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(.borderless)
            .help("Zoom out (⌘−)")
            .accessibilityLabel("Zoom out")
            // Logarithmic slider: equal steps feel equal at every zoom.
            Slider(
                value: Binding(get: { log2(zoom.value) }, set: { model.setZoom(pow(2, $0)) }),
                in: log2(EditorModel.zoomRange.lowerBound)...log2(EditorModel.zoomRange.upperBound)
            )
            .frame(width: 130)
            .controlSize(.small)
            .accessibilityLabel("Zoom")
            .accessibilityValue(Self.format(zoom.value))
            Button {
                model.zoomStep(1)
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(.borderless)
            .help("Zoom in (⌘+)")
            .accessibilityLabel("Zoom in")
            Button {
                model.zoomToFit()
            } label: {
                Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help("Fit to window (⌘9)")
            .accessibilityLabel("Fit to window")
        }
    }

    static func format(_ z: Double) -> String {
        let pct = z * 100
        return pct.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(pct))%" : String(format: "%.1f%%", pct)
    }
}
