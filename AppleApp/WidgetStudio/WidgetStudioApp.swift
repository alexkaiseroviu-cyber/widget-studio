import SwiftUI
import Observation
import WidgetCore
import WidgetKit
import UIKit
import BackgroundTasks

@main
struct WidgetStudioApp: App {
    private static let backgroundRefreshIdentifier = "com.example.widgetstudio.refresh"
    @State private var store: DesignStore
    @Environment(\.scenePhase) private var scenePhase

    init() {
        WidgetSyntaxFont.register()
        let store = DesignStore()
        _store = State(initialValue: store)
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundRefreshIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let syncTask = Task { @MainActor in
                let succeeded: Bool
                if await store.cloudSessionAvailable() {
                    succeeded = await store.syncCloud()
                } else {
                    succeeded = false
                }
                guard !Task.isCancelled else { return }
                refreshTask.setTaskCompleted(success: succeeded)
                Self.scheduleBackgroundRefresh()
            }
            refreshTask.expirationHandler = {
                syncTask.cancel()
                refreshTask.setTaskCompleted(success: false)
            }
        }
        Self.scheduleBackgroundRefresh()
    }

    private static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: backgroundRefreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // iOS may reject or defer refresh requests based on system policy.
        }
    }

    var body: some Scene {
        WindowGroup {
            DesignLibraryView()
                .environment(store)
                .task { store.scheduleAutomaticSync() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refreshBatterySnapshot()
                        store.scheduleAutomaticSync()
                    } else if phase == .background {
                        Self.scheduleBackgroundRefresh()
                    }
                }
                .onOpenURL { url in
                    store.handleDeepLink(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                    store.refreshBatterySnapshot()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
                    store.refreshBatterySnapshot()
                }
        }
    }
}

@MainActor
@Observable
final class DesignStore {
    var designs: [WidgetDesignDocument] = []
    private(set) var pendingDeepLinkID: UUID?
    private let key = "widgetstudio.designs.v1"
    private let deletionKey = "widgetstudio.deleted-designs.v1"
    private var deletedDesigns: [String: Date] = [:]
    private let baselineKey = "widgetstudio.synced-design-baselines.v1"
    private let conflictsKey = "widgetstudio.sync-conflicts.v1"
    private var syncedBaselines: [String: WidgetDesignDocument] = [:]
    var syncConflicts: [DesignSyncConflictRecord] = []
    private let sharedDefaults = UserDefaults(suiteName: WidgetPublication.appGroupIdentifier)
    private let cloud = CloudDesignRepository()
    private var assetStore: AssetFileStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier)
            .map { AssetFileStore(rootURL: $0.appendingPathComponent("WidgetAssets", isDirectory: true)) }
    }
    var cloudMessage: String?
    var publicationMessage: String?
    var isCloudSyncing = false
    private var automaticSyncTask: Task<Void, Never>?
    private var pendingAutomaticSync = false
    private var isEditorActive = false

    init() {
        load()
        refreshBatterySnapshot()
    }

    /// Stores a last-known battery reading for WidgetKit. iOS does not permit continuous background polling.
    func refreshBatterySnapshot() {
        let device = UIDevice.current
        device.isBatteryMonitoringEnabled = true
        let level = device.batteryLevel
        guard level >= 0, let sharedDefaults else { return }
        let normalized = Double(level)
        let previous = sharedDefaults.object(forKey: WidgetPublication.batteryLevelKey) as? Double
        guard previous == nil || abs((previous ?? 0) - normalized) >= 0.01 else { return }
        sharedDefaults.set(normalized, forKey: WidgetPublication.batteryLevelKey)
        sharedDefaults.set(Date().timeIntervalSince1970, forKey: WidgetPublication.batteryUpdatedAtKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func load() {
        if let deletionData = UserDefaults.standard.data(forKey: deletionKey),
           let decodedDeletions = try? JSONDecoder().decode([String: Date].self, from: deletionData) {
            deletedDesigns = decodedDeletions
        }
        if let data = UserDefaults.standard.data(forKey: baselineKey),
           let decoded = try? JSONDecoder().decode([String: WidgetDesignDocument].self, from: data) {
            syncedBaselines = decoded
        }
        if let data = UserDefaults.standard.data(forKey: conflictsKey),
           let decoded = try? JSONDecoder().decode([DesignSyncConflictRecord].self, from: data) {
            syncConflicts = decoded
        }
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([WidgetDesignDocument].self, from: data) else { return }
        designs = decoded.filter { deletedDesigns[$0.id.uuidString] == nil }
        if let sharedDefaults, let sharedData = try? JSONEncoder().encode(designs) {
            sharedDefaults.set(sharedData, forKey: WidgetPublication.designLibraryDefaultsKey)
        }
        performLocalAssetCleanup()
    }

    private func saveSyncState() {
        if let data = try? JSONEncoder().encode(syncedBaselines) {
            UserDefaults.standard.set(data, forKey: baselineKey)
        }
        if let data = try? JSONEncoder().encode(syncConflicts) {
            UserDefaults.standard.set(data, forKey: conflictsKey)
        }
    }

    private func saveDeletions() {
        guard let data = try? JSONEncoder().encode(deletedDesigns) else { return }
        UserDefaults.standard.set(data, forKey: deletionKey)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(designs) else { return }
        UserDefaults.standard.set(data, forKey: key)
        if let sharedDefaults, let sharedData = try? JSONEncoder().encode(designs) {
            sharedDefaults.set(sharedData, forKey: WidgetPublication.designLibraryDefaultsKey)
        }
        performLocalAssetCleanup()
    }

    func setEditorActive(_ active: Bool) {
        isEditorActive = active
        if !active { performLocalAssetCleanup() }
    }

    /// Uses every persisted design plus the document currently published to WidgetKit.
    /// Any failed decode aborts cleanup rather than risking deletion of a live image.
    private func performLocalAssetCleanup() {
        guard !isEditorActive, let assetStore, let sharedDefaults,
              let savedData = UserDefaults.standard.data(forKey: key),
              let savedDesigns = try? JSONDecoder().decode([WidgetDesignDocument].self, from: savedData) else { return }

        var referenceDocuments = savedDesigns
        if let publishedData = sharedDefaults.data(forKey: WidgetPublication.defaultsKey) {
            guard let published = try? WidgetPublication.decode(publishedData) else { return }
            referenceDocuments.append(published)
        }
        // Unresolved conflicts persist three independently selectable versions.
        // Their images must remain available until the conflict is resolved.
        for conflict in syncConflicts {
            referenceDocuments.append(contentsOf: [conflict.baseline, conflict.local, conflict.remote])
        }
        let referencedFileNames = Set(referenceDocuments.flatMap { $0.assets.map(\.fileName) })
        let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
        do {
            _ = try assetStore.collectUnusedAssets(
                referencedFileNames: referencedFileNames,
                olderThan: cutoff
            )
        } catch {
            // Storage cleanup is best-effort; preserve assets if enumeration or deletion fails.
        }
    }

    func insert(_ document: WidgetDesignDocument) {
        designs.insert(document, at: 0)
        WidgetSyntaxFeedback.success()
        save()
        publish(document)
        scheduleAutomaticSync()
    }

    func update(_ document: WidgetDesignDocument) {
        guard let index = designs.firstIndex(where: { $0.id == document.id }) else { return }
        designs[index] = document
        save()
        publish(document)
        scheduleAutomaticSync()
    }

    /// Publishes the edited design to the shared app-group container for WidgetKit.
    func publish(_ document: WidgetDesignDocument) {
        guard let sharedDefaults else {
            publicationMessage = "Widget sharing storage is unavailable. The design was saved locally but not published."
            return
        }
        guard let data = try? WidgetPublication.encodeValidated(document) else {
            publicationMessage = "This design failed integrity checks. The previously published widget was left unchanged."
            return
        }
        sharedDefaults.set(data, forKey: WidgetPublication.defaultsKey)
        WidgetCenter.shared.reloadAllTimelines()
        publicationMessage = "Latest design published to WidgetKit."
    }

    func handleDeepLink(_ url: URL) {
        guard let designID = WidgetPublication.designID(from: url),
              designs.contains(where: { $0.id == designID }) else { return }
        pendingDeepLinkID = designID
    }

    func clearPendingDeepLink() {
        pendingDeepLinkID = nil
    }

    func rename(_ id: UUID, to name: String) -> Bool {
        guard let index = designs.firstIndex(where: { $0.id == id }),
              let renamed = DocumentLibraryOperations.rename(designs[index], to: name) else {
            return false
        }
        designs[index] = renamed
        save()
        publish(renamed)
        scheduleAutomaticSync()
        return true
    }

    func duplicateDesign(_ id: UUID) {
        guard let original = designs.first(where: { $0.id == id }) else { return }
        do {
            let copy = try DocumentLibraryOperations.duplicate(original, assetStore: assetStore)
            designs.insert(copy, at: 0)
            save()
            publish(copy)
            scheduleAutomaticSync()
            WidgetSyntaxFeedback.success()
        } catch {
            publicationMessage = "Could not duplicate design assets: \(error.localizedDescription)"
            WidgetSyntaxFeedback.warning()
        }
    }

    func delete(_ offsets: IndexSet) {
        let deleted = offsets.compactMap { designs.indices.contains($0) ? designs[$0] : nil }
        let deletionTime = Date()
        for document in deleted {
            deletedDesigns[document.id.uuidString] = deletionTime
        }
        saveDeletions()
        designs.remove(atOffsets: offsets)
        WidgetSyntaxFeedback.destructive()
        save()
        if let latest = designs.first {
            publish(latest)
        } else if let sharedDefaults {
            sharedDefaults.removeObject(forKey: WidgetPublication.defaultsKey)
            WidgetCenter.shared.reloadAllTimelines()
            publicationMessage = "No design is currently published."
        } else {
            publicationMessage = "Widget sharing storage is unavailable. The saved designs were deleted locally."
        }
        performLocalAssetCleanup()
        scheduleAutomaticSync()
    }

    /// Debounces local edits and syncs only when the user has an authenticated cloud session.
    /// A short delay prevents rapid editor gestures from generating a request per frame.
    func scheduleAutomaticSync() {
        automaticSyncTask?.cancel()
        automaticSyncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self, await self.cloud.hasSession() else { return }
            await self.syncCloud()
        }
    }

    func cloudSessionAvailable() async -> Bool {
        await cloud.hasSession()
    }

    @discardableResult
    func syncCloud() async -> Bool {
        guard !isCloudSyncing else {
            // Do not lose an edit-triggered sync if a previous network sync is still running.
            pendingAutomaticSync = true
            return false
        }
        isCloudSyncing = true
        defer {
            isCloudSyncing = false
            if pendingAutomaticSync {
                pendingAutomaticSync = false
                scheduleAutomaticSync()
            }
        }
        do {
            try Task.checkCancellation()
            // Merge deletion markers first. A tombstone wins over any stale copy
            // of the same design so another device cannot silently restore it.
            let remoteDeletions = try await cloud.fetchDeletions()
            try Task.checkCancellation()
            for tombstone in remoteDeletions {
                try Task.checkCancellation()
                let key = tombstone.designID.uuidString
                deletedDesigns[key] = max(deletedDesigns[key] ?? .distantPast, tombstone.deletedAt)
            }
            for (idString, deletedAt) in deletedDesigns {
                try Task.checkCancellation()
                guard let id = UUID(uuidString: idString) else { continue }
                try await cloud.saveDeletion(designID: id, deletedAt: deletedAt)
                try await cloud.deleteDesign(id)
            }
            saveDeletions()

            let remoteBeforeSync = try await cloud.fetchAll()
            try Task.checkCancellation()
            let remoteByID = Dictionary(uniqueKeysWithValues: remoteBeforeSync.map { ($0.id, $0) })
            var conflictedIDs = Set(syncConflicts.map(\.designID))

            for local in designs where deletedDesigns[local.id.uuidString] == nil {
                try Task.checkCancellation()
                let idKey = local.id.uuidString
                guard !conflictedIDs.contains(local.id) else { continue }
                if let remote = remoteByID[local.id] {
                    let baseline = syncedBaselines[idKey]
                    if let baseline {
                        switch DesignSyncConflictResolver.decision(baseline: baseline, local: local, remote: remote) {
                        case .conflict:
                            syncConflicts.append(DesignSyncConflictRecord(designID: local.id, baseline: baseline, local: local, remote: remote))
                            conflictedIDs.insert(local.id)
                            continue
                        case .useRemote, .unchanged, .identicalChanges:
                            continue
                        case .useLocal:
                            break
                        case .firstSyncPreferNewest:
                            if remote.updatedAt >= local.updatedAt { continue }
                        }
                    } else if remote.updatedAt >= local.updatedAt {
                        continue
                    }
                }
                if !local.assets.isEmpty {
                    guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                    for asset in local.assets {
                        try await cloud.uploadAsset(asset, data: assetStore.data(for: asset))
                    }
                }
                try await cloud.save(local)
            }
            saveSyncState()

            let remoteAfterSync = try await cloud.fetchAll()
            try Task.checkCancellation()
            var merged = Dictionary(uniqueKeysWithValues: designs
                .filter { deletedDesigns[$0.id.uuidString] == nil }
                .map { ($0.id, $0) })
            for remote in remoteAfterSync where deletedDesigns[remote.id.uuidString] == nil && !conflictedIDs.contains(remote.id) && !remote.assets.isEmpty {
                guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                for asset in remote.assets {
                    try Task.checkCancellation()
                    if (try? assetStore.data(for: asset)) == nil {
                        let bytes = try await cloud.downloadAsset(asset)
                        _ = try assetStore.importData(bytes, mimeType: asset.mimeType, id: asset.id)
                    }
                }
            }
            for remote in remoteAfterSync where deletedDesigns[remote.id.uuidString] == nil {
                try Task.checkCancellation()
                if conflictedIDs.contains(remote.id) { continue }
                if let local = merged[remote.id] {
                    if let baseline = syncedBaselines[remote.id.uuidString] {
                        switch DesignSyncConflictResolver.decision(baseline: baseline, local: local, remote: remote) {
                        case .useLocal:
                            merged[remote.id] = local
                            syncedBaselines[remote.id.uuidString] = local
                        case .conflict:
                            syncConflicts.append(DesignSyncConflictRecord(designID: local.id, baseline: baseline, local: local, remote: remote))
                            conflictedIDs.insert(local.id)
                        case .useRemote, .unchanged, .identicalChanges, .firstSyncPreferNewest:
                            merged[remote.id] = remote
                            syncedBaselines[remote.id.uuidString] = remote
                        }
                    } else {
                        let chosen = local.updatedAt > remote.updatedAt ? local : remote
                        merged[remote.id] = chosen
                        syncedBaselines[remote.id.uuidString] = chosen
                    }
                } else {
                    merged[remote.id] = remote
                    syncedBaselines[remote.id.uuidString] = remote
                }
            }
            designs = merged.values.sorted { $0.updatedAt > $1.updatedAt }
            save()
            saveSyncState()

            // Retain every asset referenced locally or by a cloud design, including
            // both sides of unresolved conflicts. Only old unreferenced uploads are eligible.
            let referencedFileNames = Set(
                (Array(merged.values) + remoteAfterSync).flatMap { $0.assets.map(\.fileName) }
            )
            let removedAssets = try await cloud.collectUnusedAssets(
                referencedFileNames: referencedFileNames,
                olderThan: Date().addingTimeInterval(-7 * 24 * 60 * 60)
            )
            if let latest = designs.first {
                publish(latest)
            } else {
                sharedDefaults?.removeObject(forKey: WidgetPublication.defaultsKey)
                WidgetCenter.shared.reloadAllTimelines()
            }
            cloudMessage = "Synced \(designs.count) designs. Removed \(removedAssets) unused cloud images."
            return true
        } catch is CancellationError {
            cloudMessage = "Background sync was paused by iOS."
            return false
        } catch {
            cloudMessage = "Sync failed: \(error.localizedDescription)"
            return false
        }
    }

    func retryCloudSync() async {
        guard await cloud.hasSession() else {
            cloudMessage = "Sign in to your cloud account before retrying sync."
            return
        }
        await syncCloud()
    }

    func keepLocalVersion(for id: UUID) async {
        guard let conflict = syncConflicts.first(where: { $0.designID == id }) else { return }
        do {
            if !conflict.local.assets.isEmpty {
                guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                for asset in conflict.local.assets {
                    try await cloud.uploadAsset(asset, data: assetStore.data(for: asset))
                }
            }
            try await cloud.save(conflict.local)
            if let index = designs.firstIndex(where: { $0.id == id }) { designs[index] = conflict.local }
            else { designs.insert(conflict.local, at: 0) }
            syncedBaselines[id.uuidString] = conflict.local
            syncConflicts.removeAll { $0.designID == id }
            save(); saveSyncState(); publish(conflict.local)
            cloudMessage = "Kept this device's version."
        } catch { cloudMessage = error.localizedDescription }
    }

    func keepCloudVersion(for id: UUID) async {
        guard let conflict = syncConflicts.first(where: { $0.designID == id }) else { return }
        do {
            if !conflict.remote.assets.isEmpty {
                guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                for asset in conflict.remote.assets where (try? assetStore.data(for: asset)) == nil {
                    let bytes = try await cloud.downloadAsset(asset)
                    _ = try assetStore.importData(bytes, mimeType: asset.mimeType, id: asset.id)
                }
            }
            if let index = designs.firstIndex(where: { $0.id == id }) { designs[index] = conflict.remote }
            else { designs.insert(conflict.remote, at: 0) }
            syncedBaselines[id.uuidString] = conflict.remote
            syncConflicts.removeAll { $0.designID == id }
            save(); saveSyncState(); publish(conflict.remote)
            cloudMessage = "Kept the cloud version."
        } catch { cloudMessage = error.localizedDescription }
    }

    func keepBothVersions(for id: UUID) async {
        guard let conflict = syncConflicts.first(where: { $0.designID == id }) else { return }
        do {
            var copy = conflict.local
            copy.id = UUID()
            copy.name = "\(conflict.local.name) (Conflict copy)"
            copy.updatedAt = .now
            if !copy.assets.isEmpty {
                guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                for asset in copy.assets {
                    try await cloud.uploadAsset(asset, data: assetStore.data(for: asset))
                }
            }
            if !conflict.remote.assets.isEmpty {
                guard let assetStore else { throw CloudDesignRepositoryError.assetStoreUnavailable }
                for asset in conflict.remote.assets where (try? assetStore.data(for: asset)) == nil {
                    let bytes = try await cloud.downloadAsset(asset)
                    _ = try assetStore.importData(bytes, mimeType: asset.mimeType, id: asset.id)
                }
            }
            try await cloud.save(copy)
            if let index = designs.firstIndex(where: { $0.id == id }) { designs[index] = conflict.remote }
            else { designs.insert(conflict.remote, at: 0) }
            designs.insert(copy, at: 0)
            syncedBaselines[id.uuidString] = conflict.remote
            syncedBaselines[copy.id.uuidString] = copy
            syncConflicts.removeAll { $0.designID == id }
            save(); saveSyncState(); publish(copy)
            cloudMessage = "Both versions were preserved."
        } catch { cloudMessage = error.localizedDescription }
    }
}

struct DesignSyncConflictRecord: Codable, Identifiable {
    var id: UUID { designID }
    let designID: UUID
    let baseline: WidgetDesignDocument
    let local: WidgetDesignDocument
    let remote: WidgetDesignDocument
}

struct DesignLibraryView: View {
    @Environment(DesignStore.self) private var store
    @State private var navigationPath = NavigationPath()
    @State private var showingNewDesign = false
    @State private var showingTemplates = false
    @State private var showingAccount = false
    @State private var showingFeedbackPreferences = false
    @State private var showingRenamePrompt = false
    @State private var renameTarget: WidgetDesignDocument?
    @State private var renameDraft = ""
    @State private var renameErrorMessage: String?
    @AppStorage("widgetsyntax.feedback.sounds") private var soundEffectsEnabled = true
    @AppStorage("widgetsyntax.feedback.haptics") private var hapticsEnabled = true

    var body: some View {
        NavigationStack(path: $navigationPath) {
            libraryContent
                .navigationTitle("")
                .toolbar {
                    ToolbarItem(placement: .principal) { WidgetSyntaxWordmark() }
                    libraryToolbar
                }
                .alert("Rename design", isPresented: $showingRenamePrompt) {
                    TextField("Name", text: $renameDraft)
                    Button("Cancel", role: .cancel) {
                        renameTarget = nil
                        renameErrorMessage = nil
                    }
                    Button("Save") {
                        guard let target = renameTarget else { return }
                        if store.rename(target.id, to: renameDraft) {
                            renameTarget = nil
                            renameErrorMessage = nil
                        } else {
                            renameErrorMessage = "Enter a non-empty name that differs from the current one."
                            showingRenamePrompt = true
                        }
                    }
                } message: {
                    Text(renameErrorMessage ?? "Choose a clear name for this widget design.")
                }
                .navigationDestination(for: UUID.self) { id in
                    destination(for: id)
                }
                .sheet(isPresented: $showingNewDesign) {
                    NewDesignSheet { document in store.insert(document) }
                }
                .sheet(isPresented: $showingTemplates) {
                    TemplatePickerSheet { template in store.insert(template.makeDesign()) }
                }
                .sheet(isPresented: $showingAccount) { CloudAccountSheet() }
                .sheet(isPresented: $showingFeedbackPreferences) {
                    FeedbackPreferencesSheet(
                        soundEffectsEnabled: $soundEffectsEnabled,
                        hapticsEnabled: $hapticsEnabled
                    )
                }
        }
        .onChange(of: store.pendingDeepLinkID) { _, designID in
            guard let designID else { return }
            navigationPath.append(designID)
            store.clearPendingDeepLink()
        }
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(WidgetSyntaxTheme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .tint(WidgetSyntaxTheme.primaryAccentText)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var libraryContent: some View {
        if store.designs.isEmpty && store.syncConflicts.isEmpty {
            ContentUnavailableView(
                "No widgets yet",
                systemImage: "square.grid.2x2",
                description: Text("Create your first custom widget design.")
            )
        } else {
            designList
        }
    }

    private var designList: some View {
        List {
            if let publicationMessage = store.publicationMessage {
                Section("Widget publication") {
                    Label(publicationMessage,
                          systemImage: publicationMessage.hasPrefix("Latest design") ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(publicationMessage.hasPrefix("Latest design") ? WidgetSyntaxTheme.positive : WidgetSyntaxTheme.negative)
                }
            }
            if store.isCloudSyncing || store.cloudMessage != nil {
                Section("Cloud sync") {
                    HStack(spacing: 10) {
                        if store.isCloudSyncing {
                            ProgressView()
                        } else {
                            Image(systemName: store.cloudMessage?.hasPrefix("Synced ") == true ? "checkmark.icloud" : "exclamationmark.icloud")
                                .foregroundStyle(store.cloudMessage?.hasPrefix("Synced ") == true ? WidgetSyntaxTheme.positive : WidgetSyntaxTheme.negative)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.isCloudSyncing ? "Syncing designs…" : (store.cloudMessage ?? "Cloud sync"))
                                .font(.subheadline.weight(.medium))
                            if !store.isCloudSyncing, let message = store.cloudMessage {
                                Text(message).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if !store.isCloudSyncing,
                           let message = store.cloudMessage,
                           !message.hasPrefix("Synced "),
                           !message.hasPrefix("Kept "),
                           !message.hasPrefix("Both versions") {
                            Button("Retry") { Task { await store.retryCloudSync() } }
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
            }
            if !store.syncConflicts.isEmpty {
                Section("Resolve sync conflicts") {
                    ForEach(store.syncConflicts) { conflict in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(conflict.local.name).font(.headline)
                            Text("This device and cloud both changed this design. Choose which version to keep, or preserve both.")
                                .font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Button("This device") { Task { await store.keepLocalVersion(for: conflict.designID) } }
                                Button("Cloud") { Task { await store.keepCloudVersion(for: conflict.designID) } }
                                Button("Keep both") { Task { await store.keepBothVersions(for: conflict.designID) } }
                                    .buttonStyle(.borderedProminent)
                            }
                            .font(.caption)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            Section("My widgets") {
            ForEach(store.designs) { design in
                NavigationLink(value: design.id) {
                    designRow(design)
                }
                .contextMenu {
                    Button("Rename", systemImage: "pencil") {
                        renameTarget = design
                        renameDraft = design.name
                        showingRenamePrompt = true
                    }
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        store.duplicateDesign(design.id)
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        if let index = store.designs.firstIndex(where: { $0.id == design.id }) {
                            store.delete(IndexSet(integer: index))
                        }
                    }
                }
                .accessibilityAction(named: Text("Duplicate design")) {
                    store.duplicateDesign(design.id)
                }
            }
            .onDelete(perform: store.delete)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(WidgetSyntaxTheme.canvas)
    }

    private func designRow(_ design: WidgetDesignDocument) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12)
                .fill(WidgetSyntaxTheme.elevatedSurface)
                .frame(width: 54, height: 54)
                .overlay(
                    FillStyleRendering.documentBackground(
                        design,
                        image: FillStyleRendering.loadBackgroundImage(for: design)
                    )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(6)
                )
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(WidgetSyntaxTheme.border, lineWidth: 1))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(design.name).font(.headline)
                Text("\(design.family.displayName) · \(design.elements.count) layers")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(design.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(design.name), \(design.family.displayName), \(design.elements.count) layers, updated \(design.updatedAt.formatted())")
    }

    @ToolbarContentBuilder
    private var libraryToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { showingTemplates = true; WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "square.grid.3x3") }
                .accessibilityLabel("Browse templates")
            Button { showingAccount = true; WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "person.crop.circle") }
                .accessibilityLabel("Account and cloud sync")
            Button { showingNewDesign = true; WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "plus") }
                .accessibilityLabel("Create blank widget")
            Button { showingFeedbackPreferences = true; WidgetSyntaxFeedback.lightImpact() } label: { Image(systemName: "waveform") }
                .accessibilityLabel("Feedback preferences")
                .accessibilityIdentifier("feedback-preferences-menu")
                .accessibilityHint("Controls editor sound effects and haptic feedback")
        }
    }

    @ViewBuilder
    private func destination(for id: UUID) -> some View {
        if let design = store.designs.first(where: { $0.id == id }) {
            WidgetEditorView(initialDocument: design) { store.update($0) }
                .onAppear { store.setEditorActive(true) }
                .onDisappear { store.setEditorActive(false) }
        }
    }
}

struct FeedbackPreferencesSheet: View {
    @Binding var soundEffectsEnabled: Bool
    @Binding var hapticsEnabled: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Editor feedback") {
                    Toggle("System sound effects", isOn: $soundEffectsEnabled)
                        .accessibilityIdentifier("feedback-sound-toggle")
                    Toggle("Haptic feedback", isOn: $hapticsEnabled)
                        .accessibilityIdentifier("feedback-haptics-toggle")
                }
            }
            .navigationTitle("Feedback Preferences")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct CloudAccountSheet: View {
    @Environment(DesignStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var message: String?
    @State private var busy = false
    @State private var authenticated = false
    private let cloud = CloudDesignRepository()

    var body: some View {
        NavigationStack {
            Form {
                Section("Supabase account") {
                    TextField("Email", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Password", text: $password).textContentType(.password)
                    HStack {
                        Button("Sign in") { Task { await authenticate(createAccount: false) } }
                            .disabled(busy || !validInput)
                        Spacer()
                        Button("Create account") { Task { await authenticate(createAccount: true) } }
                            .disabled(busy || !validInput)
                    }
                }
                if authenticated {
                    Section("Cloud sync") {
                        Button { Task { await store.syncCloud(); message = store.cloudMessage } } label: {
                            if store.isCloudSyncing { ProgressView() } else { Label("Sync designs", systemImage: "arrow.triangle.2.circlepath.icloud") }
                        }
                        .disabled(store.isCloudSyncing)
                        Button("Sign out", role: .destructive) {
                            Task {
                                do { try await cloud.signOut(); authenticated = false; message = "Signed out." }
                                catch { message = error.localizedDescription }
                            }
                        }
                    }
                }
                if busy { ProgressView() }
                if let message { Section { Text(message).font(.footnote).textSelection(.enabled) } }
                Section {
                    (
                        Text("Cloud storage uses the ") +
                        Text("Widget Syntax").font(.custom("Oxanium", size: 13, relativeTo: .footnote)).fontWeight(.semibold) +
                        Text(" Supabase Free project. Your designs remain available locally; cloud sync requires an account and network access.")
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Account")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { authenticated = await cloud.hasSession() }
        }
    }

    private var validInput: Bool { email.contains("@") && password.count >= 6 }

    @MainActor private func authenticate(createAccount: Bool) async {
        busy = true
        defer { busy = false }
        do {
            if createAccount { try await cloud.signUp(email: email, password: password) }
            else { try await cloud.signIn(email: email, password: password) }
            authenticated = await cloud.hasSession()
            if authenticated {
                await store.syncCloud()
                message = store.cloudMessage ?? (createAccount ? "Account created." : "Signed in.")
            } else {
                message = "Check your email to confirm the account, then sign in."
            }
        } catch { message = error.localizedDescription }
    }
}

struct NewDesignSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = "My Widget"
    @State private var family: WidgetCore.WidgetFamily = .systemSmall
    let onCreate: (WidgetDesignDocument) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Widget name", text: $name)
                Picker("Widget family", selection: $family) {
                    ForEach(WidgetFamily.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            }
            .navigationTitle("New Widget")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        onCreate(WidgetDesignDocument(name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Widget" : name, family: family))
                        dismiss()
                    }
                }
            }
        }
    }
}


struct TemplatePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSelect: (WidgetTemplate) -> Void

    var body: some View {
        NavigationStack {
            List(TemplateCatalog.all) { template in
                Button {
                    onSelect(template)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(WidgetSyntaxTheme.elevatedSurface)
                            .frame(width: 58, height: 58)
                            .overlay(Image(systemName: icon(for: template.family)).foregroundStyle(WidgetSyntaxTheme.silver))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(template.title).font(.headline).foregroundStyle(.primary)
                            Text(template.subtitle).font(.caption).foregroundStyle(.secondary)
                            Text(template.family.rawValue).font(.caption2).foregroundStyle(WidgetSyntaxTheme.silver)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("Widget Templates")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    private func icon(for family: WidgetCore.WidgetFamily) -> String {
        switch family {
        case .systemSmall: "square"
        case .systemMedium: "rectangle"
        case .systemLarge, .systemExtraLarge: "rectangle.portrait"
        case .accessoryInline: "textformat"
        case .accessoryCircular: "circle.dashed"
        case .accessoryRectangular: "rectangle.roundedtop"
        }
    }
}


private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0x111318
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255, opacity: 1)
    }
}
