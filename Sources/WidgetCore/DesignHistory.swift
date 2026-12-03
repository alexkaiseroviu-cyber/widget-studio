import Foundation

/// Value-semantic undo/redo history for a single design editing session.
public struct DesignHistory: Sendable {
    public let limit: Int
    public private(set) var undoStack: [WidgetDesignDocument] = []
    public private(set) var redoStack: [WidgetDesignDocument] = []

    public init(limit: Int = 60) {
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Captures the current state before a mutation. A new edit invalidates redo.
    public mutating func checkpoint(_ current: WidgetDesignDocument) {
        guard undoStack.last != current else { return }
        undoStack.append(current)
        trim(&undoStack)
        redoStack.removeAll(keepingCapacity: true)
    }

    @discardableResult
    public mutating func undo(current: WidgetDesignDocument) -> WidgetDesignDocument? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        trim(&redoStack)
        return previous
    }

    @discardableResult
    public mutating func redo(current: WidgetDesignDocument) -> WidgetDesignDocument? {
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
