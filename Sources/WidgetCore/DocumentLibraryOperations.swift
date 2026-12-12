import Foundation

public enum DocumentLibraryOperations {
    /// Renames a design after trimming whitespace. Empty names are rejected.
    public static func rename(
        _ document: WidgetDesignDocument,
        to name: String,
        now: Date = .now
    ) -> WidgetDesignDocument? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != document.name else { return nil }
        var updated = document
        updated.name = trimmed
        updated.updatedAt = now
        return updated
    }

    /// Duplicates a design with fresh document/element/group/asset identifiers.
    /// When `assetStore` is provided, binary asset files are copied to the new filenames.
    public static func duplicate(
        _ document: WidgetDesignDocument,
        nameSuffix: String = " Copy",
        now: Date = .now,
        assetStore: AssetFileStore? = nil
    ) throws -> WidgetDesignDocument {
        var copy = document
        copy.id = UUID()
        copy.name = document.name + nameSuffix
        copy.updatedAt = now

        let assetMap = Dictionary(uniqueKeysWithValues: document.assets.map { ($0.id, UUID()) })
        let elementMap = Dictionary(uniqueKeysWithValues: document.elements.map { ($0.id, UUID()) })
        let groupMap = Dictionary(uniqueKeysWithValues: document.groups.map { ($0.id, UUID()) })

        copy.assets = try document.assets.map { asset in
            let newID = assetMap[asset.id] ?? UUID()
            if let assetStore {
                return try assetStore.duplicate(asset, to: newID)
            }
            let ext = URL(fileURLWithPath: asset.fileName).pathExtension
            var next = asset
            next.id = newID
            next.fileName = "\(newID.uuidString.lowercased()).\(ext.isEmpty ? "jpg" : ext)"
            return next
        }
        if let backgroundAsset = document.backgroundImageAssetID {
            copy.backgroundImageAssetID = assetMap[backgroundAsset]
        }
        copy.elements = document.elements.map { element in
            var next = element
            next.id = elementMap[element.id] ?? UUID()
            if let assetID = element.assetID {
                next.assetID = assetMap[assetID]
            }
            if let groupID = element.groupID {
                next.groupID = groupMap[groupID]
            }
            return next
        }
        copy.groups = document.groups.map { group in
            DesignGroup(
                id: groupMap[group.id] ?? UUID(),
                name: group.name,
                elementIDs: group.elementIDs.compactMap { elementMap[$0] }
            )
        }
        copy.savedStyles = document.savedStyles.map { style in
            SavedStyle(id: UUID(), name: style.name, style: style.style)
        }
        copy.schemaVersion = DesignDocumentSchema.normalizedVersion(for: copy)
        return copy
    }

    /// Deletes a saved style by id.
    public static func deleteSavedStyle(
        _ document: WidgetDesignDocument,
        styleID: UUID
    ) -> WidgetDesignDocument? {
        guard document.savedStyles.contains(where: { $0.id == styleID }) else { return nil }
        var updated = document
        updated.savedStyles.removeAll { $0.id == styleID }
        updated.updatedAt = .now
        return updated
    }

    /// Upserts a saved style by case-insensitive name.
    public static func upsertSavedStyle(
        _ document: WidgetDesignDocument,
        name: String,
        style: ElementStyle
    ) -> WidgetDesignDocument? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var updated = document
        if let index = updated.savedStyles.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            updated.savedStyles[index].style = style
            updated.savedStyles[index].name = trimmed
        } else {
            updated.savedStyles.append(SavedStyle(name: trimmed, style: style))
        }
        updated.updatedAt = .now
        return updated
    }
}
