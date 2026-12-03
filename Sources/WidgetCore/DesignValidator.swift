import Foundation

public enum DesignValidationIssue: Equatable, Sendable {
    case unsupportedSchema(Int)
    case duplicateElementID(UUID)
    case duplicateGroupID(UUID)
    case invalidFrame(UUID)
    case frameOutsideCanvas(UUID)
    case invalidOpacity(UUID)
    case missingAsset(UUID)
    case duplicateGroupMembership(UUID)
    case inconsistentGroupMembership(UUID)
}

public enum DesignValidator {
    public static func validate(_ document: WidgetDesignDocument) -> [DesignValidationIssue] {
        var issues: [DesignValidationIssue] = []
        if document.schemaVersion != 1 { issues.append(.unsupportedSchema(document.schemaVersion)) }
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
            if let assetID = element.assetID, !document.assets.contains(where: { $0.id == assetID }) {
                issues.append(.missingAsset(element.id))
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
}
