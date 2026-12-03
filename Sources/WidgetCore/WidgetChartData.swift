import Foundation

public enum WidgetChartType: String, Codable, CaseIterable, Sendable {
    case line
    case bar
}

public enum WidgetChartData {
    public static let maximumPointCount = 24

    public static func values(from content: String) -> [Double] {
        let components = content.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard components.count == 2 else { return [] }
        return components[1].split(separator: ",").prefix(maximumPointCount).compactMap { token in
            guard let value = Double(token.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else { return nil }
            return min(max(value, 0), 1_000_000)
        }
    }

    public static func type(from content: String) -> WidgetChartType {
        let raw = content.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return WidgetChartType(rawValue: raw) ?? .line
    }

    public static func valuesText(from content: String) -> String {
        values(from: content).map { value in
            value.rounded() == value ? String(Int(value)) : String(value)
        }.joined(separator: ", ")
    }

    public static func encode(type: WidgetChartType, valuesText: String) -> String {
        let values = valuesText.split(separator: ",").prefix(maximumPointCount).compactMap { token -> String? in
            guard let value = Double(token.trimmingCharacters(in: .whitespacesAndNewlines)), value.isFinite else { return nil }
            let safe = min(max(value, 0), 1_000_000)
            return safe.rounded() == safe ? String(Int(safe)) : String(safe)
        }
        return "\(type.rawValue)|\(values.joined(separator: ","))"
    }
}
