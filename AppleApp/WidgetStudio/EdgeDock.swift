import SwiftUI
import WidgetCore

/// Transparent edge dock and notch pill, adapted from the A.V.I.R.A. edge/notch bar design.
/// Attach to the library root so it never covers the editor canvas:
/// `libraryContent.widgetSyntaxEdgeDock()`.
extension View {
    func widgetSyntaxEdgeDock() -> some View {
        modifier(WidgetSyntaxEdgeDock())
    }
}

private struct WidgetSyntaxEdgeDock: ViewModifier {
    private enum Destination: String, Identifiable {
        case newDesign, templates, account, feedback
        var id: String { rawValue }
    }

    @Environment(DesignStore.self) private var store
    @State private var isOpen = false
    @State private var destination: Destination?
    @AppStorage("widgetsyntax.feedback.sounds") private var soundEffectsEnabled = true
    @AppStorage("widgetsyntax.feedback.haptics") private var hapticsEnabled = true

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { pill }
            .overlay(alignment: .leading) { dock }
            .sheet(item: $destination) { sheet(for: $0) }
    }

    private var pill: some View {
        let count = "\(store.designs.count) widgets"
        return Text(store.isCloudSyncing ? "\(count) · syncing" : count)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(WidgetSyntaxTheme.secondaryText)
            .padding(.vertical, 4)
            .accessibilityIdentifier("edge-dock.pill")
    }

    private var dock: some View {
        VStack(spacing: 0) {
            if isOpen {
                button("new", "Dock: new widget", "plus") { destination = .newDesign }
                button("templates", "Dock: templates", "square.grid.3x3") { destination = .templates }
                button("account", "Dock: account and sync", "person.crop.circle") { destination = .account }
                button("feedback", "Dock: feedback", "waveform") { destination = .feedback }
            }
            button("toggle", isOpen ? "Close edge dock" : "Open edge dock", isOpen ? "chevron.compact.left" : "chevron.compact.right") {
                isOpen.toggle()
            }
        }
        .foregroundStyle(WidgetSyntaxTheme.primaryText)
        .shadow(color: .black.opacity(0.7), radius: 3)
    }

    private func button(_ id: String, _ label: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            WidgetSyntaxFeedback.lightImpact()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier("edge-dock.\(id)")
    }

    @ViewBuilder
    private func sheet(for destination: Destination) -> some View {
        switch destination {
        case .newDesign:
            NewDesignSheet { document in store.insert(document) }
        case .templates:
            TemplatePickerSheet { template in store.insert(template.makeDesign()) }
        case .account:
            CloudAccountSheet()
        case .feedback:
            FeedbackPreferencesSheet(
                soundEffectsEnabled: $soundEffectsEnabled,
                hapticsEnabled: $hapticsEnabled
            )
        }
    }
}
