import Foundation
import Supabase
import WidgetCore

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
        let userID = try await currentUserID()
        let path = "\(userID.uuidString)/\(asset.fileName)"
        try await client.storage.from("widget-assets").upload(
            path,
            data: data,
            options: FileOptions(contentType: asset.mimeType, upsert: true)
        )
    }

    func downloadAsset(_ asset: AssetReference) async throws -> Data {
        let userID = try await currentUserID()
        let path = "\(userID.uuidString)/\(asset.fileName)"
        return try await client.storage.from("widget-assets").download(path: path)
    }

    func fetchAll() async throws -> [WidgetDesignDocument] {
        let records: [CloudDesignRecord] = try await client
            .from("designs")
            .select()
            .order("updated_at", ascending: false)
            .execute()
            .value
        return records.map(\.document)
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

private struct CloudDesignDeletionRecord: Codable, Sendable {
    let designID: UUID
    let userID: UUID
    let deletedAt: Date

    enum CodingKeys: String, CodingKey {
        case designID = "design_id"
        case userID = "user_id"
        case deletedAt = "deleted_at"
    }
}
