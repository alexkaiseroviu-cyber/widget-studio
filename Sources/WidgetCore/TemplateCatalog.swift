import Foundation

public struct WidgetTemplate: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let family: WidgetFamily
    public let document: WidgetDesignDocument

    public init(id: String, title: String, subtitle: String, family: WidgetFamily, document: WidgetDesignDocument) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.family = family
        self.document = document
    }

    /// Produces an independent editable copy with fresh document, element, group, and asset IDs.
    public func makeDesign(named name: String? = nil) -> WidgetDesignDocument {
        var copy = document
        let elementMap = Dictionary(uniqueKeysWithValues: copy.elements.map { ($0.id, UUID()) })
        let groupMap = Dictionary(uniqueKeysWithValues: copy.groups.map { ($0.id, UUID()) })
        let assetMap = Dictionary(uniqueKeysWithValues: copy.assets.map { ($0.id, UUID()) })
        copy.id = UUID()
        copy.name = name ?? title
        copy.updatedAt = .now
        copy.elements = copy.elements.map { element in
            var item = element
            item.id = elementMap[element.id]!
            item.groupID = element.groupID.flatMap { groupMap[$0] }
            item.assetID = element.assetID.flatMap { assetMap[$0] }
            return item
        }
        copy.groups = copy.groups.map { group in
            DesignGroup(id: groupMap[group.id]!, name: group.name,
                        elementIDs: group.elementIDs.compactMap { elementMap[$0] })
        }
        copy.assets = copy.assets.map { asset in
            AssetReference(id: assetMap[asset.id]!, fileName: asset.fileName,
                           mimeType: asset.mimeType, byteCount: asset.byteCount)
        }
        copy.savedStyles = copy.savedStyles.map { SavedStyle(name: $0.name, style: $0.style) }
        return copy
    }
}

public enum TemplateCatalog {
    public static let all: [WidgetTemplate] = [
        makeSmallFocus(), makeMediumAgenda(), makeLargeDashboard(), makeExtraLargeDashboard(),
        makeInlineStatus(), makeCircularProgress(), makeRectangularStatus()
    ]

    public static func templates(for family: WidgetFamily) -> [WidgetTemplate] {
        all.filter { $0.family == family }
    }

    /// Returns validation issues keyed by template identifier; an empty result means
    /// every built-in template is safe to offer as a starting design.
    public static var validationIssues: [String: [DesignValidationIssue]] {
        Dictionary(uniqueKeysWithValues: all.compactMap { template in
            let issues = DesignValidator.validate(template.document)
            return issues.isEmpty ? nil : (template.id, issues)
        })
    }

    private static func makeSmallFocus() -> WidgetTemplate {
        let title = DesignElement(kind: .text, frame: .init(x: 0.10, y: 0.14, width: 0.80, height: 0.22), content: "FOCUS", style: .init(foregroundHex: "#A5B4FC", fontSize: 12, fontWeight: "bold", fontDesign: "rounded"))
        let value = DesignElement(kind: .text, frame: .init(x: 0.10, y: 0.38, width: 0.80, height: 0.38), content: "82%", style: .init(foregroundHex: "#FFFFFF", fontSize: 38, fontWeight: "bold", fontDesign: "rounded"))
        return template("focus-small", "Focus", "A compact focus score", .systemSmall, "#171A2B", [title, value])
    }

    private static func makeMediumAgenda() -> WidgetTemplate {
        let heading = DesignElement(kind: .text, frame: .init(x: 0.07, y: 0.10, width: 0.86, height: 0.20), content: "TODAY", style: .init(foregroundHex: "#A5B4FC", fontSize: 12, fontWeight: "bold"))
        let lines = ["09:00  Design review", "11:30  Build milestone", "14:00  QA and polish"].enumerated().map { index, text in
            DesignElement(kind: .text, frame: .init(x: 0.07, y: 0.34 + Double(index) * 0.19, width: 0.86, height: 0.15), content: text, style: .init(foregroundHex: "#FFFFFF", fontSize: 13, fontWeight: index == 0 ? "semibold" : "regular"))
        }
        return template("agenda-medium", "Daily Agenda", "A clean three-item schedule", .systemMedium, "#171A2B", [heading] + lines)
    }

    private static func makeLargeDashboard() -> WidgetTemplate {
        let items = [
            DesignElement(kind: .text, frame: .init(x: 0.08, y: 0.08, width: 0.84, height: 0.15), content: "WEEKLY OVERVIEW", style: .init(foregroundHex: "#A5B4FC", fontSize: 12, fontWeight: "bold")),
            DesignElement(kind: .text, frame: .init(x: 0.08, y: 0.27, width: 0.84, height: 0.22), content: "12 tasks completed", style: .init(foregroundHex: "#FFFFFF", fontSize: 24, fontWeight: "bold")),
            DesignElement(kind: .progress, frame: .init(x: 0.08, y: 0.55, width: 0.84, height: 0.08), content: "0.72", style: .init(fill: .solid(hex: "#8B7CFF"), cornerRadius: 12)),
            DesignElement(kind: .text, frame: .init(x: 0.08, y: 0.72, width: 0.84, height: 0.12), content: "72% of weekly goal", style: .init(foregroundHex: "#C7C9D3", fontSize: 13))
        ]
        return template("weekly-large", "Weekly Overview", "Progress and weekly activity", .systemLarge, "#171A2B", items)
    }

    private static func makeExtraLargeDashboard() -> WidgetTemplate {
        let elements = [
            DesignElement(kind: .text, frame: .init(x: 0.04, y: 0.08, width: 0.92, height: 0.13), content: "WORKSPACE OVERVIEW", style: .init(foregroundHex: "#A5B4FC", fontSize: 13, fontWeight: "bold")),
            DesignElement(kind: .text, frame: .init(x: 0.04, y: 0.28, width: 0.44, height: 0.22), content: "08:42", style: .init(foregroundHex: "#FFFFFF", fontSize: 34, fontWeight: "bold", fontDesign: "rounded")),
            DesignElement(kind: .text, frame: .init(x: 0.52, y: 0.28, width: 0.44, height: 0.22), content: "4 priorities", style: .init(foregroundHex: "#FFFFFF", fontSize: 24, fontWeight: "semibold")),
            DesignElement(kind: .text, frame: .init(x: 0.04, y: 0.66, width: 0.92, height: 0.16), content: "Plan deliberately. Make progress.", style: .init(foregroundHex: "#C7C9D3", fontSize: 16))
        ]
        return template("workspace-extra-large", "Workspace", "A wide productivity dashboard", .systemExtraLarge, "#171A2B", elements)
    }

    private static func makeInlineStatus() -> WidgetTemplate {
        let item = DesignElement(kind: .text, frame: .init(x: 0.02, y: 0.08, width: 0.96, height: 0.84), content: "● All systems operational", style: .init(foregroundHex: "#8FE3B0", fontSize: 14, fontWeight: "medium"))
        return template("status-inline", "Status", "A concise inline status", .accessoryInline, "#000000", [item])
    }

    private static func makeCircularProgress() -> WidgetTemplate {
        let item = DesignElement(kind: .gauge, frame: .init(x: 0.12, y: 0.12, width: 0.76, height: 0.76), content: "0.75", style: .init(fill: .solid(hex: "#8B7CFF"), foregroundHex: "#FFFFFF", fontSize: 20, fontWeight: "bold"))
        return template("progress-circular", "Progress Ring", "A compact circular progress view", .accessoryCircular, "#000000", [item])
    }

    private static func makeRectangularStatus() -> WidgetTemplate {
        let title = DesignElement(kind: .text, frame: .init(x: 0.06, y: 0.12, width: 0.88, height: 0.28), content: "NEXT EVENT", style: .init(foregroundHex: "#A5B4FC", fontSize: 11, fontWeight: "bold"))
        let value = DesignElement(kind: .text, frame: .init(x: 0.06, y: 0.48, width: 0.88, height: 0.36), content: "Project review · 10 min", style: .init(foregroundHex: "#FFFFFF", fontSize: 14, fontWeight: "semibold"))
        return template("event-rectangular", "Next Event", "A glanceable upcoming event", .accessoryRectangular, "#000000", [title, value])
    }

    private static func template(_ id: String, _ title: String, _ subtitle: String, _ family: WidgetFamily, _ background: String, _ elements: [DesignElement]) -> WidgetTemplate {
        let document = WidgetDesignDocument(name: title, family: family, background: .solid(hex: background), elements: elements)
        return WidgetTemplate(id: id, title: title, subtitle: subtitle, family: family, document: document)
    }
}
