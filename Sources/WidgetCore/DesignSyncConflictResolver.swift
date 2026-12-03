import Foundation

/// Compares each device's current document against its last successfully synchronized baseline.
public enum DesignSyncDecision: Equatable, Sendable {
    case firstSyncPreferNewest
    case unchanged
    case useLocal
    case useRemote
    case identicalChanges
    case conflict
}

public enum DesignSyncConflictResolver {
    public static func decision(
        baseline: WidgetDesignDocument?,
        local: WidgetDesignDocument,
        remote: WidgetDesignDocument
    ) -> DesignSyncDecision {
        guard let baseline else { return .firstSyncPreferNewest }

        let localChanged = content(of: local) != content(of: baseline)
        let remoteChanged = content(of: remote) != content(of: baseline)

        switch (localChanged, remoteChanged) {
        case (false, false): return .unchanged
        case (true, false): return .useLocal
        case (false, true): return .useRemote
        case (true, true):
            return content(of: local) == content(of: remote) ? .identicalChanges : .conflict
        }
    }

    private static func content(of document: WidgetDesignDocument) -> WidgetDesignDocument {
        var copy = document
        // updatedAt is synchronization metadata, not user-authored content.
        copy.updatedAt = .distantPast
        return copy
    }
}
