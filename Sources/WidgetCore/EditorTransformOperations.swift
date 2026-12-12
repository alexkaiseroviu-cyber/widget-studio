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
        var x = frame.x
        var y = frame.y
        var width = frame.width
        var height = frame.height

        switch handle {
        case .trailing, .topTrailing, .bottomTrailing:
            width = frame.width + deltaX
        case .leading, .topLeading, .bottomLeading:
            width = frame.width - deltaX
            x = frame.x + deltaX
        case .top, .bottom:
            break
        }

        switch handle {
        case .bottom, .bottomLeading, .bottomTrailing:
            height = frame.height + deltaY
        case .top, .topLeading, .topTrailing:
            height = frame.height - deltaY
            y = frame.y + deltaY
        case .leading, .trailing:
            break
        }

        width = max(width, minimumSize)
        height = max(height, minimumSize)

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
            switch handle {
            case .topLeading:
                x = frame.maxX - width
                y = frame.maxY - height
            case .topTrailing:
                y = frame.maxY - height
            case .bottomLeading:
                x = frame.maxX - width
            case .top:
                y = frame.maxY - height
            case .leading:
                x = frame.maxX - width
            default:
                break
            }
        }

        width = min(max(snapped(width, increment: snapIncrement), minimumSize), 1)
        height = min(max(snapped(height, increment: snapIncrement), minimumSize), 1)
        x = min(max(snapped(x, increment: snapIncrement), 0), 1 - width)
        y = min(max(snapped(y, increment: snapIncrement), 0), 1 - height)
        if x + width > 1 { width = 1 - x }
        if y + height > 1 { height = 1 - y }
        return NormalizedRect(x: x, y: y, width: max(width, minimumSize), height: max(height, minimumSize))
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
        guard increment > 0 else { return value }
        return (value / increment).rounded() * increment
    }

    private static func normalizedRotation(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value <= -180 { value += 360 }
        if value > 180 { value -= 360 }
        return value
    }
}
