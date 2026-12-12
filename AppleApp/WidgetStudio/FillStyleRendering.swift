import SwiftUI
import UIKit
import WidgetCore

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x111318
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum FillStyleRendering {
    @ViewBuilder
    static func backgroundView(_ fill: FillStyle) -> some View {
        switch fill {
        case .solid(let hex):
            Color(hex: hex)
        case .linearGradient(let stops, let angle):
            LinearGradient(
                stops: gradientStops(stops),
                startPoint: gradientPoint(angle, start: true),
                endPoint: gradientPoint(angle, start: false)
            )
        case .radialGradient(let stops, let centerX, let centerY, let startRadius, let endRadius):
            RadialGradient(
                stops: gradientStops(stops),
                center: UnitPoint(x: centerX, y: centerY),
                startRadius: startRadius * 100,
                endRadius: max(endRadius, startRadius + 0.01) * 180
            )
        }
    }

    /// Composes fill, optional background image, and overlay for editor + widget parity.
    @ViewBuilder
    static func documentBackground(
        _ document: WidgetDesignDocument,
        image: UIImage?
    ) -> some View {
        ZStack {
            backgroundView(document.background)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(
                        contentMode: document.backgroundImageContentMode == .fit ? .fit : .fill
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            if let overlayHex = document.backgroundOverlayHex,
               document.backgroundOverlayOpacity > 0 {
                Color(hex: overlayHex)
                    .opacity(min(max(document.backgroundOverlayOpacity, 0), 1))
            }
        }
    }

    static func loadBackgroundImage(for document: WidgetDesignDocument) -> UIImage? {
        guard let assetID = document.backgroundImageAssetID,
              let asset = document.assets.first(where: { $0.id == assetID }),
              AssetFileStore.isValidAssetReference(asset),
              let container = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier
              ) else {
            return nil
        }
        let path = container
            .appendingPathComponent("WidgetAssets", isDirectory: true)
            .appendingPathComponent(asset.fileName)
            .path
        return UIImage(contentsOfFile: path)
    }

    static func shapeStyle(_ fill: FillStyle) -> AnyShapeStyle {
        switch fill {
        case .solid(let hex):
            return AnyShapeStyle(Color(hex: hex))
        case .linearGradient(let stops, let angle):
            return AnyShapeStyle(
                LinearGradient(
                    stops: gradientStops(stops),
                    startPoint: gradientPoint(angle, start: true),
                    endPoint: gradientPoint(angle, start: false)
                )
            )
        case .radialGradient(let stops, let centerX, let centerY, let startRadius, let endRadius):
            return AnyShapeStyle(
                RadialGradient(
                    stops: gradientStops(stops),
                    center: UnitPoint(x: centerX, y: centerY),
                    startRadius: startRadius * 100,
                    endRadius: max(endRadius, startRadius + 0.01) * 180
                )
            )
        }
    }

    static func representativeHex(_ fill: FillStyle, fallback: String = "#111318") -> String {
        switch fill {
        case .solid(let hex):
            return hex
        case .linearGradient(let stops, _), .radialGradient(let stops, _, _, _, _):
            return stops.first?.hex ?? fallback
        }
    }

    private static func gradientStops(_ stops: [GradientStop]) -> [Gradient.Stop] {
        let sorted = stops.sorted { $0.location < $1.location }
        if sorted.isEmpty {
            return [
                .init(color: Color(hex: "#111318"), location: 0),
                .init(color: Color(hex: "#111318"), location: 1)
            ]
        }
        return sorted.map { .init(color: Color(hex: $0.hex), location: $0.location) }
    }

    private static func gradientPoint(_ degrees: Double, start: Bool) -> UnitPoint {
        let radians = degrees * .pi / 180
        let dx = cos(radians) / 2
        let dy = sin(radians) / 2
        return start
            ? UnitPoint(x: 0.5 - dx, y: 0.5 - dy)
            : UnitPoint(x: 0.5 + dx, y: 0.5 + dy)
    }
}

enum TypographyViewRendering {
    static func attributedContent(_ element: DesignElement) -> String {
        TypographyRendering.transformedText(element.content, transform: element.style.textTransform)
    }

    static func font(for style: ElementStyle) -> Font {
        let size = style.resolvedFontSize
        let weight = fontWeight(style.fontWeight)
        let design = fontDesign(style.fontDesign)
        if style.usesDynamicType {
            return .system(size: size, weight: weight, design: design)
        }
        return .system(size: size, weight: weight, design: design)
    }

    static func fontWeight(_ value: String) -> Font.Weight {
        switch value.lowercased() {
        case "ultralight": .ultraLight
        case "thin": .thin
        case "light": .light
        case "medium": .medium
        case "semibold": .semibold
        case "bold": .bold
        case "heavy": .heavy
        case "black": .black
        default: .regular
        }
    }

    static func fontDesign(_ value: String) -> Font.Design {
        switch value.lowercased() {
        case "rounded": .rounded
        case "serif": .serif
        case "monospaced": .monospaced
        default: .default
        }
    }

    static func textAlignment(_ value: String?) -> TextAlignment {
        switch value {
        case "center": .center
        case "trailing": .trailing
        default: .leading
        }
    }

    static func frameAlignment(_ value: TextVerticalAlignment) -> Alignment {
        switch value {
        case .top: .top
        case .bottom: .bottom
        case .center: .center
        }
    }

    static func truncationMode(_ value: TextTruncationMode) -> Text.TruncationMode {
        switch value {
        case .head: .head
        case .middle: .middle
        case .tail: .tail
        case .clip: .tail
        }
    }
}
