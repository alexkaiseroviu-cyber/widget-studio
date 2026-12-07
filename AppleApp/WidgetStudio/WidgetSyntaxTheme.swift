import SwiftUI
import UIKit

/// Semantic WIDGET SYNTAX color tokens. Dynamic surface colors follow the
/// system appearance; brand accents remain stable across light and dark mode.
enum WidgetSyntaxTheme {
    static let violet = Color(hex: "#6C63FF")
    static let coral = Color(hex: "#FF6B5E")
    static let aqua = Color(hex: "#39D6C5")
    static let deepIndigo = Color(hex: "#29234F")
    static let warmIvory = Color(hex: "#FFF8EF")

    static let canvas = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#181433")
            : UIColor(hex: "#FFF8EF")
    })
    static let surface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#29234F")
            : UIColor(hex: "#FFFFFF")
    })
    static let elevatedSurface = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#342D61")
            : UIColor(hex: "#F5EDE0")
    })
    static let border = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#403875")
            : UIColor(hex: "#E6DDD0")
    })
    static let primaryText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#FFF8EF")
            : UIColor(hex: "#29234F")
    })
    static let secondaryText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#C2BBE0")
            : UIColor(hex: "#5B5482")
    })
    static let primaryAccentText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#8F88FF")
            : UIColor(hex: "#534AE8")
    })
    static let secondaryAccentText = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(hex: "#39D6C5")
            : UIColor(hex: "#0D6E64")
    })
}

private extension UIColor {
    convenience init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}

private extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}
