import Foundation

public enum AssetFileStoreError: Error, Equatable {
    case unsupportedMIMEType(String)
    case emptyData
    case fileTooLarge(Int)
    case invalidFileName
}

/// Stores widget image bytes in a directory shared by the app and WidgetKit extension.
/// The JSON document stores metadata only; binary data remains in files.
public struct AssetFileStore: Sendable {
    public static let maximumAssetBytes = 10 * 1024 * 1024
    private let rootURL: URL

    public init(rootURL: URL) { self.rootURL = rootURL }

    public func importData(_ data: Data, mimeType: String, id: UUID = UUID()) throws -> AssetReference {
        guard !data.isEmpty else { throw AssetFileStoreError.emptyData }
        guard data.count <= Self.maximumAssetBytes else { throw AssetFileStoreError.fileTooLarge(data.count) }
        let normalizedType = mimeType.lowercased()
        let ext: String
        switch normalizedType {
        case "image/jpeg", "image/jpg": ext = "jpg"
        case "image/png": ext = "png"
        case "image/heic": ext = "heic"
        case "image/webp": ext = "webp"
        default: throw AssetFileStoreError.unsupportedMIMEType(mimeType)
        }
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let fileName = "\(id.uuidString.lowercased()).\(ext)"
        let destination = rootURL.appendingPathComponent(fileName, isDirectory: false)
        try data.write(to: destination, options: .atomic)
        return AssetReference(id: id, fileName: fileName, mimeType: normalizedType, byteCount: data.count)
    }

    public func data(for asset: AssetReference) throws -> Data {
        guard Self.isSafeFileName(asset.fileName) else { throw AssetFileStoreError.invalidFileName }
        let data = try Data(contentsOf: rootURL.appendingPathComponent(asset.fileName, isDirectory: false))
        guard data.count == asset.byteCount, data.count <= Self.maximumAssetBytes else {
            throw AssetFileStoreError.fileTooLarge(data.count)
        }
        return data
    }

    public func url(for asset: AssetReference) throws -> URL {
        guard Self.isSafeFileName(asset.fileName) else { throw AssetFileStoreError.invalidFileName }
        return rootURL.appendingPathComponent(asset.fileName, isDirectory: false)
    }

    public func remove(_ asset: AssetReference) throws {
        guard Self.isSafeFileName(asset.fileName) else { throw AssetFileStoreError.invalidFileName }
        let url = rootURL.appendingPathComponent(asset.fileName, isDirectory: false)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    public static func isSafeFileName(_ value: String) -> Bool {
        !value.isEmpty && value == URL(fileURLWithPath: value).lastPathComponent && !value.contains("..")
    }
}
