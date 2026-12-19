import AppKit
import AppaintCore
import SwiftUI

/// Paint's Resize and Skew dialog.
struct ResizeSkewDialog: View {
    @ObservedObject var model: EditorModel
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable {
        case percentage = "Percentage"
        case pixels = "Pixels"
    }

    @State private var mode: Mode = .percentage
    @State private var horizontal: Double = 100
    @State private var vertical: Double = 100
    @State private var keepAspect = true
    @State private var skewH: Double = 0
    @State private var skewV: Double = 0

    /// Size of what's being resized: the selection if there is one, otherwise the canvas.
    private var baseSize: PixelSize { model.editor.selectionBounds?.size ?? model.document.size }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Resize and skew").font(.title3.weight(.semibold))
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("By", selection: $mode) {
                        ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _, m in
                        horizontal = m == .percentage ? 100 : Double(baseSize.width)
                        vertical = m == .percentage ? 100 : Double(baseSize.height)
                    }
                    numberRow("Horizontal", $horizontal, icon: "arrow.left.and.right")
                        .onChange(of: horizontal) { _, h in syncAspect(changedHorizontal: true, value: h) }
                    numberRow("Vertical", $vertical, icon: "arrow.up.and.down")
                        .onChange(of: vertical) { _, v in syncAspect(changedHorizontal: false, value: v) }
                    Toggle("Maintain aspect ratio", isOn: $keepAspect)
                }
                .padding(4)
            } label: {
                Text("Resize")
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    numberRow("Horizontal", $skewH, icon: "skew", unit: "°")
                    numberRow("Vertical", $skewV, icon: "skew", unit: "°")
                }
                .padding(4)
            } label: {
                Text("Skew (degrees)")
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("OK") { apply() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    @State private var syncing = false

    private func syncAspect(changedHorizontal: Bool, value: Double) {
        guard keepAspect, !syncing else { return }
        syncing = true
        defer { syncing = false }
        if mode == .percentage {
            if changedHorizontal { vertical = value } else { horizontal = value }
        } else {
            let ratio = Double(baseSize.height) / Double(max(1, baseSize.width))
            if changedHorizontal { vertical = (value * ratio).rounded() } else { horizontal = (value / ratio).rounded() }
        }
    }

    private func numberRow(_ label: String, _ value: Binding<Double>, icon: String, unit: String? = nil) -> some View {
        HStack {
            Text(label).frame(width: 80, alignment: .leading)
            TextField(label, value: value, format: .number.precision(.fractionLength(0...1)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 90)
                .accessibilityLabel(label)
            Text(unit ?? (mode == .percentage ? "%" : "px")).foregroundStyle(.secondary)
        }
    }

    private func apply() {
        let base = baseSize
        let w: Int, h: Int
        if mode == .percentage {
            w = Int((Double(base.width) * horizontal / 100).rounded())
            h = Int((Double(base.height) * vertical / 100).rounded())
        } else {
            w = Int(horizontal.rounded())
            h = Int(vertical.rounded())
        }
        let target = PixelSize(width: max(1, min(w, AppaintCore.Document.maxDimension)), height: max(1, min(h, AppaintCore.Document.maxDimension)))
        if target != base { model.editor.resizeImage(to: target) }
        let sh = max(-89, min(89, skewH)), sv = max(-89, min(89, skewV))
        if sh != 0 || sv != 0 { model.editor.skew(horizontal: sh, vertical: sv) }
        dismiss()
    }
}

/// Paint's Image Properties dialog (canvas size and file attributes).
struct ImagePropertiesDialog: View {
    @ObservedObject var model: EditorModel
    @Environment(\.dismiss) private var dismiss

    enum Units: String, CaseIterable {
        case inches = "Inches"
        case centimeters = "Centimeters"
        case pixels = "Pixels"
    }
    static let dpi = 96.0

    @State private var units: Units = .pixels
    @State private var width: Double = 0
    @State private var height: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Image properties").font(.title3.weight(.semibold))
            GroupBox("File attributes") {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    GridRow {
                        Text("Last saved:").foregroundStyle(.secondary)
                        Text(model.lastSaved.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Not available")
                    }
                    GridRow {
                        Text("Size on disk:").foregroundStyle(.secondary)
                        Text(model.fileSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "Not available")
                    }
                    GridRow {
                        Text("Resolution:").foregroundStyle(.secondary)
                        Text("\(Int(Self.dpi)) DPI")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            GroupBox("Units") {
                Picker("Units", selection: $units) {
                    ForEach(Units.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .horizontalRadioGroupLayout()
                .onChange(of: units) { old, new in
                    width = convert(width, from: old, to: new)
                    height = convert(height, from: old, to: new)
                }
                .padding(4)
            }
            HStack(spacing: 16) {
                field("Width", $width)
                field("Height", $height)
            }
            HStack {
                Button("Default") {
                    let d = SettingsKeys.defaultCanvasSize
                    width = convert(Double(d.width), from: .pixels, to: units)
                    height = convert(Double(d.height), from: .pixels, to: units)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("OK") { apply() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
        .onAppear {
            width = Double(model.document.size.width)
            height = Double(model.document.size.height)
        }
    }

    private func field(_ label: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            TextField(label, value: value, format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 90)
                .accessibilityLabel(label)
        }
    }

    func convert(_ v: Double, from: Units, to: Units) -> Double {
        let px: Double
        switch from {
        case .pixels: px = v
        case .inches: px = v * Self.dpi
        case .centimeters: px = v / 2.54 * Self.dpi
        }
        switch to {
        case .pixels: return px.rounded()
        case .inches: return (px / Self.dpi * 100).rounded() / 100
        case .centimeters: return (px / Self.dpi * 2.54 * 100).rounded() / 100
        }
    }

    private func apply() {
        let w = Int(convert(width, from: units, to: .pixels)), h = Int(convert(height, from: units, to: .pixels))
        let size = PixelSize(width: max(1, min(w, AppaintCore.Document.maxDimension)), height: max(1, min(h, AppaintCore.Document.maxDimension)))
        model.editor.resizeCanvas(to: size)
        dismiss()
    }
}

/// Edit colors: a hue/saturation field, a brightness slider, and RGB, HSV and hex entry.
struct EditColorsDialog: View {
    @ObservedObject var model: EditorModel
    @Environment(\.dismiss) private var dismiss
    @State private var hsv = HSV(h: 0, s: 0, v: 0)
    @State private var hex = ""
    @State private var original = RGBA8.black

    private var color: RGBA8 { hsv.rgb }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit colors").font(.title3.weight(.semibold))
            HStack(alignment: .top, spacing: 14) {
                HueSaturationField(hsv: $hsv)
                    .frame(width: 220, height: 180)
                    .accessibilityLabel("Hue and saturation")
                    .accessibilityValue("Hue \(Int(hsv.h)) degrees, saturation \(Int(hsv.s * 100)) percent")
                BrightnessSlider(hsv: $hsv)
                    .frame(width: 18, height: 180)
                    .accessibilityLabel("Brightness")
                    .accessibilityValue("\(Int(hsv.v * 100)) percent")
                VStack(spacing: 0) {
                    Rectangle().fill(Color(cgColor: color.cgColor))
                    Rectangle().fill(Color(cgColor: original.cgColor))
                }
                .frame(width: 54, height: 90)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                .accessibilityLabel("New color above, current color below")
            }
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    channel("Red", Int(color.r)) { setRGB(r: $0) }
                    channel("Green", Int(color.g)) { setRGB(g: $0) }
                    channel("Blue", Int(color.b)) { setRGB(b: $0) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    channel("Hue", Int(hsv.h.rounded()), max: 359) { hsv.h = Double($0) }
                    channel("Saturation", Int((hsv.s * 100).rounded()), max: 100) { hsv.s = Double($0) / 100 }
                    channel("Value", Int((hsv.v * 100).rounded()), max: 100) { hsv.v = Double($0) / 100 }
                }
            }
            HStack {
                Text("Hex")
                TextField("#RRGGBB", text: $hex)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .onSubmit { if let c = RGBA8(hexString: hex) { hsv = HSV(c) } }
                    .accessibilityLabel("Hex color")
                Spacer()
                Button("Add to custom colors") { model.addCustomColor(color) }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("OK") {
                    if let c = RGBA8(hexString: hex), c != color { hsv = HSV(c) }
                    model.pickColor(color, secondary: model.editColorsTarget == .secondary)
                    model.addCustomColor(color)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            original = model.editColorsTarget == .primary ? model.settings.primary : model.settings.secondary
            hsv = HSV(original)
            hex = original.hexString
        }
        .onChange(of: hsv) { _, _ in hex = color.hexString }
    }

    private func setRGB(r: Int? = nil, g: Int? = nil, b: Int? = nil) {
        var c = color
        if let r { c.r = UInt8(clamping: r) }
        if let g { c.g = UInt8(clamping: g) }
        if let b { c.b = UInt8(clamping: b) }
        hsv = HSV(c)
    }

    private func channel(_ label: String, _ value: Int, max: Int = 255, set: @escaping (Int) -> Void) -> some View {
        HStack {
            Text(label).frame(width: 72, alignment: .leading)
            TextField(label, value: Binding(get: { value }, set: { set(Swift.max(0, Swift.min(max, $0))) }), format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
                .accessibilityLabel(label)
        }
    }
}

/// Hue across, saturation down (full brightness), like Paint's color field.
struct HueSaturationField: View {
    @Binding var hsv: HSV

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Image(nsImage: Self.field).resizable()
                Circle()
                    .strokeBorder(Color.white, lineWidth: 2)
                    .background(Circle().strokeBorder(Color.black, lineWidth: 1).padding(-1))
                    .frame(width: 12, height: 12)
                    .position(x: hsv.h / 360 * geo.size.width, y: (1 - hsv.s) * geo.size.height)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { g in
                    hsv.h = max(0, min(359.9, Double(g.location.x / geo.size.width) * 360))
                    hsv.s = max(0, min(1, 1 - Double(g.location.y / geo.size.height)))
                    if hsv.v < 0.05 { hsv.v = 1 }
                })
        }
    }

    static let field: NSImage = {
        let w = 360, h = 100
        let b = Bitmap(width: w, height: h)
        for y in 0..<h {
            for x in 0..<w {
                b.setPixel(x, y, HSV(h: Double(x), s: 1 - Double(y) / Double(h - 1), v: 1).rgb.premultiplied)
            }
        }
        return NSImage(cgImage: b.makeImage(), size: NSSize(width: w, height: h))
    }()
}

struct BrightnessSlider: View {
    @Binding var hsv: HSV

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [Color(cgColor: HSV(h: hsv.h, s: hsv.s, v: 1).rgb.cgColor), .black], startPoint: .top, endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
                Triangle()
                    .fill(Color.primary)
                    .frame(width: 8, height: 8)
                    .offset(x: geo.size.width / 2 + 2, y: (1 - hsv.v) * geo.size.height - 4)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in hsv.v = max(0, min(1, 1 - Double(g.location.y / geo.size.height))) })
        }
    }

    struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.midY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                p.closeSubpath()
            }
        }
    }
}
