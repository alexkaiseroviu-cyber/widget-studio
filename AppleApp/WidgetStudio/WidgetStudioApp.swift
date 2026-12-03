import SwiftUI
import Observation
import WidgetCore
import WidgetKit
import UIKit

@main
struct WidgetStudioApp: App {
    @State private var store = DesignStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            DesignLibraryView()
                .environment(store)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { store.refreshBatterySnapshot() }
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
    private let key = "widgetstudio.designs.v1"
    private let deletionKey = "widgetstudio.deleted-designs.v1"
    private var deletedDesigns: [String: Date] = [:]
    private let sharedDefaults = UserDefaults(suiteName: WidgetPublication.appGroupIdentifier)
    private let cloud = CloudDesignRepository()
    private var assetStore: AssetFileStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetPublication.appGroupIdentifier)
            .map { AssetFileStore(rootURL: $0.appendingPathComponent("WidgetAssets", isDirectory: true)) }
    }
    var cloudMessage: String?
    var isCloudSyncing = false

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
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([WidgetDesignDocument].self, from: data) else { return }
        designs = decoded.filter { deletedDesigns[$0.id.uuidString] == nil }
    }

    private func saveDeletions() {
        guard let data = try? JSONEncoder().encode(deletedDesigns) else { return }
        UserDefaults.standard.set(data, forKey: deletionKey)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(designs) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    func insert(_ document: WidgetDesignDocument) {
        designs.insert(document, at: 0)
        save()
        publish(document)
    }

    func update(_ document: WidgetDesignDocument) {
        guard let index = designs.firstIndex(where: { $0.id == document.id }) else { return }
        designs[index] = document
        save()
        publish(document)
    }

    /// Publishes the edited design to the shared app-group container for WidgetKit.
    func publish(_ document: WidgetDesignDocument) {
        guard let data = try? WidgetPublication.encode(document) else { return }
        sharedDefaults?.set(data, forKey: WidgetPublication.defaultsKey)
        WidgetCenter.shared.reloadAllTimelines()
    }

    func delete(_ offsets: IndexSet) {
        let deleted = offsets.compactMap { designs.indices.contains($0) ? designs[$0] : nil }
        let deletionTime = Date()
        for document in deleted {
            deletedDesigns[document.id.uuidString] = deletionTime
        }
        saveDeletions()
        designs.remove(atOffsets: offsets)
        save()
        if let latest = designs.first {
            publish(latest)
        } else {
            sharedDefaults?.removeObject(forKey: WidgetPublication.defaultsKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func syncCloud() async {
        guard !isCloudSyncing else { return }
        isCloudSyncing = true
        defer { isCloudSyncing = false }
        do {
            // Merge deletion markers first. A tombstone wins over any stale copy
            // of the same design so another device cannot silently restore it.
            let remoteDeletions = try await cloud.fetchDeletions()
            for tombstone in remoteDeletions {
                let key = tombstone.designID.uuidString
                deletedDesigns[key] = max(deletedDesigns[key] ?? .distantPast, tombstone.deletedAt)
            }
            for (idString, deletedAt) in deletedDesigns {
                guard let id = UUID(uuidString: idString) else { continue }
                try await cloud.saveDeletion(designID: id, deletedAt: deletedAt)
            }
            saveDeletions()

            let remoteBeforeSync = try await cloud.fetchAll()
            let remoteByID = Dictionary(uniqueKeysWithValues: remoteBeforeSync.map { ($0.id, $0) })
            for local in designs where deletedDesigns[local.id.uuidString] == nil {
                if let remote = remoteByID[local.id], remote.updatedAt >= local.updatedAt { continue }
                if let assetStore {
                    for asset in local.assets {
                        try await cloud.uploadAsset(asset, data: assetStore.data(for: asset))
                    }
                }
                try await cloud.save(local)
            }

            let remoteAfterSync = try await cloud.fetchAll()
            var merged = Dictionary(uniqueKeysWithValues: designs
                .filter { deletedDesigns[$0.id.uuidString] == nil }
                .map { ($0.id, $0) })
            if let assetStore {
                for remote in remoteAfterSync where deletedDesigns[remote.id.uuidString] == nil {
                    for asset in remote.assets {
                        if (try? assetStore.data(for: asset)) == nil {
                            let bytes = try await cloud.downloadAsset(asset)
                            _ = try assetStore.importData(bytes, mimeType: asset.mimeType, id: asset.id)
                        }
                    }
                }
            }
            for remote in remoteAfterSync where deletedDesigns[remote.id.uuidString] == nil {
                if let local = merged[remote.id], local.updatedAt > remote.updatedAt { continue }
                merged[remote.id] = remote
            }
            designs = merged.values.sorted { $0.updatedAt > $1.updatedAt }
            save()
            if let latest = designs.first {
                publish(latest)
            } else {
                sharedDefaults?.removeObject(forKey: WidgetPublication.defaultsKey)
                WidgetCenter.shared.reloadAllTimelines()
            }
            cloudMessage = "Synced \(designs.count) designs."
        } catch {
            cloudMessage = error.localizedDescription
        }
    }
}

struct DesignLibraryView: View {
    @Environment(DesignStore.self) private var store
    @State private var showingNewDesign = false
    @State private var showingTemplates = false
    @State private var showingAccount = false

    var body: some View {
        NavigationStack {
            libraryContent
                .navigationTitle("Widget Studio")
                .toolbar { libraryToolbar }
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
        }
    }

    @ViewBuilder
    private var libraryContent: some View {
        if store.designs.isEmpty {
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
            ForEach(store.designs) { design in
                NavigationLink(value: design.id) {
                    designRow(design)
                }
            }
            .onDelete(perform: store.delete)
        }
        .listStyle(.insetGrouped)
    }

    private func designRow(_ design: WidgetDesignDocument) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hex: "#202633"))
                .frame(width: 54, height: 54)
                .overlay(Image(systemName: "square.grid.2x2.fill").foregroundStyle(.cyan))
            VStack(alignment: .leading, spacing: 4) {
                Text(design.name).font(.headline)
                Text(design.family.rawValue).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ToolbarContentBuilder
    private var libraryToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { showingTemplates = true } label: { Image(systemName: "square.grid.3x3") }
                .accessibilityLabel("Browse templates")
            Button { showingAccount = true } label: { Image(systemName: "person.crop.circle") }
                .accessibilityLabel("Account and cloud sync")
            Button { showingNewDesign = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Create blank widget")
        }
    }

    @ViewBuilder
    private func destination(for id: UUID) -> some View {
        if let design = store.designs.first(where: { $0.id == id }) {
            WidgetEditorView(initialDocument: design) { store.update($0) }
        }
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
                Section { Text("Cloud storage uses the Widget Studio Supabase Free project. Your designs remain available locally; cloud sync requires an account and network access.").font(.footnote).foregroundStyle(.secondary) }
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
                            .fill(Color(hex: "#24263B"))
                            .frame(width: 58, height: 58)
                            .overlay(Image(systemName: icon(for: template.family)).foregroundStyle(.cyan))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(template.title).font(.headline).foregroundStyle(.primary)
                            Text(template.subtitle).font(.caption).foregroundStyle(.secondary)
                            Text(template.family.rawValue).font(.caption2).foregroundStyle(.cyan)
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
