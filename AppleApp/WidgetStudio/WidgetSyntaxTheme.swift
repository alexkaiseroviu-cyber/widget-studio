import SwiftUI
import UIKit

/// WIDGET SYNTAX monochrome wireframe palette with semantic signal colors.
enum WidgetSyntaxTheme {
    static let black = Color(hex: "#050607")
    static let white = Color(hex: "#F5F7F8")
    static let silver = Color(hex: "#A7AFB7")
    static let mutedSilver = Color(hex: "#747D86")
    static let signalRed = Color(hex: "#F04452")
    static let signalGreen = Color(hex: "#35C979")

    // Compatibility aliases for existing editor components.
    static let aqua = silver
    static let primaryAccentText = white
    static let secondaryAccentText = silver

    static let canvas = Color(hex: "#050607")
    static let surface = Color(hex: "#0D0F11")
    static let elevatedSurface = Color(hex: "#15181B")
    static let border = Color(hex: "#343A40")
    static let primaryText = white
    static let secondaryText = silver

    static let positive = signalGreen
    static let negative = signalRed
    static let selectedOutline = silver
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
