import AppKit
import AppaintCore
import SwiftUI
import UniformTypeIdentifiers
import Vision

extension EditorModel {
    /// File > Import to Canvas: pastes a picture file as a floating selection.
    func importToCanvas() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ImageFormat.allCases.map(\.utType)
        panel.allowsMultipleSelection = false
        panel.message = "Choose a picture to paste onto the canvas"
        guard let window = canvas?.window else { return }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let bitmap = try ImageCodec.decodeBitmap(try Data(contentsOf: url))
                self?.paste(bitmap)
            } catch {
                self?.showError("Couldn't import the picture", error)
            }
        }
    }

    /// File > Export: any format, with JPEG/HEIC quality; layers are flattened.
    func export() {
        editor.commitPending()
        let options = ExportOptions()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [options.format.utType]
        panel.canSelectHiddenExtension = true
        panel.isExtensionHidden = false
        let base = fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
        panel.nameFieldStringValue = base + "." + options.format.fileExtension
        let accessory = NSHostingView(
            rootView: ExportAccessory(options: options) { format in
                panel.allowedContentTypes = [format.utType]
                let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
                panel.nameFieldStringValue = name + "." + format.fileExtension
            })
        accessory.frame = NSRect(x: 0, y: 0, width: 420, height: 64)
        panel.accessoryView = accessory
        guard let window = canvas?.window else { return }
        let flat = document.flattened()
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let data = try ImageCodec.encode(flat, as: options.format, quality: options.quality)
                try data.write(to: url, options: .atomic)
            } catch {
                self?.showError("Couldn't export the picture", error)
            }
        }
    }

    /// File > Print: the flattened picture, scaled down to fit the page.
    func print() {
        editor.commitPending()
        let flat = document.flattened()
        let image = NSImage(cgImage: flat.makeImage(), size: NSSize(width: CGFloat(flat.width) * 72 / 96, height: CGFloat(flat.height) * 72 / 96))
        let view = NSImageView(frame: NSRect(origin: .zero, size: image.size))
        view.image = image
        view.imageScaling = .scaleProportionallyDown
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        let op = NSPrintOperation(view: view, printInfo: info)
        op.jobTitle = fileURL?.lastPathComponent ?? "Untitled"
        if let window = canvas?.window {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    /// Image > Remove background: lifts the subject of the active layer with Apple's Vision
    /// framework (VNGenerateForegroundInstanceMaskRequest, macOS 14) and clears the rest.
    func removeBackground() {
        editor.commitPending()
        let layer = document.activeLayer
        let source = layer.bitmap.copy()
        isRemovingBackground = true
        Task.detached(priority: .userInitiated) {
            let result = Result { try BackgroundRemoval.removeBackground(source) }
            await MainActor.run {
                self.isRemovingBackground = false
                switch result {
                case .success(let bitmap?):
                    if self.document.layers.contains(where: { $0 === layer }), let i = self.document.index(of: layer) {
                        self.editor.selectLayer(i)
                        self.editor.replaceActiveLayerPixels(bitmap, name: "Remove background")
                    }
                case .success(nil):
                    self.alert = AlertItem(title: "No subject found", message: "Appaint couldn't find a foreground subject to keep in this layer.")
                case .failure(let error):
                    self.showError("Couldn't remove the background", error)
                }
            }
        }
    }
}

enum BackgroundRemoval {
    /// Returns the bitmap with everything but the foreground subject made transparent, or nil if
    /// Vision finds no subject.
    static func removeBackground(_ bitmap: Bitmap) throws -> Bitmap? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: bitmap.makeImage(), options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
        let masked = try observation.generateMaskedImage(ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
        let ci = CIImage(cvPixelBuffer: masked)
        let context = CIContext(options: [.workingColorSpace: Bitmap.colorSpace])
        guard let cg = context.createCGImage(ci, from: ci.extent) else { return nil }
        let out = Bitmap(width: bitmap.width, height: bitmap.height)
        out.drawImage(cg, in: CGRect(x: 0, y: 0, width: bitmap.width, height: bitmap.height))
        return out
    }
}

final class ExportOptions: ObservableObject {
    @Published var format: ImageFormat = .png
    @Published var quality: Double = UserDefaults.standard.object(forKey: SettingsKeys.jpegQuality) as? Double ?? 0.9
}

struct ExportAccessory: View {
    @ObservedObject var options: ExportOptions
    let onFormatChange: (ImageFormat) -> Void

    var body: some View {
        HStack(spacing: 16) {
            Picker("Format:", selection: $options.format) {
                ForEach(ImageFormat.allCases) { Text($0.displayName).tag($0) }
            }
            .frame(width: 160)
            .onChange(of: options.format) { _, f in onFormatChange(f) }
            if options.format.supportsQuality {
                HStack {
                    Text("Quality:")
                    Slider(value: $options.quality, in: 0.1...1).frame(width: 120)
                    Text("\(Int(options.quality * 100))%").monospacedDigit().frame(width: 40, alignment: .leading)
                }
            } else if !options.format.supportsTransparency {
                Text("Transparent areas become white.").foregroundStyle(.secondary).font(.caption)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
