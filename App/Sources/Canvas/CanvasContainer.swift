import AppKit
import AppaintCore
import SwiftUI

/// Hosts the rulers, the scrolling canvas and the overlay.
final class CanvasContainerView: NSView {
    let scrollView = NSScrollView()
    let canvas: CanvasView
    let overlay = CanvasOverlayView()
    let hRuler = RulerView(orientation: .horizontal)
    let vRuler = RulerView(orientation: .vertical)
    weak var model: EditorModel?
    var showRulers = false {
        didSet { if showRulers != oldValue { needsLayout = true } }
    }
    private var didInitialFit = false

    init(model: EditorModel) {
        self.model = model
        canvas = CanvasView(model: model)
        super.init(frame: .zero)
        let clip = CenteringClipView()
        clip.drawsBackground = false
        scrollView.contentView = clip
        scrollView.documentView = canvas
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(white: 0.13, alpha: 1) : NSColor(red: 0.89, green: 0.91, blue: 0.94, alpha: 1)
        }
        scrollView.allowsMagnification = false
        scrollView.setAccessibilityLabel("Canvas area")
        addSubview(scrollView)
        addSubview(hRuler)
        addSubview(vRuler)
        addSubview(overlay)
        overlay.canvas = canvas
        overlay.model = model
        hRuler.canvas = canvas
        vRuler.canvas = canvas
        canvas.overlay = overlay
        canvas.horizontalRuler = hRuler
        canvas.verticalRuler = vRuler
        model.canvas = canvas
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func scrolled() {
        overlay.needsDisplay = true
        hRuler.needsDisplay = true
        vRuler.needsDisplay = true
    }

    override func layout() {
        super.layout()
        let t = showRulers ? RulerView.thickness : 0
        hRuler.isHidden = !showRulers
        vRuler.isHidden = !showRulers
        hRuler.frame = NSRect(x: t, y: bounds.height - t, width: bounds.width - t, height: t)
        vRuler.frame = NSRect(x: 0, y: 0, width: t, height: bounds.height - t)
        scrollView.frame = NSRect(x: t, y: 0, width: bounds.width - t, height: bounds.height - t)
        overlay.frame = scrollView.frame
        canvas.layoutTiles()
        if !didInitialFit, bounds.width > 100, bounds.height > 100 {
            didInitialFit = true
            // Open at 100%, or smaller if the picture doesn't fit (Paint's behavior).
            canvas.zoomToFit(maxZoom: 1)
            canvas.window?.makeFirstResponder(canvas)
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        canvas.layoutTiles()
    }
}

struct CanvasRepresentable: NSViewRepresentable {
    @ObservedObject var model: EditorModel

    func makeNSView(context: Context) -> CanvasContainerView {
        CanvasContainerView(model: model)
    }

    func updateNSView(_ view: CanvasContainerView, context: Context) {
        view.showRulers = model.showRulers
        view.overlay.needsDisplay = true
    }
}
