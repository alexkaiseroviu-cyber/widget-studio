import Foundation

public enum EditorAlignment: Sendable {
    case left, horizontalCenter, right, top, verticalCenter, bottom
}

public enum EditorDistributionAxis: Equatable, Sendable {
    case horizontal, vertical
}

/// Deterministic layout operations over normalized widget-canvas coordinates.
public enum EditorLayoutOperations {
    public static func align(
        _ elements: [DesignElement],
        ids: Set<UUID>,
        to alignment: EditorAlignment
    ) -> [DesignElement] {
        let selected = elements.filter { ids.contains($0.id) }
        guard selected.count >= 2 else { return elements }

        let target: Double
        switch alignment {
        case .left:
            target = selected.map(\.frame.x).min() ?? 0
        case .horizontalCenter:
            let left = selected.map(\.frame.x).min() ?? 0
            let right = selected.map { $0.frame.x + $0.frame.width }.max() ?? 1
            target = (left + right) / 2
        case .right:
            target = selected.map { $0.frame.x + $0.frame.width }.max() ?? 1
        case .top:
            target = selected.map(\.frame.y).min() ?? 0
        case .verticalCenter:
            let top = selected.map(\.frame.y).min() ?? 0
            let bottom = selected.map { $0.frame.y + $0.frame.height }.max() ?? 1
            target = (top + bottom) / 2
        case .bottom:
            target = selected.map { $0.frame.y + $0.frame.height }.max() ?? 1
        }

        return elements.map { element in
            guard ids.contains(element.id) else { return element }
            var updated = element
            switch alignment {
            case .left: updated.frame.x = target
            case .horizontalCenter: updated.frame.x = target - updated.frame.width / 2
            case .right: updated.frame.x = target - updated.frame.width
            case .top: updated.frame.y = target
            case .verticalCenter: updated.frame.y = target - updated.frame.height / 2
            case .bottom: updated.frame.y = target - updated.frame.height
            }
            updated.frame.x = min(max(updated.frame.x, 0), 1 - updated.frame.width)
            updated.frame.y = min(max(updated.frame.y, 0), 1 - updated.frame.height)
            return updated
        }
    }

    public static func distribute(
        _ elements: [DesignElement],
        ids: Set<UUID>,
        along axis: EditorDistributionAxis
    ) -> [DesignElement] {
        let selected = elements.filter { ids.contains($0.id) }
        guard selected.count >= 3 else { return elements }

        let ordered = selected.sorted {
            switch axis {
            case .horizontal: $0.frame.x < $1.frame.x
            case .vertical: $0.frame.y < $1.frame.y
            }
        }
        let first = ordered[0]
        let last = ordered[ordered.count - 1]
        let firstStart = axis == .horizontal ? first.frame.x : first.frame.y
        let lastEnd = axis == .horizontal
            ? last.frame.x + last.frame.width
            : last.frame.y + last.frame.height
        let totalSize = ordered.reduce(0.0) {
            $0 + (axis == .horizontal ? $1.frame.width : $1.frame.height)
        }
        let gap = (lastEnd - firstStart - totalSize) / Double(ordered.count - 1)
        guard gap >= 0 else { return elements }

        var updatedByID: [UUID: DesignElement] = [:]
        var cursor = firstStart
        for element in ordered {
            var updated = element
            switch axis {
            case .horizontal:
                updated.frame.x = cursor
                cursor += updated.frame.width + gap
            case .vertical:
                updated.frame.y = cursor
                cursor += updated.frame.height + gap
            }
            updatedByID[updated.id] = updated
        }
        return elements.map { updatedByID[$0.id] ?? $0 }
    }
}
