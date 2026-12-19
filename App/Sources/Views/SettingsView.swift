import AppaintCore
import SwiftUI

/// Appaint > Settings (⌘,).
struct SettingsView: View {
    @AppStorage(SettingsKeys.defaultWidth) private var width = PixelSize.paintDefault.width
    @AppStorage(SettingsKeys.defaultHeight) private var height = PixelSize.paintDefault.height
    @AppStorage(SettingsKeys.theme) private var theme = Theme.system.rawValue
    @AppStorage(SettingsKeys.jpegQuality) private var jpegQuality = 0.9
    @AppStorage(SettingsKeys.trackpadPressure) private var trackpadPressure = false
    @AppStorage(SettingsKeys.historyLimitMB) private var historyMB = 1024

    var body: some View {
        Form {
            Section("New picture") {
                HStack {
                    TextField("Width", value: $width, format: .number).frame(width: 80).accessibilityLabel("Default width in pixels")
                    Text("×")
                    TextField("Height", value: $height, format: .number).frame(width: 80).accessibilityLabel("Default height in pixels")
                    Text("pixels").foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset to 1152 × 648") {
                        width = PixelSize.paintDefault.width
                        height = PixelSize.paintDefault.height
                    }
                }
            }
            Section("Appearance") {
                Picker("Theme", selection: $theme) {
                    ForEach(Theme.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .onChange(of: theme) { _, t in Theme.apply(t) }
            }
            Section("Saving") {
                HStack {
                    Text("JPEG and HEIC quality")
                    Slider(value: $jpegQuality, in: 0.1...1).frame(width: 180)
                    Text("\(Int(jpegQuality * 100))%").monospacedDigit()
                }
            }
            Section("Input") {
                Toggle("Use trackpad force for brush pressure", isOn: $trackpadPressure)
                Text("Drawing tablets and Apple Pencil (via Sidecar) always use pressure.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Memory") {
                Picker("Undo history limit", selection: $historyMB) {
                    Text("256 MB").tag(256)
                    Text("512 MB").tag(512)
                    Text("1 GB").tag(1024)
                    Text("2 GB").tag(2048)
                    Text("4 GB").tag(4096)
                }
                Text("Applies to pictures opened after the change.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .fixedSize()
        .onChange(of: width) { _, w in width = max(1, min(w, AppaintCore.Document.maxDimension)) }
        .onChange(of: height) { _, h in height = max(1, min(h, AppaintCore.Document.maxDimension)) }
    }
}
