import Foundation

public struct LocalAssetFileCandidate: Equatable, Sendable {
    public let fileName: String
    public let lastModified: Date

    public init(fileName: String, lastModified: Date) {
        self.fileName = fileName
        self.lastModified = lastModified
    }
}

/// Pure selection policy; callers must provide a complete reference snapshot.
public enum LocalAssetCleanupPolicy {
    public static func candidates(
        files: [LocalAssetFileCandidate],
        referencedFileNames: Set<String>,
        olderThan cutoff: Date
    ) -> [String] {
        files.compactMap { file in
            guard AssetFileStore.isManagedAssetFileName(file.fileName),
                  !referencedFileNames.contains(file.fileName),
                  file.lastModified < cutoff else { return nil }
            return file.fileName
        }.sorted()
    }
}
