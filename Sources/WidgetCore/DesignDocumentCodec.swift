import Foundation

public enum DesignDocumentCodec {
    public static func encode(_ document: WidgetDesignDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(document)
    }

    public static func decode(_ data: Data) throws -> WidgetDesignDocument {
        let decoder = JSONDecoder()
        return try decoder.decode(WidgetDesignDocument.self, from: data)
    }
}
