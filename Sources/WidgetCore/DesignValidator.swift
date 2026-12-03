import Foundation

public enum DesignValidationIssue: Equatable, Sendable {
    case unsupportedSchema(Int)
    case duplicateElementID(UUID)
    case duplicateGroupID(UUID)
    case duplicateAssetID(UUID)
    case invalidAsset(UUID)
    case invalidFrame(UUID)
    case frameOutsideCanvas(UUID)
    case invalidOpacity(UUID)
    case invalidStyle(UUID)
    case invalidBackground
    case invalidSavedStyle(UUID)
    case missingAsset(UUID)
    case duplicateGroupMembership(UUID)
    case inconsistentGroupMembership(UUID)
}

public enum DesignValidator {
    public static func validate(_ document: WidgetDesignDocument) -> [DesignValidationIssue] {
        var issues: [DesignValidationIssue] = []
        if document.schemaVersion != 1 { issues.append(.unsupportedSchema(document.schemaVersion)) }
        if !isValid(fill: document.background) { issues.append(.invalidBackground) }
        for preset in document.savedStyles where !isValid(style: preset.style) {
            issues.append(.invalidSavedStyle(preset.id))
        }
        let elementIDs = document.elements.map(\.id)
        let elementSet = Set(elementIDs)
        var seenElements = Set<UUID>()
        for element in document.elements {
            if !seenElements.insert(element.id).inserted { issues.append(.duplicateElementID(element.id)) }
            let f = element.frame
            if ![f.x, f.y, f.width, f.height].allSatisfy(\.isFinite) || f.width <= 0 || f.height <= 0 {
                issues.append(.invalidFrame(element.id))
            } else if f.x < 0 || f.y < 0 || f.x + f.width > 1 || f.y + f.height > 1 {
                issues.append(.frameOutsideCanvas(element.id))
            }
            if !element.style.opacity.isFinite || !(0...1).contains(element.style.opacity) {
                issues.append(.invalidOpacity(element.id))
            }
            if !isValid(style: element.style)
                || (element.textAlignment.map { !["leading", "center", "trailing"].contains($0.lowercased()) } ?? false) {
                issues.append(.invalidStyle(element.id))
            }
            if let assetID = element.assetID, !document.assets.contains(where: { $0.id == assetID }) {
                issues.append(.missingAsset(element.id))
            }
        }
        var seenAssets = Set<UUID>()
        for asset in document.assets {
            if !seenAssets.insert(asset.id).inserted {
                issues.append(.duplicateAssetID(asset.id))
            }
            if !AssetFileStore.isValidAssetReference(asset) {
                issues.append(.invalidAsset(asset.id))
            }
        }
        var seenGroups = Set<UUID>()
        var membershipCount: [UUID: Int] = [:]
        for group in document.groups {
            if !seenGroups.insert(group.id).inserted { issues.append(.duplicateGroupID(group.id)) }
            for elementID in group.elementIDs {
                membershipCount[elementID, default: 0] += 1
                if !elementSet.contains(elementID) { issues.append(.inconsistentGroupMembership(elementID)); continue }
                if document.elements.first(where: { $0.id == elementID })?.groupID != group.id {
                    issues.append(.inconsistentGroupMembership(elementID))
                }
            }
        }
        for (id, count) in membershipCount where count > 1 { issues.append(.duplicateGroupMembership(id)) }
        for element in document.elements {
            if let groupID = element.groupID, !document.groups.contains(where: { $0.id == groupID && $0.elementIDs.contains(element.id) }) {
                issues.append(.inconsistentGroupMembership(element.id))
            }
        }
        return issues
    }

    private static func isValid(style: ElementStyle) -> Bool {
        guard style.borderWidth.isFinite, style.borderWidth >= 0,
              style.cornerRadius.isFinite, style.cornerRadius >= 0,
              style.shadowRadius.isFinite, style.shadowRadius >= 0,
              style.shadowX.isFinite, style.shadowY.isFinite,
              style.fontSize.isFinite, style.fontSize > 0 else { return false }
        if let color = style.foregroundHex, !isValid(hex: color) { return false }
        if let color = style.borderHex, !isValid(hex: color) { return false }
        if let color = style.shadowHex, !isValid(hex: color) { return false }
        let validWeights: Set<String> = ["ultralight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"]
        let validDesigns: Set<String> = ["default", "rounded", "serif", "monospaced"]
        guard validWeights.contains(style.fontWeight.lowercased()),
              validDesigns.contains(style.fontDesign.lowercased()) else { return false }
        if let fill = style.fill, !isValid(fill: fill) { return false }
        return true
    }

    private static func isValid(fill: FillStyle) -> Bool {
        switch fill {
        case .solid(let hex):
            return isValid(hex: hex)
        case .linearGradient(let stops, let angle):
            guard angle.isFinite, stops.count >= 2 else { return false }
            var previousLocation = -Double.infinity
            for stop in stops {
                guard stop.location.isFinite, (0...1).contains(stop.location),
                      stop.location >= previousLocation, isValid(hex: stop.hex) else { return false }
                previousLocation = stop.location
            }
            return true
        }
    }

    private static func isValid(hex: String) -> Bool {
        guard hex.count == 7, hex.first == "#" else { return false }
        return hex.dropFirst().allSatisfy { $0.isHexDigit }
    }
}
