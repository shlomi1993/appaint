import CoreGraphics
import Foundation

/// One raster layer. Blend mode is always normal.
public final class Layer: Identifiable {
    public let id: UUID
    public var name: String
    public var isVisible: Bool
    /// 0…1
    public var opacity: Double
    public let bitmap: Bitmap

    public init(id: UUID = UUID(), name: String, bitmap: Bitmap, isVisible: Bool = true, opacity: Double = 1) {
        self.id = id
        self.name = name
        self.bitmap = bitmap
        self.isVisible = isVisible
        self.opacity = opacity
    }

    /// A new layer with the same properties and a different bitmap (same id: it's the same layer
    /// after a canvas-wide operation).
    public func replacingBitmap(_ bitmap: Bitmap) -> Layer {
        Layer(id: id, name: name, bitmap: bitmap, isVisible: isVisible, opacity: opacity)
    }

    /// A deep copy with a new id.
    public func duplicate(named newName: String) -> Layer {
        Layer(name: newName, bitmap: bitmap.copy(), isVisible: isVisible, opacity: opacity)
    }
}

/// Pixels lifted off the canvas (moved selection, paste) that float above the active layer until
/// they are committed. `frame` is where they draw; when its size differs from the source they are
/// scaled.
public final class FloatingImage {
    public enum Origin: Equatable {
        /// Lifted from the active layer; the hole was cleared when lifted.
        case selection
        case paste
        case shape
        case text
    }

    public private(set) var source: Bitmap
    public var frame: PixelRect {
        didSet { if frame.size != oldValue.size { scaledCache = nil } }
    }
    public let origin: Origin
    private var scaledCache: Bitmap?

    public init(source: Bitmap, frame: PixelRect, origin: Origin) {
        self.source = source
        self.frame = frame
        self.origin = origin
    }

    public func replaceSource(_ bitmap: Bitmap, frame: PixelRect? = nil) {
        source = bitmap
        scaledCache = nil
        self.frame = frame ?? PixelRect(x: self.frame.x, y: self.frame.y, width: bitmap.width, height: bitmap.height)
    }

    /// The bitmap at `frame.size`.
    public var presented: Bitmap {
        if frame.width == source.width && frame.height == source.height { return source }
        if let c = scaledCache, c.width == frame.width, c.height == frame.height { return c }
        let scaled = ImageOps.resize(source, to: PixelSize(width: max(1, frame.width), height: max(1, frame.height)), smooth: false)
        scaledCache = scaled
        return scaled
    }
}

/// A layered raster document.
public final class Document {
    public private(set) var size: PixelSize
    public private(set) var layers: [Layer]
    public private(set) var activeLayerIndex: Int
    public var selection: Selection?
    public var floating: FloatingImage?

    public static let maxDimension = 30_000

    public init(size: PixelSize = .paintDefault, background: RGBA8 = .white) {
        self.size = size
        layers = [Layer(name: "Background", bitmap: Bitmap(size: size, color: background))]
        activeLayerIndex = 0
    }

    public init(image: CGImage) {
        let bitmap = Bitmap(image: image)
        size = bitmap.size
        layers = [Layer(name: "Background", bitmap: bitmap)]
        activeLayerIndex = 0
    }

    public init(size: PixelSize, layers: [Layer], activeLayerIndex: Int = 0) {
        precondition(!layers.isEmpty)
        self.size = size
        self.layers = layers
        self.activeLayerIndex = min(max(0, activeLayerIndex), layers.count - 1)
    }

    public var activeLayer: Layer { layers[activeLayerIndex] }
    public var bounds: PixelRect { size.bounds }

    public func layer(withID id: UUID) -> Layer? { layers.first { $0.id == id } }
    public func index(of layer: Layer) -> Int? { layers.firstIndex { $0 === layer } }

    public func setActiveLayer(_ index: Int) {
        activeLayerIndex = min(max(0, index), layers.count - 1)
    }

    /// State that structural history commands save and restore.
    public struct Snapshot {
        public let size: PixelSize
        public let layers: [Layer]
        public let activeLayerIndex: Int
    }

    public var snapshot: Snapshot { Snapshot(size: size, layers: layers, activeLayerIndex: activeLayerIndex) }

    public func restore(_ s: Snapshot) {
        size = s.size
        layers = s.layers
        activeLayerIndex = min(max(0, s.activeLayerIndex), s.layers.count - 1)
        if let sel = selection, sel.canvasSize != size { selection = nil }
    }

    /// Composites all visible layers (and the floating image, if any) into a new bitmap.
    public func flattened(includeFloating: Bool = true) -> Bitmap {
        let out = Bitmap(size: size)
        Compositor.composite(document: self, into: out, rect: bounds, includeFloating: includeFloating)
        return out
    }
}
