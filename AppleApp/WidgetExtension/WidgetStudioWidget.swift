import SwiftUI
import Charts
import WidgetKit
import AppIntents
import UIKit
import WidgetCore

private struct WidgetStudioEntry: TimelineEntry {
    let date: Date
    let document: WidgetDesignDocument?
    let batteryLevel: Double?
    let designID: String?
}

private struct WidgetDesignEntity: AppEntity, Identifiable {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Widget Design")
    static let defaultQuery = WidgetDesignQuery()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

private struct WidgetDesignQuery: EntityQuery {
    func entities(for identifiers: [WidgetDesignEntity.ID]) async throws -> [WidgetDesignEntity] {
        loadDesigns().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [WidgetDesignEntity] { loadDesigns() }
    private func loadDesigns() -> [WidgetDesignEntity] {
        guard let defaults = UserDefaults(suiteName: WidgetPublication.appGroupIdentifier),
              let data = defaults.data(forKey: WidgetPublication.designLibraryDefaultsKey),
              let documents = try? JSONDecoder().decode([WidgetDesignDocument].self, from: data) else { return [] }
        return documents.map { WidgetDesignEntity(id: $0.id.uuidString, name: $0.name) }
    }
}

private struct WidgetDesignIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Widget Design"
    static let description = IntentDescription("Choose which saved WIDGET SYNTAX design this widget displays.")
    @Parameter(title: "Design") var design: WidgetDesignEntity?
}

private struct WidgetStudioProvider: AppIntentTimelineProvider {
    typealias Entry = WidgetStudioEntry
    typealias Intent = WidgetDesignIntent
    func placeholder(in context: Context) -> WidgetStudioEntry {
        WidgetStudioEntry(date: .now, document: WidgetDesignDocument(name: "Widget Syntax", elements: [
            DesignElement(kind: .text, frame: .init(x: 0.1, y: 0.12, width: 0.8, height: 0.3), content: "Your widget", style: ElementStyle(fontSize: 22, fontWeight: "bold"))
        ]), batteryLevel: nil, designID: nil)
    }
    func snapshot(for configuration: WidgetDesignIntent, in context: Context) async -> WidgetStudioEntry {
        loadEntry(designID: configuration.design?.id)
    }
    func timeline(for configuration: WidgetDesignIntent, in context: Context) async -> Timeline<WidgetStudioEntry> {
        Timeline(entries: [loadEntry(designID: configuration.design?.id)], policy: .after(Date.now.addingTimeInterval(15 * 60)))
    }
    private func loadEntry(designID: String?) -> WidgetStudioEntry {
        let defaults = UserDefaults(suiteName: WidgetPublication.appGroupIdentifier)
        let batteryLevel = defaults?.object(forKey: WidgetPublication.batteryLevelKey) as? Double
        let savedDesigns: [WidgetDesignDocument] = defaults?.data(forKey: WidgetPublication.designLibraryDefaultsKey)
            .flatMap { try? JSONDecoder().decode([WidgetDesignDocument].self, from: $0) } ?? []
        let selected = designID.flatMap { id in savedDesigns.first { $0.id.uuidString == id } }
        let published = defaults?.data(forKey: WidgetPublication.defaultsKey).flatMap { try? WidgetPublication.decodeValidated($0) }
        let document = selected.flatMap { (try? WidgetPublication.encodeValidated($0)) == nil ? nil : $0 } ?? published
        return WidgetStudioEntry(date: .now, document: document, batteryLevel: batteryLevel, designID: document?.id.uuidString)
    }
}
private struct WidgetStudioWidgetView: View {
    let entry: WidgetStudioEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let document = entry.document {
                designView(document)
                    .widgetURL(deepLinkURL(for: document))
            } else {
                emptyState
            }
        }
        .containerBackground(for: .widget) {
            if let document = entry.document {
                FillStyleRendering.documentBackground(
                    document,
                    image: FillStyleRendering.loadBackgroundImage(for: document)
                )
            } else {
                Color(red: 0.07, green: 0.08, blue: 0.11)
            }
        }
    }

    private var widgetCornerRadius: CGFloat {
        switch family {
        case .systemSmall, .systemMedium, .systemLarge:
            CGFloat(WidgetCore.WidgetFamily.systemSmall.previewCornerRadius)
        default:
            CGFloat(WidgetCore.WidgetFamily.systemExtraLarge.previewCornerRadius)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 7) {
            WidgetSyntaxWordmark()
            Text("Open the app and publish a design.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
    }

    @ViewBuilder private func designView(_ document: WidgetDesignDocument) -> some View {
        let family = mappedFamily
        GeometryReader { proxy in
            ZStack {
                FillStyleRendering.documentBackground(
                    document,
                    image: FillStyleRendering.loadBackgroundImage(for: document)
                )
                ForEach(EditorTransformOperations.elementsVisible(in: document, family: family)) { element in
                    elementView(element)
                        .frame(width: max(1, proxy.size.width * element.frame.width),
                               height: max(1, proxy.size.height * element.frame.height))
                        .clipped()
                        .rotationEffect(.degrees(element.rotationDegrees))
                        .shadow(color: Color(hex: element.style.shadowHex ?? "#000000").opacity(element.style.shadowHex == nil ? 0 : 0.7), radius: element.style.shadowRadius, x: element.style.shadowX, y: element.style.shadowY)
                        .position(x: proxy.size.width * (element.frame.x + element.frame.width / 2),
                                  y: proxy.size.height * (element.frame.y + element.frame.height / 2))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: widgetCornerRadius))
    }

    private var mappedFamily: WidgetCore.WidgetFamily {
        switch family {
        case .systemSmall: .systemSmall
        case .systemMedium: .systemMedium
        case .systemLarge: .systemLarge
        case .systemExtraLarge: .systemExtraLarge
        case .accessoryInline: .accessoryInline
        case .accessoryCircular: .accessoryCircular
        case .accessoryRectangular: .accessoryRectangular
        default: .systemSmall
        }
    }

    @ViewBuilder private func background(for fill: WidgetCore.FillStyle) -> some View {
        FillStyleRendering.backgroundView(fill)
    }

    private func shapeStyle(for fill: WidgetCore.FillStyle) -> AnyShapeStyle {
        FillStyleRendering.shapeStyle(fill)
    }

    @ViewBuilder private func elementView(_ element: DesignElement) -> some View {
        let foreground = Color(hex: element.style.foregroundHex ?? "#FFFFFF").opacity(element.style.opacity)
        switch element.kind {
        case .text:
            TypographyElementView.make(element, foreground: foreground)
        case .shape:
            RoundedRectangle(cornerRadius: element.style.cornerRadius).fill(element.style.fill.map { shapeStyle(for: $0) } ?? AnyShapeStyle(foreground))
                .overlay(RoundedRectangle(cornerRadius: element.style.cornerRadius).stroke(Color(hex: element.style.borderHex ?? "#FFFFFF").opacity(element.style.borderWidth > 0 ? 1 : 0), lineWidth: element.style.borderWidth))
        case .symbol:
            Image(systemName: element.content.isEmpty ? "star.fill" : element.content).resizable().scaledToFit().foregroundStyle(foreground)
        case .progress:
            ProgressView(value: WidgetElementValue.progress(element.content))
                .tint(foreground).progressViewStyle(.linear)
        case .gauge:
            ProgressView(value: WidgetElementValue.progress(element.content))
                .tint(foreground).progressViewStyle(.circular)
        case .battery:
            if let level = entry.batteryLevel, level >= 0, level <= 1 {
                Label("\(Int((level * 100).rounded()))%", systemImage: batterySymbol(for: level))
                    .foregroundStyle(foreground).font(.caption.monospacedDigit())
            } else {
                Label("Open app to update", systemImage: "battery.0percent")
                    .foregroundStyle(foreground).font(.caption2)
            }
        case .countdown:
            if let target = WidgetElementValue.countdownDate(element.content) {
                Text(target, style: .timer).foregroundStyle(foreground).font(.caption.monospacedDigit())
            } else {
                Text("Set countdown date").foregroundStyle(foreground).font(.caption)
            }
        case .clock:
            Text(Date.now, style: .time).font(.system(size: min(max(element.style.fontSize, 12), 40), weight: .bold, design: .rounded)).foregroundStyle(foreground)
        case .date:
            Text(Date.now, style: .date).font(.caption).foregroundStyle(foreground)
        case .divider:
            Rectangle().fill(foreground).frame(height: max(1, element.style.borderWidth))
        case .image:
            if let asset = entry.document?.assets.first(where: { $0.id == element.assetID }),
               let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier),
               AssetFileStore.isValidAssetReference(asset),
               let image = UIImage(contentsOfFile: container.appendingPathComponent("WidgetAssets", isDirectory: true).appendingPathComponent(asset.fileName).path) {
                Image(uiImage: image).resizable()
                    .aspectRatio(contentMode: element.imageContentMode == .fit ? .fit : .fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: imageAlignment(element.imageAlignment ?? .center))
                    .clipped().opacity(element.style.opacity)
                    .clipShape(RoundedRectangle(cornerRadius: element.style.cornerRadius))
            } else {
                Image(systemName: "photo").resizable().scaledToFit().foregroundStyle(foreground.opacity(0.7)).padding(8)
                    .clipShape(RoundedRectangle(cornerRadius: element.style.cornerRadius))
            }
        case .chart:
            let values = WidgetChartData.values(from: element.content)
            if values.isEmpty {
                Text("No chart data").font(.caption2).foregroundStyle(foreground)
            } else {
                Chart {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                        if WidgetChartData.type(from: element.content) == .line {
                            LineMark(x: .value("Point", index + 1), y: .value("Value", value))
                                .interpolationMethod(.catmullRom).foregroundStyle(foreground)
                        } else {
                            BarMark(x: .value("Point", index + 1), y: .value("Value", value)).foregroundStyle(foreground)
                        }
                    }
                }
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: true))
                .padding(4)
            }
        }
    }

    private func batterySymbol(for level: Double) -> String {
        switch level {
        case ..<0.125: "battery.0percent"
        case ..<0.375: "battery.25percent"
        case ..<0.625: "battery.50percent"
        case ..<0.875: "battery.75percent"
        default: "battery.100percent"
        }
    }

    private func imageAlignment(_ value: ImageAlignment) -> Alignment {
        switch value {
        case .topLeading: .topLeading
        case .top: .top
        case .topTrailing: .topTrailing
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        case .bottomLeading: .bottomLeading
        case .bottom: .bottom
        case .bottomTrailing: .bottomTrailing
        }
    }

    private func textAlignment(_ value: String?) -> TextAlignment {
        switch value {
        case "center": .center
        case "trailing": .trailing
        default: .leading
        }
    }

    private func fontWeight(_ value: String) -> Font.Weight {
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

    private func fontDesign(_ value: String) -> Font.Design {
        switch value.lowercased() {
        case "rounded": .rounded
        case "serif": .serif
        case "monospaced": .monospaced
        default: .default
        }
    }

    private func gradientStart(_ degrees: Double) -> UnitPoint {
        let radians = degrees * .pi / 180
        return UnitPoint(x: 0.5 - cos(radians) / 2, y: 0.5 - sin(radians) / 2)
    }

    private func gradientEnd(_ degrees: Double) -> UnitPoint {
        let radians = degrees * .pi / 180
        return UnitPoint(x: 0.5 + cos(radians) / 2, y: 0.5 + sin(radians) / 2)
    }

    private func deepLinkURL(for document: WidgetDesignDocument) -> URL? {
        WidgetPublication.deepLinkURL(for: document.id)
    }
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x111318
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255, opacity: 1)
    }
}

@main
struct WidgetStudioWidget: Widget {
    let kind = "WidgetStudioWidget"

    init() {
        WidgetSyntaxFont.register()
    }

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WidgetDesignIntent.self, provider: WidgetStudioProvider()) { entry in
            WidgetStudioWidgetView(entry: entry)
        }
        .configurationDisplayName("Widget Syntax")
        .description("Displays your latest published Widget Syntax design.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
