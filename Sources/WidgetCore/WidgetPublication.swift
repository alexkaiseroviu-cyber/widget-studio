import Foundation

/// Stable contract shared by the iOS app and WidgetKit extension.
public enum WidgetPublication {
    public static let appGroupIdentifier = "group.com.example.widgetstudio"
    public static let defaultsKey = "widgetstudio.published-design.v1"
    public static let batteryLevelKey = "widgetstudio.device-battery-level.v1"
    public static let batteryUpdatedAtKey = "widgetstudio.device-battery-updated-at.v1"

    public static func encode(_ document: WidgetDesignDocument) throws -> Data {
        try DesignDocumentCodec.encode(document)
    }

    public static func decode(_ data: Data) throws -> WidgetDesignDocument {
        try DesignDocumentCodec.decode(data)
    }

    /// Publishes only documents that satisfy the shared design integrity rules.
    public static func encodeValidated(_ document: WidgetDesignDocument) throws -> Data {
        try DesignDocumentCodec.encodeValidated(document)
    }

    /// Loads only documents that satisfy the shared design integrity rules.
    public static func decodeValidated(_ data: Data) throws -> WidgetDesignDocument {
        try DesignDocumentCodec.decodeValidated(data)
    }
}
