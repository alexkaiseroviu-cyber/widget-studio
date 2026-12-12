import Foundation

public enum TypographyRendering {
    public static func transformedText(_ text: String, transform: TextTransform) -> String {
        switch transform {
        case .none: return text
        case .uppercase: return text.uppercased()
        case .lowercase: return text.lowercased()
        case .capitalized: return text.capitalized
        }
    }

    public static func resolvedLineLimit(_ style: ElementStyle) -> Int? {
        style.lineLimit
    }

    public static func resolvedMinimumScaleFactor(_ style: ElementStyle) -> Double {
        min(max(style.minimumScaleFactor, 0.1), 1)
    }

    public static func resolvedLetterSpacing(_ style: ElementStyle) -> Double {
        style.letterSpacing
    }

    public static func resolvedLineHeightMultiple(_ style: ElementStyle) -> Double {
        // SwiftUI/WidgetKit lineSpacing only supports additional leading (>= 1.0).
        min(max(style.lineHeightMultiple, 1), 4)
    }
}
