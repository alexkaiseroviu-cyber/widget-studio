import Foundation

/// Value-semantic undo/redo history for a single design editing session.
public struct DesignHistory: Sendable {
    public let limit: Int
    public private(set) var undoStack: [WidgetDesignDocument] = []
    public private(set) var redoStack: [WidgetDesignDocument] = []
    public private(set) var activeGroup: String?

    public init(limit: Int = 60) {
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Captures the current state before a mutation. A new edit invalidates redo.
    public mutating func checkpoint(_ current: WidgetDesignDocument) {
        guard activeGroup == nil else { return }
        appendCheckpoint(current)
    }

    /// Starts one undo transaction for a continuous control interaction.
    /// Repeated value changes inside the group do not add intermediate snapshots.
    public mutating func beginGrouping(_ key: String, current: WidgetDesignDocument) {
        guard !key.isEmpty else { return }
        if activeGroup == key { return }
        activeGroup = nil
        appendCheckpoint(current)
        activeGroup = key
    }

    /// Ends a grouped interaction so the next edit receives its own checkpoint.
    public mutating func endGrouping(_ key: String) {
        guard activeGroup == key else { return }
        activeGroup = nil
    }

    private mutating func appendCheckpoint(_ current: WidgetDesignDocument) {
        guard undoStack.last != current else { return }
        undoStack.append(current)
        trim(&undoStack)
        redoStack.removeAll(keepingCapacity: true)
    }

    @discardableResult
    public mutating func undo(current: WidgetDesignDocument) -> WidgetDesignDocument? {
        activeGroup = nil
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        trim(&redoStack)
        return previous
    }

    @discardableResult
    public mutating func redo(current: WidgetDesignDocument) -> WidgetDesignDocument? {
        activeGroup = nil
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        trim(&undoStack)
        return next
    }

    private func trim(_ stack: inout [WidgetDesignDocument]) {
        let excess = stack.count - limit
        if excess > 0 { stack.removeFirst(excess) }
    }
}
