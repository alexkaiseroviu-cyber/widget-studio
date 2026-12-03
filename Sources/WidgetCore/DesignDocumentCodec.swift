import Foundation

public enum DesignDocumentCodecError: Error, Equatable {
    case invalidDocument([DesignValidationIssue])
}

public enum DesignDocumentCodec {
    public static func encode(_ document: WidgetDesignDocument) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(document)
    }

    /// Encodes only documents that satisfy the current schema and integrity rules.
    public static func encodeValidated(_ document: WidgetDesignDocument) throws -> Data {
        let issues = DesignValidator.validate(document)
        guard issues.isEmpty else {
            throw DesignDocumentCodecError.invalidDocument(issues)
        }
        return try encode(document)
    }

    public static func decode(_ data: Data) throws -> WidgetDesignDocument {
        let decoder = JSONDecoder()
        return try decoder.decode(WidgetDesignDocument.self, from: data)
    }

    /// Decodes an interchange file and rejects structurally valid JSON with invalid design data.
    public static func decodeValidated(_ data: Data) throws -> WidgetDesignDocument {
        let document = try decode(data)
        let issues = DesignValidator.validate(document)
        guard issues.isEmpty else {
            throw DesignDocumentCodecError.invalidDocument(issues)
        }
        return document
    }
}
