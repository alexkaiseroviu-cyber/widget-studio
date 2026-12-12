import Foundation
import Supabase
import WidgetCore

enum CloudDesignRepositoryError: LocalizedError {
    case invalidLocalDesign(UUID)
    case invalidRemoteDesign(UUID)
    case assetStoreUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidLocalDesign(let id):
            "Design \(id.uuidString) failed validation and was not uploaded."
        case .invalidRemoteDesign(let id):
            "Cloud design \(id.uuidString) failed integrity checks and was ignored."
        case .assetStoreUnavailable:
            "The shared asset container is unavailable. " +
            "Cloud sync stopped to avoid saving designs without their image files."
        }
    }
}

/// Authenticated, owner-scoped persistence. Supabase RLS remains the authority
/// for row ownership; this client never receives a service-role credential.
struct CloudDesignRepository {
    private let client = SupabaseConfiguration.client

    func currentUserID() async throws -> UUID {
        try await client.auth.session.user.id
    }

    func signIn(email: String, password: String) async throws {
        try await client.auth.signIn(email: email, password: password)
    }

    func signUp(email: String, password: String) async throws {
        try await client.auth.signUp(email: email, password: password)
    }

    func signOut() async throws {
        try await client.auth.signOut()
    }

    func hasSession() async -> Bool {
        (try? await client.auth.session) != nil
    }

    func save(_ document: WidgetDesignDocument) async throws {
        let issues = DesignValidator.validate(document)
        guard issues.isEmpty else {
            throw CloudDesignRepositoryError.invalidLocalDesign(document.id)
        }
        let userID = try await currentUserID()
        let record = CloudDesignRecord(
            id: document.id,
            userID: userID,
            name: document.name,
            schemaVersion: document.schemaVersion,
            family: document.family.rawValue,
            document: document,
            isPublic: false,
            updatedAt: document.updatedAt
        )
        try await client.from("designs").upsert(record, onConflict: "id").execute()
    }

    func uploadAsset(_ asset: AssetReference, data: Data) async throws {
        guard AssetFileStore.isValidAssetReference(asset) else {
            throw AssetFileStoreError.invalidFileName
        }
        guard data.count <= AssetFileStore.maximumAssetBytes else {
            throw AssetFileStoreError.fileTooLarge(data.count)
        }
        guard data.count == asset.byteCount else {
            throw AssetFileStoreError.invalidAssetData
        }
        let userID = try await currentUserID()
        let path = "\(userID.uuidString)/\(asset.fileName)"
        try await client.storage.from("widget-assets").upload(
            path,
            data: data,
            options: FileOptions(contentType: asset.mimeType, upsert: true)
        )
        let metadata = CloudAssetRecord(
            id: asset.id,
            userID: userID,
            storagePath: path,
            mimeType: asset.mimeType,
            byteCount: asset.byteCount,
            createdAt: .now
        )
        try await client.from("assets").upsert(metadata, onConflict: "id").execute()
    }

    func deleteDesign(_ designID: UUID) async throws {
        try await client.from("designs")
            .delete()
            .eq("id", value: designID)
            .execute()
    }

    /// Removes only old, owner-scoped metadata records whose paths are not
    /// referenced by any design known to this synchronization pass.
    /// Objects are removed through the Storage API, never direct SQL.
    func collectUnusedAssets(referencedFileNames: Set<String>, olderThan cutoff: Date) async throws -> Int {
        let userID = try await currentUserID()
        let ownerPrefix = "\(userID.uuidString)/"
        let referencedPaths = Set(referencedFileNames
            .filter { AssetFileStore.isManagedAssetFileName($0) }
            .map { ownerPrefix + $0 })
        let records: [CloudAssetRecord] = try await client.from("assets")
            .select()
            .order("created_at", ascending: true)
            .execute()
            .value
        var removedCount = 0
        for record in records where record.userID == userID
            && record.createdAt < cutoff
            && record.storagePath.hasPrefix(ownerPrefix)
            && !referencedPaths.contains(record.storagePath) {
            try Task.checkCancellation()
            let fileName = String(record.storagePath.dropFirst(ownerPrefix.count))
            let asset = AssetReference(
                id: record.id,
                fileName: fileName,
                mimeType: record.mimeType,
                byteCount: record.byteCount
            )
            guard AssetFileStore.isValidAssetReference(asset),
                  record.storagePath == ownerPrefix + fileName else { continue }
            try await client.storage.from("widget-assets").remove(paths: [record.storagePath])
            try await client.from("assets")
                .delete()
                .eq("id", value: record.id)
                .execute()
            removedCount += 1
        }
        return removedCount
    }

    func downloadAsset(_ asset: AssetReference) async throws -> Data {
        guard AssetFileStore.isValidAssetReference(asset) else {
            throw AssetFileStoreError.invalidFileName
        }
        let userID = try await currentUserID()
        let path = "\(userID.uuidString)/\(asset.fileName)"
        let data = try await client.storage.from("widget-assets").download(path: path)
        guard data.count <= AssetFileStore.maximumAssetBytes else {
            throw AssetFileStoreError.fileTooLarge(data.count)
        }
        guard data.count == asset.byteCount else {
            throw AssetFileStoreError.invalidAssetData
        }
        return data
    }

    func fetchAll() async throws -> [WidgetDesignDocument] {
        let userID = try await currentUserID()
        // The SELECT RLS policy also exposes public designs. A personal sync must
        // explicitly scope its query to the signed-in owner or it will import
        // other users' public records into this user's editable library.
        let records: [CloudDesignRecord] = try await client
            .from("designs")
            .select()
            .eq("user_id", value: userID)
            .order("updated_at", ascending: false)
            .execute()
            .value
        // Skip unsupported/corrupt remote records instead of aborting the whole sync.
        // Older clients may write incompatible fill payloads; newer ones may write schema 2.
        return records.compactMap { record in
            let document = record.document
            guard record.id == document.id,
                  record.name == document.name,
                  record.schemaVersion == document.schemaVersion,
                  record.family == document.family.rawValue,
                  DesignValidator.validate(document).isEmpty else {
                return nil
            }
            return document
        }
    }

    func saveDeletion(designID: UUID, deletedAt: Date) async throws {
        let userID = try await currentUserID()
        let tombstone = CloudDesignDeletionRecord(
            designID: designID,
            userID: userID,
            deletedAt: deletedAt
        )
        try await client.from("design_deletions")
            .upsert(tombstone, onConflict: "user_id,design_id")
            .execute()
    }

    func fetchDeletions() async throws -> [CloudDesignDeletionRecord] {
        try await client.from("design_deletions")
            .select()
            .execute()
            .value
    }
}

private struct CloudDesignRecord: Codable, Sendable {
    let id: UUID
    let userID: UUID
    let name: String
    let schemaVersion: Int
    let family: String
    let document: WidgetDesignDocument
    let isPublic: Bool
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, family, document
        case userID = "user_id"
        case schemaVersion = "schema_version"
        case isPublic = "is_public"
        case updatedAt = "updated_at"
    }
}

struct CloudDesignDeletionRecord: Codable, Sendable {
    let designID: UUID
    let userID: UUID
    let deletedAt: Date

    enum CodingKeys: String, CodingKey {
        case designID = "design_id"
        case userID = "user_id"
        case deletedAt = "deleted_at"
    }
}

private struct CloudAssetRecord: Codable, Sendable {
    let id: UUID
    let userID: UUID
    let storagePath: String
    let mimeType: String
    let byteCount: Int
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case storagePath = "storage_path"
        case mimeType = "mime_type"
        case byteCount = "byte_count"
        case createdAt = "created_at"
    }
}
