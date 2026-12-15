import Foundation

/// Pure document mutations for the WIDGET SYNTAX editor.
/// Keeps grouping, clipboard, layer order, and movement testable outside SwiftUI.
public enum EditorDocumentOperations {
    /// Established duplication/paste offset in normalized canvas coordinates.
    public static let duplicationOffset: Double = 0.04

    // MARK: - Selection

    /// Drops stale IDs and returns an empty set for empty or invalid input.
    public static func sanitizeSelection(
        _ ids: Set<UUID>,
        in elements: [DesignElement]
    ) -> Set<UUID> {
        let valid = Set(elements.map(\.id))
        return ids.intersection(valid)
    }

    /// Expands a primary selection to its full group membership when appropriate.
    public static func selectionIDs(
        for id: UUID,
        in elements: [DesignElement],
        multiSelectionEnabled: Bool
    ) -> Set<UUID> {
        guard elements.contains(where: { $0.id == id }) else { return [] }
        if multiSelectionEnabled { return [id] }
        guard let groupID = elements.first(where: { $0.id == id })?.groupID else {
            return [id]
        }
        return Set(elements.filter { $0.groupID == groupID }.map(\.id))
    }

    /// Keeps selection valid after history restoration or destructive edits.
    public static func synchronizedSelection(
        selectedID: UUID?,
        selectedLayerIDs: Set<UUID>,
        multiSelectionEnabled: Bool,
        in elements: [DesignElement]
    ) -> (selectedID: UUID?, selectedLayerIDs: Set<UUID>, multiSelectionEnabled: Bool) {
        let validIDs = Set(elements.map(\.id))
        var layers = selectedLayerIDs.intersection(validIDs)
        var primary = selectedID.flatMap { validIDs.contains($0) ? $0 : nil }
        var multi = multiSelectionEnabled

        if primary == nil {
            primary = layers.first
        }
        if layers.isEmpty, let primary {
            layers = [primary]
        }
        if primary == nil, let first = layers.first {
            primary = first
        }
        if multi && layers.isEmpty {
            multi = false
        }
        return (primary, layers, multi)
    }

    // MARK: - Grouping

    /// Groups the selection, merging any already-grouped members so existing groups stay intact.
    public static func groupElements(
        _ document: WidgetDesignDocument,
        selectedIDs: Set<UUID>,
        groupID: UUID = UUID(),
        name: String = "Group"
    ) -> WidgetDesignDocument? {
        var ids = sanitizeSelection(selectedIDs, in: document.elements)
        guard ids.count >= 2 else { return nil }

        let previousGroupIDs = Set(
            document.elements.filter { ids.contains($0.id) }.compactMap(\.groupID)
        )
        ids.formUnion(document.elements.filter { element in
            guard let existing = element.groupID else { return false }
            return previousGroupIDs.contains(existing)
        }.map(\.id))

        var updated = document
        for index in updated.elements.indices {
            if let previous = updated.elements[index].groupID,
               previousGroupIDs.contains(previous) {
                updated.elements[index].groupID = nil
            }
        }
        updated.groups.removeAll { previousGroupIDs.contains($0.id) }

        for index in updated.elements.indices where ids.contains(updated.elements[index].id) {
            updated.elements[index].groupID = groupID
        }
        let orderedIDs = updated.elements.filter { ids.contains($0.id) }.map(\.id)
        updated.groups.append(DesignGroup(id: groupID, name: name, elementIDs: orderedIDs))
        return updated
    }

    /// Clears group metadata from every member of the selected groups.
    public static func ungroupElements(
        _ document: WidgetDesignDocument,
        selectedIDs: Set<UUID>
    ) -> WidgetDesignDocument? {
        let ids = sanitizeSelection(selectedIDs, in: document.elements)
        let groupIDs = Set(
            document.elements.filter { ids.contains($0.id) }.compactMap(\.groupID)
        )
        guard !groupIDs.isEmpty else { return nil }

        var updated = document
        for index in updated.elements.indices {
            if let groupID = updated.elements[index].groupID, groupIDs.contains(groupID) {
                updated.elements[index].groupID = nil
            }
        }
        updated.groups.removeAll { groupIDs.contains($0.id) }
        return updated
    }

    // MARK: - Clipboard / duplication

    public struct PasteResult: Equatable, Sendable {
        public var document: WidgetDesignDocument
        public var pastedIDs: [UUID]

        public init(document: WidgetDesignDocument, pastedIDs: [UUID]) {
            self.document = document
            self.pastedIDs = pastedIDs
        }
    }

    /// Pastes clipboard contents with fresh element/group IDs, shared asset refs, and offset frames.
    public static func pasteElements(
        _ document: WidgetDesignDocument,
        clipboard: [DesignElement],
        clipboardAssets: [AssetReference] = [],
        offset: Double = duplicationOffset,
        newElementIDs: [UUID]? = nil,
        newGroupIDs: [UUID: UUID]? = nil
    ) -> PasteResult? {
        guard !clipboard.isEmpty else { return nil }

        // Rematerialize groups from clipboard membership so relationships survive
        // even if the originals were ungrouped or deleted after copy.
        var clipboardGroupMembership: [UUID: [UUID]] = [:]
        for element in clipboard {
            guard let groupID = element.groupID else { continue }
            clipboardGroupMembership[groupID, default: []].append(element.id)
        }
        let groupsToRecreate = Set(
            clipboardGroupMembership.compactMap { groupID, memberIDs in
                memberIDs.count >= 2 ? groupID : nil
            }
        )

        var groupIDMap: [UUID: UUID] = newGroupIDs ?? [:]
        for groupID in groupsToRecreate where groupIDMap[groupID] == nil {
            groupIDMap[groupID] = UUID()
        }

        var idIterator = (newElementIDs ?? []).makeIterator()
        let copies: [DesignElement] = clipboard.map { source in
            var copy = source
            copy.id = idIterator.next() ?? UUID()
            if let sourceGroup = source.groupID, groupsToRecreate.contains(sourceGroup) {
                copy.groupID = groupIDMap[sourceGroup]
            } else {
                copy.groupID = nil
            }
            copy.frame.x = min(1 - copy.frame.width, max(0, copy.frame.x + offset))
            copy.frame.y = min(1 - copy.frame.height, max(0, copy.frame.y + offset))
            return copy
        }

        var updated = document
        updated.elements.append(contentsOf: copies)

        // Restore any clipboard assets that were removed after copy (for example when
        // the only remaining source element was deleted before paste).
        let existingAssetIDs = Set(updated.assets.map(\.id))
        let neededAssetIDs = Set(copies.compactMap(\.assetID))
        // Tolerate duplicate IDs from malformed clipboard/document asset lists.
        let assetsByID = Dictionary(
            clipboardAssets.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for assetID in neededAssetIDs where !existingAssetIDs.contains(assetID) {
            if let asset = assetsByID[assetID] {
                updated.assets.append(asset)
            }
        }

        let existingGroupNames = Dictionary(
            document.groups.map { ($0.id, $0.name) },
            uniquingKeysWith: { first, _ in first }
        )
        for (sourceGroupID, newGroupID) in groupIDMap {
            let memberIDs = copies.filter { $0.groupID == newGroupID }.map(\.id)
            guard !memberIDs.isEmpty else { continue }
            let name = existingGroupNames[sourceGroupID] ?? "Group"
            updated.groups.append(DesignGroup(id: newGroupID, name: name, elementIDs: memberIDs))
        }

        return PasteResult(document: updated, pastedIDs: copies.map(\.id))
    }

    public static func duplicateElements(
        _ document: WidgetDesignDocument,
        selectedIDs: Set<UUID>,
        offset: Double = duplicationOffset,
        newElementIDs: [UUID]? = nil,
        newGroupIDs: [UUID: UUID]? = nil
    ) -> PasteResult? {
        let ids = sanitizeSelection(selectedIDs, in: document.elements)
        guard !ids.isEmpty else { return nil }
        let clipboard = document.elements.filter { ids.contains($0.id) }
        let assetIDs = Set(clipboard.compactMap(\.assetID))
        let clipboardAssets = document.assets.filter { assetIDs.contains($0.id) }
        return pasteElements(
            document,
            clipboard: clipboard,
            clipboardAssets: clipboardAssets,
            offset: offset,
            newElementIDs: newElementIDs,
            newGroupIDs: newGroupIDs
        )
    }

    // MARK: - Layer order

    /// Moves the selection to the front or back while preserving relative order.
    public static func reorderElements(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        toFront: Bool
    ) -> [DesignElement]? {
        let ids = sanitizeSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }
        let selected = elements.filter { ids.contains($0.id) }
        let unselected = elements.filter { !ids.contains($0.id) }
        let reordered = toFront ? unselected + selected : selected + unselected
        guard reordered != elements else { return nil }
        return reordered
    }

    /// Moves the selection one step forward (+1) or backward (-1), preserving relative order.
    public static func moveElementsInStack(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        direction: Int
    ) -> [DesignElement]? {
        let ids = sanitizeSelection(selectedIDs, in: elements)
        guard !ids.isEmpty, direction != 0 else { return nil }
        var working = elements
        var changed = false

        if direction > 0 {
            var index = working.count - 1
            while index >= 0 {
                if ids.contains(working[index].id),
                   index + 1 < working.count,
                   !ids.contains(working[index + 1].id) {
                    working.swapAt(index, index + 1)
                    changed = true
                }
                index -= 1
            }
        } else {
            var index = 0
            while index < working.count {
                if ids.contains(working[index].id),
                   index - 1 >= 0,
                   !ids.contains(working[index - 1].id) {
                    working.swapAt(index, index - 1)
                    changed = true
                }
                index += 1
            }
        }

        return changed ? working : nil
    }

    // MARK: - Movement

    /// Translates selected unlocked frames by a delta, clamping the selection as a unit inside the canvas.
    public static func moveElements(
        _ elements: [DesignElement],
        selectedIDs: Set<UUID>,
        deltaX: Double,
        deltaY: Double,
        snapIncrement: Double = 0.025
    ) -> [DesignElement]? {
        let ids = EditorTransformOperations.unlockedSelection(selectedIDs, in: elements)
        guard !ids.isEmpty else { return nil }

        let starts = elements.filter { ids.contains($0.id) }.map(\.frame)
        guard !starts.isEmpty else { return nil }

        let minimumDX = -(starts.map(\.x).min() ?? 0)
        let maximumDX = 1 - (starts.map { $0.x + $0.width }.max() ?? 1)
        let minimumDY = -(starts.map(\.y).min() ?? 0)
        let maximumDY = 1 - (starts.map { $0.y + $0.height }.max() ?? 1)
        let clampedDX = min(max(deltaX, minimumDX), maximumDX)
        let clampedDY = min(max(deltaY, minimumDY), maximumDY)
        if clampedDX == 0, clampedDY == 0 { return nil }

        return elements.map { element in
            guard ids.contains(element.id) else { return element }
            var updated = element
            // Snap first, then re-clamp so rounding cannot push a frame past the canvas edge.
            let snappedX = snapped(element.frame.x + clampedDX, increment: snapIncrement)
            let snappedY = snapped(element.frame.y + clampedDY, increment: snapIncrement)
            updated.frame.x = min(max(snappedX, 0), 1 - updated.frame.width)
            updated.frame.y = min(max(snappedY, 0), 1 - updated.frame.height)
            return updated
        }
    }

    // MARK: - Deletion

    /// Removes selected elements, prunes empty groups, and drops unreferenced assets.
    public static func deleteElements(
        _ document: WidgetDesignDocument,
        selectedIDs: Set<UUID>
    ) -> WidgetDesignDocument? {
        let ids = sanitizeSelection(selectedIDs, in: document.elements)
        guard !ids.isEmpty else { return nil }

        var updated = document
        let removedAssetIDs = Set(updated.elements.filter { ids.contains($0.id) }.compactMap(\.assetID))
        updated.elements.removeAll { ids.contains($0.id) }
        let referencedAssetIDs = Set(updated.elements.compactMap(\.assetID))
        updated.assets.removeAll {
            removedAssetIDs.contains($0.id) && !referencedAssetIDs.contains($0.id)
        }
        for index in updated.groups.indices {
            updated.groups[index].elementIDs.removeAll { ids.contains($0) }
        }
        updated.groups.removeAll { $0.elementIDs.isEmpty }
        return updated
    }

    // MARK: - Helpers

    private static func snapped(_ value: Double, increment: Double) -> Double {
        guard increment > 0 else { return value }
        return (value / increment).rounded() * increment
    }
}
