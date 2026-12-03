import Foundation

public struct NormalizedRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public enum WidgetFamily: String, Codable, CaseIterable, Sendable {
    case systemSmall, systemMedium, systemLarge, systemExtraLarge
    case accessoryInline, accessoryCircular, accessoryRectangular

    /// Approximate editor-canvas aspect ratio; actual WidgetKit dimensions vary by device.
    public var previewAspectRatio: Double {
        switch self {
        case .systemSmall, .accessoryCircular: 1
        case .systemMedium, .accessoryRectangular: 1.9
        case .systemLarge, .systemExtraLarge: 0.95
        case .accessoryInline: 3.2
        }
    }

    /// Corner radius used by the editor preview and the WidgetKit renderer.
    public var previewCornerRadius: Double {
        switch self {
        case .systemSmall, .systemMedium, .systemLarge: 20
        case .systemExtraLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular: 12
        }
    }

    public var displayName: String {
        switch self {
        case .systemSmall: "Small"
        case .systemMedium: "Medium"
        case .systemLarge: "Large"
        case .systemExtraLarge: "Extra Large"
        case .accessoryInline: "Lock Screen Inline"
        case .accessoryCircular: "Lock Screen Circular"
        case .accessoryRectangular: "Lock Screen Rectangular"
        }
    }
}

public enum ElementKind: String, Codable, CaseIterable, Sendable {
    case text, image, shape, symbol, progress, gauge, battery, countdown
    case clock, date, divider, chart
}

public enum ImageContentMode: String, Codable, CaseIterable, Sendable {
    case fill, fit
}

public enum ImageAlignment: String, Codable, CaseIterable, Sendable, Identifiable {
    case topLeading, top, topTrailing
    case leading, center, trailing
    case bottomLeading, bottom, bottomTrailing

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .topLeading: "Top left"
        case .top: "Top"
        case .topTrailing: "Top right"
        case .leading: "Left"
        case .center: "Center"
        case .trailing: "Right"
        case .bottomLeading: "Bottom left"
        case .bottom: "Bottom"
        case .bottomTrailing: "Bottom right"
        }
    }
}

public enum FillStyle: Codable, Hashable, Sendable {
    case solid(hex: String)
    case linearGradient(stops: [GradientStop], angleDegrees: Double)
}

public struct GradientStop: Codable, Hashable, Sendable {
    public var location: Double
    public var hex: String
    public init(location: Double, hex: String) { self.location = location; self.hex = hex }
}

public struct ElementStyle: Codable, Hashable, Sendable {
    public var fill: FillStyle?
    public var foregroundHex: String?
    public var borderHex: String?
    public var borderWidth: Double
    public var cornerRadius: Double
    public var opacity: Double
    public var shadowHex: String?
    public var shadowRadius: Double
    public var shadowX: Double
    public var shadowY: Double
    public var fontSize: Double
    public var fontWeight: String
    public var fontDesign: String

    /// Font size shared by the editor preview and WidgetKit renderer.
    public var resolvedFontSize: Double { min(max(fontSize, 8), 48) }

    public init(fill: FillStyle? = nil, foregroundHex: String? = "#FFFFFF", borderHex: String? = nil,
                borderWidth: Double = 0, cornerRadius: Double = 0, opacity: Double = 1,
                shadowHex: String? = nil, shadowRadius: Double = 0, shadowX: Double = 0,
                shadowY: Double = 0, fontSize: Double = 16, fontWeight: String = "regular",
                fontDesign: String = "default") {
        self.fill = fill; self.foregroundHex = foregroundHex; self.borderHex = borderHex
        self.borderWidth = borderWidth; self.cornerRadius = cornerRadius; self.opacity = opacity
        self.shadowHex = shadowHex; self.shadowRadius = shadowRadius; self.shadowX = shadowX
        self.shadowY = shadowY; self.fontSize = fontSize; self.fontWeight = fontWeight
        self.fontDesign = fontDesign
    }
}

public struct DesignElement: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var kind: ElementKind
    public var frame: NormalizedRect
    public var content: String
    public var style: ElementStyle
    public var assetID: UUID?
    public var imageContentMode: ImageContentMode?
    public var imageAlignment: ImageAlignment?
    public var textAlignment: String?
    public var isVisible: Bool
    public var groupID: UUID?

    public init(id: UUID = UUID(), kind: ElementKind, frame: NormalizedRect,
                content: String = "", style: ElementStyle = .init(), assetID: UUID? = nil,
                imageContentMode: ImageContentMode? = nil, imageAlignment: ImageAlignment? = nil,
                textAlignment: String? = nil, isVisible: Bool = true, groupID: UUID? = nil) {
        self.id = id; self.kind = kind; self.frame = frame; self.content = content
        self.style = style; self.assetID = assetID; self.imageContentMode = imageContentMode
        self.imageAlignment = imageAlignment; self.textAlignment = textAlignment
        self.isVisible = isVisible; self.groupID = groupID
    }
}

public struct DesignGroup: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var elementIDs: [UUID]
    public init(id: UUID = UUID(), name: String, elementIDs: [UUID]) {
        self.id = id; self.name = name; self.elementIDs = elementIDs
    }
}

public struct AssetReference: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var fileName: String
    public var mimeType: String
    public var byteCount: Int
    public init(id: UUID = UUID(), fileName: String, mimeType: String, byteCount: Int) {
        self.id = id; self.fileName = fileName; self.mimeType = mimeType; self.byteCount = byteCount
    }
}

public struct SavedStyle: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var style: ElementStyle
    public init(id: UUID = UUID(), name: String, style: ElementStyle) {
        self.id = id; self.name = name; self.style = style
    }
}

public struct WidgetDesignDocument: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var schemaVersion: Int
    public var name: String
    public var family: WidgetFamily
    public var background: FillStyle
    public var elements: [DesignElement]
    public var groups: [DesignGroup]
    public var assets: [AssetReference]
    public var savedStyles: [SavedStyle]
    public var updatedAt: Date

    public init(id: UUID = UUID(), schemaVersion: Int = 1, name: String,
                family: WidgetFamily = .systemSmall, background: FillStyle = .solid(hex: "#111318"),
                elements: [DesignElement] = [], groups: [DesignGroup] = [],
                assets: [AssetReference] = [], savedStyles: [SavedStyle] = [], updatedAt: Date = .now) {
        self.id = id; self.schemaVersion = schemaVersion; self.name = name; self.family = family
        self.background = background; self.elements = elements; self.groups = groups
        self.assets = assets; self.savedStyles = savedStyles; self.updatedAt = updatedAt
    }
}
