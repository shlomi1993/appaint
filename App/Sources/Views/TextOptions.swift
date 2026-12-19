import AppKit
import AppaintCore
import SwiftUI

/// Contextual toolbar group shown while the Text tool is active, like Paint's text toolbar:
/// font, size, bold, italic, underline, strikethrough, alignment and background fill.
/// Changes apply to the text being edited right away.
struct TextOptionsGroup: View {
    @ObservedObject var model: EditorModel

    static let families: [String] = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

    private var style: Binding<TextStyle> { model.binding(\.textStyle) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Picker("Font", selection: style.fontName) {
                    ForEach(Self.families, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(width: 150)
                .help("Font")
                Picker("Font size", selection: style.pointSize) {
                    ForEach(TextStyle.presetSizes, id: \.self) { Text("\(Int($0))").tag($0) }
                }
                .labelsHidden()
                .frame(width: 64)
                .help("Font size (points)")
            }
            HStack(spacing: 4) {
                toggle("bold", "Bold", style.bold)
                toggle("italic", "Italic", style.italic)
                toggle("underline", "Underline", style.underline)
                toggle("strikethrough", "Strikethrough", style.strikethrough)
                Divider().frame(height: 18)
                Picker("Alignment", selection: style.alignment) {
                    Image(systemName: "text.alignleft").tag(TextStyle.Alignment.left).accessibilityLabel("Align left")
                    Image(systemName: "text.aligncenter").tag(TextStyle.Alignment.center).accessibilityLabel("Center")
                    Image(systemName: "text.alignright").tag(TextStyle.Alignment.right).accessibilityLabel("Align right")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 96)
                .help("Alignment")
                Divider().frame(height: 18)
                toggle("rectangle.fill", "Fill background with color 2", style.fillBackground)
            }
        }
    }

    private func toggle(_ icon: String, _ title: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Image(systemName: icon).frame(width: 16)
        }
        .toggleStyle(.button)
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Contextual group for the eraser: how strongly it erases (Paint 2026 eraser transparency).
struct EraserOptionsGroup: View {
    @ObservedObject var model: EditorModel

    var body: some View {
        VStack(spacing: 4) {
            Text("\(Int((model.settings.eraserStrength * 100).rounded()))%")
                .font(.system(size: 11))
                .monospacedDigit()
            Slider(value: model.binding(\.eraserStrength), in: 0.05...1)
                .frame(width: 110)
                .controlSize(.small)
                .help("Eraser strength: lower values fade pixels instead of removing them")
                .accessibilityLabel("Eraser strength")
        }
    }
}
