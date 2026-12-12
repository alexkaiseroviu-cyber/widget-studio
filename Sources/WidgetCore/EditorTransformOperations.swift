import Foundation

public enum ResizeHandle: String, CaseIterable, Sendable {
    case topLeading, top, topTrailing
    case leading, trailing
    case bottomLeading, bottom, bottomTrailing
}

public enum EditorTransformOperations {
    /// Resizes selected unlocked elements from a common handle, optionally locking aspect ratio.
    public static func resizeElements(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        handle: ResizeHandle,
        deltaX: Double,
        deltaY: Double,
        snapIncrement: Double = 0.025,
        forceAspectLock: Bool? = nil
    ) -> [DesignElement]? {
        let ids = unlockedSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }

        var changed = false
        let updated = elements.map { element -> DesignElement in
            guard ids.contains(element.id) else { return element }
            let lockAspect = forceAspectLock ?? element.aspectRatioLocked
            let resized = resize(
                frame: element.frame,
                handle: handle,
                deltaX: deltaX,
                deltaY: deltaY,
                aspectRatio: lockAspect ? element.frame.aspectRatio : nil,
                snapIncrement: snapIncrement
            )
            guard resized != element.frame else { return element }
            changed = true
            var copy = element
            copy.frame = resized
            return copy
        }
        return changed ? updated : nil
    }

    /// Rotates selected unlocked elements by a relative delta in degrees.
    public static func rotateElements(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        deltaDegrees: Double,
        snapDegrees: Double = 15
    ) -> [DesignElement]? {
        let ids = unlockedSelection(selectedIDs, in: elements)
        guard !ids.isEmpty, deltaDegrees.isFinite else { return nil }

        var changed = false
        let updated = elements.map { element -> DesignElement in
            guard ids.contains(element.id) else { return element }
            let raw = element.rotationDegrees + deltaDegrees
            let snapped = snapDegrees > 0
                ? (raw / snapDegrees).rounded() * snapDegrees
                : raw
            let normalized = normalizedRotation(snapped)
            guard abs(normalized - element.rotationDegrees) > 0.0001 else { return element }
            changed = true
            var copy = element
            copy.rotationDegrees = normalized
            return copy
        }
        return changed ? updated : nil
    }

    public static func setLocked(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        isLocked: Bool
    ) -> [DesignElement]? {
        let ids = EditorDocumentOperations.sanitizeSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }
        var changed = false
        let updated = elements.map { element -> DesignElement in
            guard ids.contains(element.id), element.isLocked != isLocked else { return element }
            changed = true
            var copy = element
            copy.isLocked = isLocked
            return copy
        }
        return changed ? updated : nil
    }

    public static func setAspectRatioLocked(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        locked: Bool
    ) -> [DesignElement]? {
        let ids = unlockedSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }
        var changed = false
        let updated = elements.map { element -> DesignElement in
            guard ids.contains(element.id), element.aspectRatioLocked != locked else { return element }
            changed = true
            var copy = element
            copy.aspectRatioLocked = locked
            return copy
        }
        return changed ? updated : nil
    }

    public static func setVisibleFamilies(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        families: [WidgetFamily]?
    ) -> [DesignElement]? {
        let ids = EditorDocumentOperations.sanitizeSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }
        if let families, families.isEmpty { return nil }
        var changed = false
        let updated = elements.map { element -> DesignElement in
            guard ids.contains(element.id) else { return element }
            if element.visibleFamilies == families { return element }
            changed = true
            var copy = element
            copy.visibleFamilies = families
            return copy
        }
        return changed ? updated : nil
    }

    public static func renameElement(
        _ elements: [DesignElement],
        id: UUID,
        name: String?
    ) -> [DesignElement]? {
        guard let index = elements.firstIndex(where: { $0.id == id }) else { return nil }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = (trimmed?.isEmpty == false) ? trimmed : nil
        guard elements[index].name != normalized else { return nil }
        var updated = elements
        updated[index].name = normalized
        return updated
    }

    public static func elementsVisible(
        in document: WidgetDesignDocument,
        family: WidgetFamily
    ) -> [DesignElement] {
        document.elements.filter { $0.isVisible(in: family) }
    }

    public static func unlockedSelection(_ selectedIDs: Set<UUID>, in elements: [DesignElement]) -> Set<UUID> {
        Set(
            EditorDocumentOperations.sanitizeSelection(selectedIDs, in: elements)
                .filter { id in elements.first(where: { $0.id == id })?.isLocked != true }
        )
    }

    public static func resize(
        frame: NormalizedRect,
        handle: ResizeHandle,
        deltaX: Double,
        deltaY: Double,
        aspectRatio: Double?,
        snapIncrement: Double,
        minimumSize: Double = 0.05
    ) -> NormalizedRect {
        var width = frame.width
        var height = frame.height

        switch handle {
        case .trailing, .topTrailing, .bottomTrailing:
            width = frame.width + deltaX
        case .leading, .topLeading, .bottomLeading:
            width = frame.width - deltaX
        case .top, .bottom:
            break
        }

        switch handle {
        case .bottom, .bottomLeading, .bottomTrailing:
            height = frame.height + deltaY
        case .top, .topLeading, .topTrailing:
            height = frame.height - deltaY
        case .leading, .trailing:
            break
        }

        width = max(snapped(width, increment: snapIncrement), minimumSize)
        height = max(snapped(height, increment: snapIncrement), minimumSize)

        // Clamp against the fixed opposite edge so growth cannot shift that edge.
        switch handle {
        case .trailing, .topTrailing, .bottomTrailing:
            width = min(width, max(1 - frame.x, minimumSize))
        case .leading, .topLeading, .bottomLeading:
            width = min(width, max(frame.maxX, minimumSize))
        case .top, .bottom:
            break
        }
        switch handle {
        case .bottom, .bottomLeading, .bottomTrailing:
            height = min(height, max(1 - frame.y, minimumSize))
        case .top, .topLeading, .topTrailing:
            height = min(height, max(frame.maxY, minimumSize))
        case .leading, .trailing:
            break
        }

        if let aspectRatio, aspectRatio > 0 {
            switch handle {
            case .leading, .trailing:
                height = width / aspectRatio
            case .top, .bottom:
                width = height * aspectRatio
            case .topLeading, .topTrailing, .bottomLeading, .bottomTrailing:
                if abs(deltaX) >= abs(deltaY) {
                    height = width / aspectRatio
                } else {
                    width = height * aspectRatio
                }
            }

            let maxWidth: Double
            let maxHeight: Double
            switch handle {
            case .trailing, .topTrailing, .bottomTrailing:
                maxWidth = max(1 - frame.x, minimumSize)
            case .leading, .topLeading, .bottomLeading:
                maxWidth = max(frame.maxX, minimumSize)
            case .top, .bottom:
                maxWidth = 1
            }
            switch handle {
            case .bottom, .bottomLeading, .bottomTrailing:
                maxHeight = max(1 - frame.y, minimumSize)
            case .top, .topLeading, .topTrailing:
                maxHeight = max(frame.maxY, minimumSize)
            case .leading, .trailing:
                maxHeight = 1
            }

            if width > maxWidth || height > maxHeight {
                let scale = min(maxWidth / max(width, .leastNonzeroMagnitude),
                                maxHeight / max(height, .leastNonzeroMagnitude))
                width = max(width * scale, minimumSize)
                height = max(height * scale, minimumSize)
            }
        }

        let x: Double
        let y: Double
        switch handle {
        case .leading, .topLeading, .bottomLeading:
            x = frame.maxX - width
        default:
            x = frame.x
        }
        switch handle {
        case .top, .topLeading, .topTrailing:
            y = frame.maxY - height
        default:
            y = frame.y
        }

        return NormalizedRect(
            x: min(max(x, 0), 1 - width),
            y: min(max(y, 0), 1 - height),
            width: min(max(width, minimumSize), 1),
            height: min(max(height, minimumSize), 1)
        )
    }

    public static func guideTargets(
        for moving: [NormalizedRect],
        against others: [NormalizedRect],
        threshold: Double = 0.01
    ) -> (vertical: [Double], horizontal: [Double]) {
        guard !moving.isEmpty else { return ([], []) }
        let movingEdgesX = moving.flatMap { [$0.x, $0.midX, $0.maxX] }
        let movingEdgesY = moving.flatMap { [$0.y, $0.midY, $0.maxY] }
        var vertical: [Double] = []
        var horizontal: [Double] = []
        for other in others {
            for edge in [other.x, other.midX, other.maxX] {
                if movingEdgesX.contains(where: { abs($0 - edge) <= threshold }) {
                    vertical.append(edge)
                }
            }
            for edge in [other.y, other.midY, other.maxY] {
                if movingEdgesY.contains(where: { abs($0 - edge) <= threshold }) {
                    horizontal.append(edge)
                }
            }
        }
        return (Array(Set(vertical)).sorted(), Array(Set(horizontal)).sorted())
    }

    private static func snapped(_ value: Double, increment: Double) -> Double {
        let step = max(increment, 0.001)
        guard step.isFinite, value.isFinite else { return value }
        return (value / step).rounded() * step
    }

    private static func normalizedRotation(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value <= -180 { value += 360 }
        if value > 180 { value -= 360 }
        return value
    }
}
