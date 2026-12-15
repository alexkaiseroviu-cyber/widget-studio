import Foundation

public struct NormalizedRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public var aspectRatio: Double {
        guard height > 0 else { return 1 }
        return width / height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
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

public enum FillStyle: Hashable, Sendable {
    case solid(hex: String)
    case linearGradient(stops: [GradientStop], angleDegrees: Double)
    case radialGradient(stops: [GradientStop], centerX: Double, centerY: Double, startRadius: Double, endRadius: Double)
}

extension FillStyle: Codable {
    private enum CodingKeys: String, CodingKey {
        case solid, linearGradient, radialGradient
    }

    private struct SolidPayload: Codable {
        var hex: String
    }

    private struct LinearPayload: Codable {
        var stops: [GradientStop]
        var angleDegrees: Double
    }

    private struct RadialPayload: Codable {
        var stops: [GradientStop]
        var centerX: Double
        var centerY: Double
        var startRadius: Double
        var endRadius: Double
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let solid = try container.decodeIfPresent(SolidPayload.self, forKey: .solid) {
            self = .solid(hex: solid.hex)
            return
        }
        if let linear = try container.decodeIfPresent(LinearPayload.self, forKey: .linearGradient) {
            self = .linearGradient(stops: linear.stops, angleDegrees: linear.angleDegrees)
            return
        }
        if let radial = try container.decodeIfPresent(RadialPayload.self, forKey: .radialGradient) {
            self = .radialGradient(
                stops: radial.stops,
                centerX: radial.centerX,
                centerY: radial.centerY,
                startRadius: radial.startRadius,
                endRadius: radial.endRadius
            )
            return
        }
        // Unknown future fill kinds degrade to a solid so sync/import can continue.
        self = .solid(hex: "#111318")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .solid(let hex):
            try container.encode(SolidPayload(hex: hex), forKey: .solid)
        case .linearGradient(let stops, let angleDegrees):
            try container.encode(LinearPayload(stops: stops, angleDegrees: angleDegrees), forKey: .linearGradient)
        case .radialGradient(let stops, let centerX, let centerY, let startRadius, let endRadius):
            try container.encode(
                RadialPayload(
                    stops: stops,
                    centerX: centerX,
                    centerY: centerY,
                    startRadius: startRadius,
                    endRadius: endRadius
                ),
                forKey: .radialGradient
            )
        }
    }

    public var usesPhase2FillKind: Bool {
        if case .radialGradient = self { return true }
        return false
    }
}

public struct GradientStop: Codable, Hashable, Sendable {
    public var location: Double
    public var hex: String
    public init(location: Double, hex: String) { self.location = location; self.hex = hex }
}

public enum TextTransform: String, Codable, CaseIterable, Sendable {
    case none, uppercase, lowercase, capitalized
}

public enum TextTruncationMode: String, Codable, CaseIterable, Sendable {
    case head, middle, tail, clip
}

public enum TextVerticalAlignment: String, Codable, CaseIterable, Sendable {
    case top, center, bottom
}

public struct ElementStyle: Hashable, Sendable {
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
    public var lineHeightMultiple: Double
    public var letterSpacing: Double
    public var textTransform: TextTransform
    public var lineLimit: Int?
    public var minimumScaleFactor: Double
    public var truncationMode: TextTruncationMode
    public var verticalAlignment: TextVerticalAlignment
    public var usesDynamicType: Bool

    /// Font size shared by the editor preview and WidgetKit renderer.
    public var resolvedFontSize: Double { min(max(fontSize, 8), 48) }

    public init(
        fill: FillStyle? = nil,
        foregroundHex: String? = "#FFFFFF",
        borderHex: String? = nil,
        borderWidth: Double = 0,
        cornerRadius: Double = 0,
        opacity: Double = 1,
        shadowHex: String? = nil,
        shadowRadius: Double = 0,
        shadowX: Double = 0,
        shadowY: Double = 0,
        fontSize: Double = 16,
        fontWeight: String = "regular",
        fontDesign: String = "default",
        lineHeightMultiple: Double = 1.0,
        letterSpacing: Double = 0,
        textTransform: TextTransform = .none,
        lineLimit: Int? = 4,
        minimumScaleFactor: Double = 0.45,
        truncationMode: TextTruncationMode = .tail,
        verticalAlignment: TextVerticalAlignment = .center,
        usesDynamicType: Bool = false
    ) {
        self.fill = fill
        self.foregroundHex = foregroundHex
        self.borderHex = borderHex
        self.borderWidth = borderWidth
        self.cornerRadius = cornerRadius
        self.opacity = opacity
        self.shadowHex = shadowHex
        self.shadowRadius = shadowRadius
        self.shadowX = shadowX
        self.shadowY = shadowY
        self.fontSize = fontSize
        self.fontWeight = fontWeight
        self.fontDesign = fontDesign
        self.lineHeightMultiple = lineHeightMultiple
        self.letterSpacing = letterSpacing
        self.textTransform = textTransform
        self.lineLimit = lineLimit
        self.minimumScaleFactor = minimumScaleFactor
        self.truncationMode = truncationMode
        self.verticalAlignment = verticalAlignment
        self.usesDynamicType = usesDynamicType
    }
}

extension ElementStyle: Codable {
    enum CodingKeys: String, CodingKey {
        case fill, foregroundHex, borderHex, borderWidth, cornerRadius, opacity
        case shadowHex, shadowRadius, shadowX, shadowY, fontSize, fontWeight, fontDesign
        case lineHeightMultiple, letterSpacing, textTransform, lineLimit, minimumScaleFactor
        case truncationMode, verticalAlignment, usesDynamicType
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fill = try container.decodeIfPresent(FillStyle.self, forKey: .fill)
        foregroundHex = try container.decodeIfPresent(String.self, forKey: .foregroundHex)
        borderHex = try container.decodeIfPresent(String.self, forKey: .borderHex)
        borderWidth = try container.decodeIfPresent(Double.self, forKey: .borderWidth) ?? 0
        cornerRadius = try container.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 0
        opacity = try container.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        shadowHex = try container.decodeIfPresent(String.self, forKey: .shadowHex)
        shadowRadius = try container.decodeIfPresent(Double.self, forKey: .shadowRadius) ?? 0
        shadowX = try container.decodeIfPresent(Double.self, forKey: .shadowX) ?? 0
        shadowY = try container.decodeIfPresent(Double.self, forKey: .shadowY) ?? 0
        fontSize = try container.decodeIfPresent(Double.self, forKey: .fontSize) ?? 16
        fontWeight = try container.decodeIfPresent(String.self, forKey: .fontWeight) ?? "regular"
        fontDesign = try container.decodeIfPresent(String.self, forKey: .fontDesign) ?? "default"
        lineHeightMultiple = try container.decodeIfPresent(Double.self, forKey: .lineHeightMultiple) ?? 1
        letterSpacing = try container.decodeIfPresent(Double.self, forKey: .letterSpacing) ?? 0
        textTransform = try container.decodeIfPresent(TextTransform.self, forKey: .textTransform) ?? .none
        lineLimit = try container.decodeIfPresent(Int.self, forKey: .lineLimit)
        if !container.contains(.lineLimit) { lineLimit = 4 }
        minimumScaleFactor = try container.decodeIfPresent(Double.self, forKey: .minimumScaleFactor) ?? 0.45
        truncationMode = try container.decodeIfPresent(TextTruncationMode.self, forKey: .truncationMode) ?? .tail
        verticalAlignment = try container.decodeIfPresent(TextVerticalAlignment.self, forKey: .verticalAlignment) ?? .center
        usesDynamicType = try container.decodeIfPresent(Bool.self, forKey: .usesDynamicType) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(fill, forKey: .fill)
        try container.encodeIfPresent(foregroundHex, forKey: .foregroundHex)
        try container.encodeIfPresent(borderHex, forKey: .borderHex)
        try container.encode(borderWidth, forKey: .borderWidth)
        try container.encode(cornerRadius, forKey: .cornerRadius)
        try container.encode(opacity, forKey: .opacity)
        try container.encodeIfPresent(shadowHex, forKey: .shadowHex)
        try container.encode(shadowRadius, forKey: .shadowRadius)
        try container.encode(shadowX, forKey: .shadowX)
        try container.encode(shadowY, forKey: .shadowY)
        try container.encode(fontSize, forKey: .fontSize)
        try container.encode(fontWeight, forKey: .fontWeight)
        try container.encode(fontDesign, forKey: .fontDesign)
        try container.encode(lineHeightMultiple, forKey: .lineHeightMultiple)
        try container.encode(letterSpacing, forKey: .letterSpacing)
        try container.encode(textTransform, forKey: .textTransform)
        // Encode explicit null so unlimited text stays unlimited across save/reload.
        // Missing keys still default to 4 for legacy documents during decode.
        try container.encode(lineLimit, forKey: .lineLimit)
        try container.encode(minimumScaleFactor, forKey: .minimumScaleFactor)
        try container.encode(truncationMode, forKey: .truncationMode)
        try container.encode(verticalAlignment, forKey: .verticalAlignment)
        try container.encode(usesDynamicType, forKey: .usesDynamicType)
    }
}

public struct DesignElement: Identifiable, Hashable, Sendable {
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
    public var name: String?
    public var rotationDegrees: Double
    public var aspectRatioLocked: Bool
    public var isLocked: Bool
    /// `nil` means visible in every widget family.
    public var visibleFamilies: [WidgetFamily]?

    public init(
        id: UUID = UUID(),
        kind: ElementKind,
        frame: NormalizedRect,
        content: String = "",
        style: ElementStyle = .init(),
        assetID: UUID? = nil,
        imageContentMode: ImageContentMode? = nil,
        imageAlignment: ImageAlignment? = nil,
        textAlignment: String? = nil,
        isVisible: Bool = true,
        groupID: UUID? = nil,
        name: String? = nil,
        rotationDegrees: Double = 0,
        aspectRatioLocked: Bool = false,
        isLocked: Bool = false,
        visibleFamilies: [WidgetFamily]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.frame = frame
        self.content = content
        self.style = style
        self.assetID = assetID
        self.imageContentMode = imageContentMode
        self.imageAlignment = imageAlignment
        self.textAlignment = textAlignment
        self.isVisible = isVisible
        self.groupID = groupID
        self.name = name
        self.rotationDegrees = rotationDegrees
        self.aspectRatioLocked = aspectRatioLocked
        self.isLocked = isLocked
        self.visibleFamilies = visibleFamilies
    }

    public var displayName: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        if !content.isEmpty { return content }
        return kind.rawValue.capitalized
    }

    public func isVisible(in family: WidgetFamily) -> Bool {
        guard isVisible else { return false }
        guard let visibleFamilies else { return true }
        return visibleFamilies.contains(family)
    }
}

extension DesignElement: Codable {
    enum CodingKeys: String, CodingKey {
        case id, kind, frame, content, style, assetID, imageContentMode, imageAlignment
        case textAlignment, isVisible, groupID, name, rotationDegrees, aspectRatioLocked
        case isLocked, visibleFamilies
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        kind = try container.decode(ElementKind.self, forKey: .kind)
        frame = try container.decode(NormalizedRect.self, forKey: .frame)
        content = try container.decodeIfPresent(String.self, forKey: .content) ?? ""
        style = try container.decodeIfPresent(ElementStyle.self, forKey: .style) ?? .init()
        assetID = try container.decodeIfPresent(UUID.self, forKey: .assetID)
        imageContentMode = try container.decodeIfPresent(ImageContentMode.self, forKey: .imageContentMode)
        imageAlignment = try container.decodeIfPresent(ImageAlignment.self, forKey: .imageAlignment)
        textAlignment = try container.decodeIfPresent(String.self, forKey: .textAlignment)
        isVisible = try container.decodeIfPresent(Bool.self, forKey: .isVisible) ?? true
        groupID = try container.decodeIfPresent(UUID.self, forKey: .groupID)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        rotationDegrees = try container.decodeIfPresent(Double.self, forKey: .rotationDegrees) ?? 0
        aspectRatioLocked = try container.decodeIfPresent(Bool.self, forKey: .aspectRatioLocked) ?? false
        isLocked = try container.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        visibleFamilies = try container.decodeIfPresent([WidgetFamily].self, forKey: .visibleFamilies)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(kind, forKey: .kind)
        try container.encode(frame, forKey: .frame)
        try container.encode(content, forKey: .content)
        try container.encode(style, forKey: .style)
        try container.encodeIfPresent(assetID, forKey: .assetID)
        try container.encodeIfPresent(imageContentMode, forKey: .imageContentMode)
        try container.encodeIfPresent(imageAlignment, forKey: .imageAlignment)
        try container.encodeIfPresent(textAlignment, forKey: .textAlignment)
        try container.encode(isVisible, forKey: .isVisible)
        try container.encodeIfPresent(groupID, forKey: .groupID)
        try container.encodeIfPresent(name, forKey: .name)
        try container.encode(rotationDegrees, forKey: .rotationDegrees)
        try container.encode(aspectRatioLocked, forKey: .aspectRatioLocked)
        try container.encode(isLocked, forKey: .isLocked)
        try container.encodeIfPresent(visibleFamilies, forKey: .visibleFamilies)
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

public struct CanvasSettings: Hashable, Sendable {
    public var snapIncrement: Double
    public var showGrid: Bool
    public var snapToGuides: Bool

    public init(snapIncrement: Double = 0.025, showGrid: Bool = false, snapToGuides: Bool = true) {
        self.snapIncrement = snapIncrement
        self.showGrid = showGrid
        self.snapToGuides = snapToGuides
    }
}

extension CanvasSettings: Codable {
    enum CodingKeys: String, CodingKey {
        case snapIncrement, showGrid, snapToGuides
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        snapIncrement = try container.decodeIfPresent(Double.self, forKey: .snapIncrement) ?? 0.025
        showGrid = try container.decodeIfPresent(Bool.self, forKey: .showGrid) ?? false
        snapToGuides = try container.decodeIfPresent(Bool.self, forKey: .snapToGuides) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(snapIncrement, forKey: .snapIncrement)
        try container.encode(showGrid, forKey: .showGrid)
        try container.encode(snapToGuides, forKey: .snapToGuides)
    }
}

public enum DesignDocumentSchema {
    public static let current = 2

    public static func normalizedVersion(for document: WidgetDesignDocument) -> Int {
        if document.background.usesPhase2FillKind { return current }
        if document.elements.contains(where: { $0.style.fill?.usesPhase2FillKind == true }) {
            return current
        }
        if document.savedStyles.contains(where: { $0.style.fill?.usesPhase2FillKind == true }) {
            return current
        }
        return max(document.schemaVersion, 1)
    }
}

public struct WidgetDesignDocument: Identifiable, Hashable, Sendable {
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
    public var canvasSettings: CanvasSettings
    public var backgroundImageAssetID: UUID?
    public var backgroundImageContentMode: ImageContentMode?
    public var backgroundOverlayHex: String?
    public var backgroundOverlayOpacity: Double

    public init(
        id: UUID = UUID(),
        schemaVersion: Int = DesignDocumentSchema.current,
        name: String,
        family: WidgetFamily = .systemSmall,
        background: FillStyle = .solid(hex: "#111318"),
        elements: [DesignElement] = [],
        groups: [DesignGroup] = [],
        assets: [AssetReference] = [],
        savedStyles: [SavedStyle] = [],
        updatedAt: Date = .now,
        canvasSettings: CanvasSettings = .init(),
        backgroundImageAssetID: UUID? = nil,
        backgroundImageContentMode: ImageContentMode? = nil,
        backgroundOverlayHex: String? = nil,
        backgroundOverlayOpacity: Double = 0
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.name = name
        self.family = family
        self.background = background
        self.elements = elements
        self.groups = groups
        self.assets = assets
        self.savedStyles = savedStyles
        self.updatedAt = updatedAt
        self.canvasSettings = canvasSettings
        self.backgroundImageAssetID = backgroundImageAssetID
        self.backgroundImageContentMode = backgroundImageContentMode
        self.backgroundOverlayHex = backgroundOverlayHex
        self.backgroundOverlayOpacity = backgroundOverlayOpacity
    }
}

extension WidgetDesignDocument: Codable {
    enum CodingKeys: String, CodingKey {
        case id, schemaVersion, name, family, background, elements, groups, assets
        case savedStyles, updatedAt, canvasSettings, backgroundImageAssetID
        case backgroundImageContentMode, backgroundOverlayHex, backgroundOverlayOpacity
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        name = try container.decode(String.self, forKey: .name)
        family = try container.decodeIfPresent(WidgetFamily.self, forKey: .family) ?? .systemSmall
        background = try container.decodeIfPresent(FillStyle.self, forKey: .background) ?? .solid(hex: "#111318")
        elements = try container.decodeIfPresent([DesignElement].self, forKey: .elements) ?? []
        groups = try container.decodeIfPresent([DesignGroup].self, forKey: .groups) ?? []
        assets = try container.decodeIfPresent([AssetReference].self, forKey: .assets) ?? []
        savedStyles = try container.decodeIfPresent([SavedStyle].self, forKey: .savedStyles) ?? []
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
        canvasSettings = try container.decodeIfPresent(CanvasSettings.self, forKey: .canvasSettings) ?? .init()
        backgroundImageAssetID = try container.decodeIfPresent(UUID.self, forKey: .backgroundImageAssetID)
        backgroundImageContentMode = try container.decodeIfPresent(ImageContentMode.self, forKey: .backgroundImageContentMode)
        backgroundOverlayHex = try container.decodeIfPresent(String.self, forKey: .backgroundOverlayHex)
        backgroundOverlayOpacity = try container.decodeIfPresent(Double.self, forKey: .backgroundOverlayOpacity) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(name, forKey: .name)
        try container.encode(family, forKey: .family)
        try container.encode(background, forKey: .background)
        try container.encode(elements, forKey: .elements)
        try container.encode(groups, forKey: .groups)
        try container.encode(assets, forKey: .assets)
        try container.encode(savedStyles, forKey: .savedStyles)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(canvasSettings, forKey: .canvasSettings)
        try container.encodeIfPresent(backgroundImageAssetID, forKey: .backgroundImageAssetID)
        try container.encodeIfPresent(backgroundImageContentMode, forKey: .backgroundImageContentMode)
        try container.encodeIfPresent(backgroundOverlayHex, forKey: .backgroundOverlayHex)
        try container.encode(backgroundOverlayOpacity, forKey: .backgroundOverlayOpacity)
    }
}
