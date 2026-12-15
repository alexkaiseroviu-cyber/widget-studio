import Foundation

public enum AssetFileStoreError: Error, Equatable {
    case unsupportedMIMEType(String)
    case emptyData
    case fileTooLarge(Int)
    case invalidFileName
    case invalidAssetData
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
        let normalizedType: String
        let ext: String
        switch mimeType.lowercased() {
        case "image/jpeg", "image/jpg":
            ext = "jpg"
            normalizedType = "image/jpeg"
        case "image/png":
            ext = "png"
            normalizedType = "image/png"
        case "image/heic":
            ext = "heic"
            normalizedType = "image/heic"
        case "image/webp":
            ext = "webp"
            normalizedType = "image/webp"
        default:
            throw AssetFileStoreError.unsupportedMIMEType(mimeType)
        }
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let fileName = "\(id.uuidString.lowercased()).\(ext)"
        let destination = rootURL.appendingPathComponent(fileName, isDirectory: false)
        try data.write(to: destination, options: .atomic)
        return AssetReference(id: id, fileName: fileName, mimeType: normalizedType, byteCount: data.count)
    }

    public func data(for asset: AssetReference) throws -> Data {
        guard Self.isValidAssetReference(asset) else { throw AssetFileStoreError.invalidFileName }
        let data = try Data(contentsOf: rootURL.appendingPathComponent(asset.fileName, isDirectory: false))
        guard data.count <= Self.maximumAssetBytes else {
            throw AssetFileStoreError.fileTooLarge(data.count)
        }
        guard data.count == asset.byteCount else {
            throw AssetFileStoreError.invalidAssetData
        }
        return data
    }

    /// Copies bytes from an existing asset into a new managed filename for `newID`.
    @discardableResult
    public func duplicate(_ asset: AssetReference, to newID: UUID) throws -> AssetReference {
        let bytes = try data(for: asset)
        return try importData(bytes, mimeType: asset.mimeType, id: newID)
    }

    public func url(for asset: AssetReference) throws -> URL {
        guard Self.isValidAssetReference(asset) else { throw AssetFileStoreError.invalidFileName }
        return rootURL.appendingPathComponent(asset.fileName, isDirectory: false)
    }

    public func remove(_ asset: AssetReference) throws {
        guard Self.isValidAssetReference(asset) else { throw AssetFileStoreError.invalidFileName }
        let url = rootURL.appendingPathComponent(asset.fileName, isDirectory: false)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }

    /// Removes only old, unreferenced files created by this store. The caller must
    /// supply a complete reference snapshot; callers should fail closed if decoding fails.
    @discardableResult
    public func collectUnusedAssets(
        referencedFileNames: Set<String>,
        olderThan cutoff: Date
    ) throws -> Int {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: rootURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return 0 }

        let resolvedRoot = rootURL.standardizedFileURL.resolvingSymlinksInPath()
        let urls = try FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        var candidates: [LocalAssetFileCandidate] = []
        for url in urls {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey])
            guard values.isRegularFile == true,
                  values.isSymbolicLink != true,
                  url.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath() == resolvedRoot,
                  let modified = values.contentModificationDate else { continue }
            candidates.append(LocalAssetFileCandidate(fileName: url.lastPathComponent, lastModified: modified))
        }

        let selected = LocalAssetCleanupPolicy.candidates(
            files: candidates,
            referencedFileNames: referencedFileNames,
            olderThan: cutoff
        )
        for fileName in selected {
            let target = rootURL.appendingPathComponent(fileName, isDirectory: false)
            guard target.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath() == resolvedRoot else {
                continue
            }
            try FileManager.default.removeItem(at: target)
        }
        return selected.count
    }

    public static func isManagedAssetFileName(_ value: String) -> Bool {
        guard isSafeFileName(value) else { return false }
        let url = URL(fileURLWithPath: value)
        guard ["jpg", "png", "heic", "webp"].contains(url.pathExtension.lowercased()) else { return false }
        return UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil
    }

    /// Confirms that an asset reference uses this store's generated filename format
    /// and that its MIME type and declared byte count agree with the file extension.
    public static func isValidAssetReference(_ asset: AssetReference) -> Bool {
        guard isManagedAssetFileName(asset.fileName),
              asset.byteCount > 0,
              asset.byteCount <= maximumAssetBytes else { return false }

        let expectedMIMEType: String
        switch URL(fileURLWithPath: asset.fileName).pathExtension.lowercased() {
        case "jpg": expectedMIMEType = "image/jpeg"
        case "png": expectedMIMEType = "image/png"
        case "heic": expectedMIMEType = "image/heic"
        case "webp": expectedMIMEType = "image/webp"
        default: return false
        }
        let identifier = URL(fileURLWithPath: asset.fileName).deletingPathExtension().lastPathComponent
        return identifier == asset.id.uuidString.lowercased()
            && asset.mimeType.lowercased() == expectedMIMEType
    }

    public static func isSafeFileName(_ value: String) -> Bool {
        !value.isEmpty && value == URL(fileURLWithPath: value).lastPathComponent && !value.contains("..")
    }
}
