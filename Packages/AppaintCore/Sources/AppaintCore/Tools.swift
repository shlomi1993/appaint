import CoreGraphics
import Foundation

/// Tools in Paint's toolbar.
public enum ToolKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case select, pencil, fill, text, eraser, colorPicker, magnifier, brush, shape

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .select: "Select"
        case .pencil: "Pencil"
        case .fill: "Fill"
        case .text: "Text"
        case .eraser: "Eraser"
        case .colorPicker: "Color picker"
        case .magnifier: "Magnifier"
        case .brush: "Brushes"
        case .shape: "Shapes"
        }
    }

    /// Single-key shortcut, as in Paint.
    public var shortcutKey: Character? {
        switch self {
        case .pencil: "p"
        case .eraser: "e"
        case .fill: "b"
        case .colorPicker: "i"
        case .text: "t"
        case .magnifier: "z"
        case .select: "s"
        default: nil
        }
    }

    /// Tools whose size the Size control and slider change.
    public var usesSize: Bool {
        switch self {
        case .pencil, .eraser, .brush, .shape: true
        default: false
        }
    }
}

public enum SelectionMode: String, CaseIterable, Codable, Sendable {
    case rectangle, freeform

    public var displayName: String {
        switch self {
        case .rectangle: "Rectangle"
        case .freeform: "Free-form"
        }
    }
}

/// Tool options shown in the toolbar.
public struct ToolSettings: Equatable, Sendable {
    public var primary: RGBA8 = .black
    public var secondary: RGBA8 = .white
    public var pencilSize: Double = 1
    public var brushSize: Double = 8
    public var eraserSize: Double = 8
    public var shapeSize: Double = 1
    public var brush: BrushKind = .brush
    public var shape: ShapeKind = .rectangle
    public var outline: OutlineStyle = .solid
    public var fill: FillStyle = .none
    public var selectionMode: SelectionMode = .rectangle
    public var transparentSelection = false
    public var textStyle = TextStyle()
    /// Pressure from tablets always applies; trackpad force only when enabled in Settings.
    public var trackpadPressure = false
    public var eraserStrength: Double = 1

    public init() {}

    /// Paint's size presets.
    public static let sizePresets: [Double] = [1, 3, 5, 8]
    /// The size slider range (Paint 2024: 1–248 px).
    public static let sizeRange: ClosedRange<Double> = 1...248

    public func size(for tool: ToolKind) -> Double {
        switch tool {
        case .pencil: pencilSize
        case .eraser: eraserSize
        case .shape: shapeSize
        default: brushSize
        }
    }

    public mutating func setSize(_ value: Double, for tool: ToolKind) {
        let v = min(ToolSettings.sizeRange.upperBound, max(ToolSettings.sizeRange.lowerBound, value.rounded()))
        switch tool {
        case .pencil: pencilSize = v
        case .eraser: eraserSize = v
        case .shape: shapeSize = v
        case .brush: brushSize = v
        default: break
        }
    }
}

public enum PointerButton: Sendable {
    case primary, secondary
}

/// A mouse, trackpad or tablet event in canvas coordinates.
public struct PointerEvent: Sendable {
    public var location: CGPoint
    public var button: PointerButton
    public var pressure: Double
    /// True for tablet (stylus) events, where pressure is meaningful.
    public var isTablet: Bool
    public var shift: Bool
    public var option: Bool
    public var command: Bool
    public var clickCount: Int

    public init(
        _ location: CGPoint, button: PointerButton = .primary, pressure: Double = 1, isTablet: Bool = false, shift: Bool = false,
        option: Bool = false, command: Bool = false, clickCount: Int = 1
    ) {
        self.location = location
        self.button = button
        self.pressure = pressure
        self.isTablet = isTablet
        self.shift = shift
        self.option = option
        self.command = command
        self.clickCount = clickCount
    }

    public var pixel: PixelPoint { PixelPoint(location) }
}

/// Handles drawn around an editable item.
public enum Handle: Hashable, CaseIterable, Sendable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
    case rotate
    case start, end

    /// Unit position on the box (0…1) for the eight resize handles.
    var unit: CGPoint? {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 0)
        case .top: CGPoint(x: 0.5, y: 0)
        case .topRight: CGPoint(x: 1, y: 0)
        case .right: CGPoint(x: 1, y: 0.5)
        case .bottomRight: CGPoint(x: 1, y: 1)
        case .bottom: CGPoint(x: 0.5, y: 1)
        case .bottomLeft: CGPoint(x: 0, y: 1)
        case .left: CGPoint(x: 0, y: 0.5)
        default: nil
        }
    }

    static let boxHandles: [Handle] = [.topLeft, .top, .topRight, .right, .bottomRight, .bottom, .bottomLeft, .left]

    /// The handle on the opposite side (resize anchor).
    var opposite: Handle {
        switch self {
        case .topLeft: .bottomRight
        case .top: .bottom
        case .topRight: .bottomLeft
        case .right: .left
        case .bottomRight: .topLeft
        case .bottom: .top
        case .bottomLeft: .topRight
        case .left: .right
        case .start: .end
        case .end: .start
        case .rotate: .rotate
        }
    }

    var movesX: Bool { self != .top && self != .bottom }
    var movesY: Bool { self != .left && self != .right }
}

/// A shape being drawn or edited (before it's committed to the layer).
public struct ShapeEdit: Equatable {
    public enum Phase: Equatable {
        case creating
        case editing
        /// Curve: the line is drawn; waiting for the first or second bend.
        case curveBend(Int)
        /// Polygon: vertices are being added.
        case polygon
    }

    public var spec: ShapeSpec
    public var phase: Phase
    /// Colors swapped when drawn with the secondary button.
    public var swapped: Bool
}

/// A text box being edited.
public struct TextEdit: Equatable {
    public var rect: CGRect
    public var text: String
}

/// What the editor tells its view about.
public enum EditorChange: Equatable {
    /// Pixels in this canvas rect changed (composite already updated).
    case pixels(PixelRect)
    /// Canvas size, layer list or layer properties changed (composite already updated).
    case structure
    /// Selection outline, handles, shape or text box changed.
    case overlay
    case settings
    case tool
}

public enum HistoryEvent {
    case pushed(HistoryCommand)
    case undone(HistoryCommand)
    case redone(HistoryCommand)
}

/// Zoom requested by a tool (magnifier).
public enum ZoomRequest: Equatable {
    case zoomIn(at: CGPoint)
    case zoomOut(at: CGPoint)
}
