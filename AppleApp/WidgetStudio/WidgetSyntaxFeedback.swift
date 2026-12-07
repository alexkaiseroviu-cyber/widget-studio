import AudioToolbox
import UIKit

/// Centralized, preference-aware editor feedback. System alert audio is used
/// instead of private sound IDs or bundled recordings.
@MainActor
enum WidgetSyntaxFeedback {
    private static let soundsKey = "widgetsyntax.feedback.sounds"
    private static let hapticsKey = "widgetsyntax.feedback.haptics"

    static var soundsEnabled: Bool {
        UserDefaults.standard.object(forKey: soundsKey) as? Bool ?? true
    }

    static var hapticsEnabled: Bool {
        UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true
    }

    static func selection() {
        guard hapticsEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func lightImpact() {
        guard hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        playSystemAlert()
    }

    static func warning() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
        playSystemAlert()
    }

    static func destructive() {
        if hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        playSystemAlert()
    }

    private static func playSystemAlert() {
        guard soundsEnabled else { return }
        AudioServicesPlayAlertSound(kSystemSoundID_UserPreferredAlert)
    }
}
