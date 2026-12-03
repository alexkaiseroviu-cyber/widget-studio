import Foundation

/// Parses values entered in the editor for data-driven widget elements.
public enum WidgetElementValue {
    /// Accepts normalized values (0...1) or percentages (0...100), with an optional % suffix.
    public static func progress(_ content: String) -> Double {
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "%", with: "")
        guard let raw = Double(cleaned), raw.isFinite else { return 0 }
        let normalized = raw > 1 ? raw / 100 : raw
        return min(max(normalized, 0), 1)
    }

    /// Countdown content is an ISO-8601 timestamp. Invalid or empty values return nil.
    public static func countdownDate(_ content: String) -> Date? {
        let cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: cleaned)
    }

    public static func countdownContent(for date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
