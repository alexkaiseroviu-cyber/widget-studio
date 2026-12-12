import Foundation

public struct RGBColor: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public struct HSBColor: Equatable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var brightness: Double

    public init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.brightness = brightness
    }
}

public enum ColorUtilities {
    public static let brandPalette: [String] = [
        "#111318", "#1C2230", "#2A3344", "#FFFFFF", "#E8EEF8",
        "#7DD3FC", "#38BDF8", "#A5B4FC", "#C4B5FD", "#34D399",
        "#F472B6", "#FB7185", "#FBBF24", "#94A3B8"
    ]

    public static func normalizeHex(_ value: String) -> String? {
        var hex = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if hex.hasPrefix("#") == false { hex = "#" + hex }
        guard hex.count == 7, hex.dropFirst().allSatisfy(\.isHexDigit) else { return nil }
        return hex
    }

    public static func rgb(fromHex hex: String) -> RGBColor? {
        guard let normalized = normalizeHex(hex) else { return nil }
        let digits = Array(normalized.dropFirst())
        func channel(_ start: Int) -> Double {
            let value = Int(String(digits[start...start + 1]), radix: 16) ?? 0
            return Double(value) / 255
        }
        return RGBColor(red: channel(0), green: channel(2), blue: channel(4))
    }

    public static func hex(fromRGB rgb: RGBColor) -> String {
        func channel(_ value: Double) -> String {
            let clamped = Int((min(max(value, 0), 1) * 255).rounded())
            return String(format: "%02X", clamped)
        }
        return "#\(channel(rgb.red))\(channel(rgb.green))\(channel(rgb.blue))"
    }

    public static func hsb(fromRGB rgb: RGBColor) -> HSBColor {
        let maxChannel = max(rgb.red, rgb.green, rgb.blue)
        let minChannel = min(rgb.red, rgb.green, rgb.blue)
        let delta = maxChannel - minChannel
        var hue: Double = 0
        if delta != 0 {
            if maxChannel == rgb.red {
                hue = ((rgb.green - rgb.blue) / delta).truncatingRemainder(dividingBy: 6)
            } else if maxChannel == rgb.green {
                hue = (rgb.blue - rgb.red) / delta + 2
            } else {
                hue = (rgb.red - rgb.green) / delta + 4
            }
            hue /= 6
            if hue < 0 { hue += 1 }
        }
        let saturation = maxChannel == 0 ? 0 : delta / maxChannel
        return HSBColor(hue: hue, saturation: saturation, brightness: maxChannel)
    }

    public static func rgb(fromHSB hsb: HSBColor) -> RGBColor {
        let s = min(max(hsb.saturation, 0), 1)
        let v = min(max(hsb.brightness, 0), 1)
        guard hsb.hue.isFinite else {
            return RGBColor(red: v, green: v, blue: v)
        }
        let h = ((hsb.hue.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1)
        guard h.isFinite else {
            return RGBColor(red: v, green: v, blue: v)
        }
        let i = floor(h * 6)
        let f = h * 6 - i
        let p = v * (1 - s)
        let q = v * (1 - f * s)
        let t = v * (1 - (1 - f) * s)
        switch Int(i) % 6 {
        case 0: return RGBColor(red: v, green: t, blue: p)
        case 1: return RGBColor(red: q, green: v, blue: p)
        case 2: return RGBColor(red: p, green: v, blue: t)
        case 3: return RGBColor(red: p, green: q, blue: v)
        case 4: return RGBColor(red: t, green: p, blue: v)
        default: return RGBColor(red: v, green: p, blue: q)
        }
    }

    public static func hex(fromHSB hsb: HSBColor) -> String {
        hex(fromRGB: rgb(fromHSB: hsb))
    }
}
