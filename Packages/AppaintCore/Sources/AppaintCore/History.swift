import Foundation

/// An undoable operation. Commands are applied when created; `undo` then `redo` toggle them.
public protocol HistoryCommand: AnyObject {
    var name: String { get }
    /// Approximate memory held by the command, used to bound history.
    var byteCost: Int { get }
    /// Reverts the command. Returns the canvas rect that changed (nil = everything/structure).
    func undo(_ document: Document) -> PixelRect?
    func redo(_ document: Document) -> PixelRect?
}

/// Pixels of one rectangle of one layer. Undo and redo both swap the stored pixels with the
/// layer's, so applying then undoing restores the buffer byte for byte.
public final class PixelPatch: HistoryCommand {
    public let name: String
    public let layer: Layer
    public let rect: PixelRect
    private var stored: [UInt32]

    /// `before` must hold the layer's pixels of `rect` as they were before the edit.
    public init(name: String, layer: Layer, rect: PixelRect, before: [UInt32]) {
        self.name = name
        self.layer = layer
        self.rect = rect
        stored = before
    }

    /// Builds a patch by comparing the layer against a full-size backup of its previous state.
    public convenience init?(name: String, layer: Layer, rect: PixelRect, backup: Bitmap) {
        let r = rect.intersection(layer.bitmap.bounds)
        guard !r.isEmpty else { return nil }
        self.init(name: name, layer: layer, rect: r, before: backup.readPixels(r))
    }

    public var byteCost: Int { stored.count * 4 + 64 }

    public func undo(_ document: Document) -> PixelRect? {
        layer.bitmap.swapPixels(rect, with: &stored)
        return document.layers.contains { $0 === layer } ? rect : nil
    }

    public func redo(_ document: Document) -> PixelRect? { undo(document) }
}

/// Swaps whole document snapshots: layer list, canvas size and active layer. Layers are never
/// mutated in place after being replaced, so older pixel patches stay valid.
public final class SnapshotChange: HistoryCommand {
    public let name: String
    private let before: Document.Snapshot
    private let after: Document.Snapshot
    public let byteCost: Int

    public init(name: String, before: Document.Snapshot, after: Document.Snapshot) {
        self.name = name
        self.before = before
        self.after = after
        let afterIDs = Set(after.layers.map { ObjectIdentifier($0) })
        let beforeIDs = Set(before.layers.map { ObjectIdentifier($0) })
        let unique =
            before.layers.filter { !afterIDs.contains(ObjectIdentifier($0)) }
            + after.layers.filter { !beforeIDs.contains(ObjectIdentifier($0)) }
        byteCost = unique.reduce(256) { $0 + $1.bitmap.byteCount }
    }

    public func undo(_ document: Document) -> PixelRect? {
        document.restore(before)
        return nil
    }

    public func redo(_ document: Document) -> PixelRect? {
        document.restore(after)
        return nil
    }
}

/// Name, visibility and opacity of one layer.
public final class LayerPropertyChange: HistoryCommand {
    public struct Properties: Equatable {
        public var name: String
        public var isVisible: Bool
        public var opacity: Double

        public init(_ layer: Layer) {
            name = layer.name
            isVisible = layer.isVisible
            opacity = layer.opacity
        }

        public init(name: String, isVisible: Bool, opacity: Double) {
            self.name = name
            self.isVisible = isVisible
            self.opacity = opacity
        }

        func apply(to layer: Layer) {
            layer.name = name
            layer.isVisible = isVisible
            layer.opacity = opacity
        }
    }

    public let name: String
    public let layer: Layer
    private let before: Properties
    private let after: Properties
    public var byteCost: Int { 128 }

    public init(name: String, layer: Layer, before: Properties, after: Properties) {
        self.name = name
        self.layer = layer
        self.before = before
        self.after = after
    }

    public func undo(_ document: Document) -> PixelRect? {
        before.apply(to: layer)
        return nil
    }

    public func redo(_ document: Document) -> PixelRect? {
        after.apply(to: layer)
        return nil
    }
}

/// Several commands that undo and redo as one.
public final class CompositeCommand: HistoryCommand {
    public let name: String
    public let commands: [HistoryCommand]

    public init(name: String, commands: [HistoryCommand]) {
        self.name = name
        self.commands = commands
    }

    public var byteCost: Int { commands.reduce(0) { $0 + $1.byteCost } }

    public func undo(_ document: Document) -> PixelRect? {
        var rect: PixelRect? = .zero
        for c in commands.reversed() {
            let r = c.undo(document)
            rect = (rect == nil || r == nil) ? nil : rect!.union(r!)
        }
        return rect
    }

    public func redo(_ document: Document) -> PixelRect? {
        var rect: PixelRect? = .zero
        for c in commands {
            let r = c.redo(document)
            rect = (rect == nil || r == nil) ? nil : rect!.union(r!)
        }
        return rect
    }
}

/// Undo and redo stacks bounded by memory.
public final class History {
    public private(set) var undoStack: [HistoryCommand] = []
    public private(set) var redoStack: [HistoryCommand] = []
    /// Total bytes the history may hold; oldest commands are dropped first. Default 1 GiB.
    public var byteLimit: Int {
        didSet { trim() }
    }
    public private(set) var totalBytes = 0
    /// Number of commands dropped from the bottom of the undo stack so far.
    public private(set) var evictedCount = 0

    public init(byteLimit: Int = 1 << 30) {
        self.byteLimit = byteLimit
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var undoName: String? { undoStack.last?.name }
    public var redoName: String? { redoStack.last?.name }

    /// Records an already-applied command and clears the redo stack.
    public func push(_ command: HistoryCommand) {
        undoStack.append(command)
        totalBytes += command.byteCost
        for c in redoStack { totalBytes -= c.byteCost }
        redoStack.removeAll()
        trim()
    }

    @discardableResult
    public func undo(_ document: Document) -> (HistoryCommand, PixelRect?)? {
        guard let c = undoStack.popLast() else { return nil }
        let r = c.undo(document)
        redoStack.append(c)
        return (c, r)
    }

    @discardableResult
    public func redo(_ document: Document) -> (HistoryCommand, PixelRect?)? {
        guard let c = redoStack.popLast() else { return nil }
        let r = c.redo(document)
        undoStack.append(c)
        return (c, r)
    }

    public func removeAll() {
        undoStack.removeAll()
        redoStack.removeAll()
        totalBytes = 0
    }

    private func trim() {
        // Always keep the most recent command, even if it alone exceeds the limit.
        while totalBytes > byteLimit && undoStack.count > 1 {
            let c = undoStack.removeFirst()
            totalBytes -= c.byteCost
            evictedCount += 1
        }
    }
}
