import SwiftUI
import WidgetCore

private enum DevicePreviewEnvironment: String, CaseIterable, Identifiable {
    case homeScreen = "Home Screen"
    case lockScreen = "Lock Screen"
    case standby = "StandBy"

    var id: String { rawValue }

    func families(for device: DevicePreviewDevice) -> [WidgetFamily] {
        switch self {
        case .homeScreen:
            return device == .iPad
                ? [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
                : [.systemSmall, .systemMedium, .systemLarge]
        case .lockScreen:
            return [.accessoryInline, .accessoryCircular, .accessoryRectangular]
        case .standby:
            return [.systemSmall, .systemMedium]
        }
    }
}

private enum DevicePreviewDevice: String, CaseIterable, Identifiable {
    case iPhone
    case iPad
    var id: String { rawValue }
}

struct WidgetDevicePreviewStudio: View {
    @Environment(\.dismiss) private var dismiss
    @State private var environment: DevicePreviewEnvironment = .homeScreen
    @State private var device: DevicePreviewDevice = .iPhone
    @State private var family: WidgetFamily
    let document: WidgetDesignDocument

    init(document: WidgetDesignDocument) {
        self.document = document
        _family = State(initialValue: document.family)
    }

    private var previewDocument: WidgetDesignDocument {
        var copy = document
        copy.family = family
        return copy
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Device", selection: $device) {
                        ForEach(DevicePreviewDevice.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("device-preview-device")

                    Picker("Environment", selection: $environment) {
                        ForEach(DevicePreviewEnvironment.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("device-preview-environment")

                    HStack {
                        Label("WIDGET SIZE", systemImage: "square.dashed")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(WidgetSyntaxTheme.secondaryText)
                        Spacer()
                        Picker("Widget size", selection: $family) {
                            ForEach(environment.families(for: device), id: \.rawValue) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .tint(WidgetSyntaxTheme.primaryAccentText)
                        .accessibilityIdentifier("device-preview-family")
                    }
                }
                .padding(.horizontal, 20)

                GeometryReader { geometry in
                    let maxWidth = min(geometry.size.width - 36, device == .iPhone ? 330 : 520)
                    let maxHeight = geometry.size.height - 12
                    let mockupHeight = device == .iPhone ? min(maxHeight, 620) : min(maxHeight, maxWidth * 0.72)
                    DeviceMockupFrame(device: device) {
                        previewSurface
                    }
                    .frame(width: maxWidth, height: mockupHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 8)

                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                    Text("Visual approximation. Final spacing, tinting and system behavior are controlled by iOS WidgetKit.")
                }
                .font(.caption2)
                .foregroundStyle(WidgetSyntaxTheme.secondaryText)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .padding(.top, 12)
            .background(WidgetSyntaxTheme.canvas.ignoresSafeArea())
            .navigationTitle("Device Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("device-preview-close")
                }
            }
            .onChange(of: environment) { _, next in
                family = next.families(for: device).first ?? .systemSmall
            }
            .onChange(of: device) { _, next in
                let available = environment.families(for: next)
                if !available.contains(family) {
                    family = available.first ?? .systemSmall
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var previewSurface: some View {
        switch environment {
        case .homeScreen:
            homeScreen
        case .lockScreen:
            lockScreen
        case .standby:
            standbyScreen
        }
    }

    private var widgetArtwork: some View {
        WidgetCanvas(
            document: .constant(previewDocument),
            selectedID: .constant(nil),
            selectedIDs: .constant([]),
            multiSelectionEnabled: false,
            cornerRadius: CGFloat(family.previewCornerRadius),
            onGestureBegin: {}
        )
        .aspectRatio(CGFloat(family.previewAspectRatio), contentMode: .fit)
        .allowsHitTesting(false)
        .accessibilityIdentifier("device-preview-widget")
    }

    private var homeScreen: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: "#202428"), Color(hex: "#0D0F11"), Color(hex: "#050607")],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(spacing: 0) {
                HStack {
                    Text("9:41").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Image(systemName: "cellularbars")
                    Image(systemName: "wifi")
                    Image(systemName: "battery.100percent")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.top, 18)

                VStack(spacing: 5) {
                    Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.82))
                    Text("9:41")
                        .font(.system(size: 58, weight: .light, design: .rounded))
                        .foregroundStyle(.white)
                }
                .padding(.top, 24)

                widgetArtwork
                    .padding(.horizontal, 18)
                    .padding(.top, 18)

                Spacer(minLength: 14)
                appIconGrid
                    .padding(.horizontal, 22)
                HStack(spacing: 18) {
                    appIcon("phone.fill", color: "#A7AFB7")
                    appIcon("envelope.fill", color: "#A7AFB7")
                    appIcon("safari.fill", color: "#A7AFB7")
                    appIcon("music.note", color: "#A7AFB7")
                }
                .padding(12)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
            }
        }
    }

    private var lockScreen: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#1B1F23"), Color(hex: "#0D0F11"), Color(hex: "#050607")], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                HStack {
                    Text("9:41")
                    Spacer()
                    Image(systemName: "lock.fill")
                    Spacer()
                    Text("•••")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 26)
                .padding(.top, 22)

                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.top, 34)
                Text("9:41")
                    .font(.system(size: 76, weight: .thin, design: .rounded))
                    .foregroundStyle(.white)

                widgetArtwork
                    .padding(.horizontal, 26)
                    .padding(.top, 20)

                Spacer()
                HStack {
                    Image(systemName: "flashlight.fill")
                    Spacer()
                    Image(systemName: "camera.fill")
                }
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 34)
                .padding(.bottom, 26)
            }
        }
    }

    private var standbyScreen: some View {
        ZStack {
            Color.black
            HStack(spacing: 14) {
                VStack(spacing: 8) {
                    Text(Date.now.formatted(.dateTime.hour().minute()))
                        .font(.system(size: 54, weight: .light, design: .rounded))
                        .foregroundStyle(WidgetSyntaxTheme.primaryText)
                    Text(Date.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(hex: "#111417"), in: RoundedRectangle(cornerRadius: 22))

                widgetArtwork
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(16)
        }
    }

    private var appIconGrid: some View {
        VStack(spacing: 16) {
            HStack {
                appIcon("calendar", color: "#A7AFB7")
                appIcon("photo.fill", color: "#A7AFB7")
                appIcon("map.fill", color: "#A7AFB7")
                appIcon("clock.fill", color: "#A7AFB7")
            }
            HStack {
                appIcon("gearshape.fill", color: "#A7AFB7")
                appIcon("folder.fill", color: "#A7AFB7")
                appIcon("cloud.fill", color: "#A7AFB7")
                appIcon("chart.bar.fill", color: "#A7AFB7")
            }
        }
    }

    private func appIcon(_ symbol: String, color: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(Color(hex: color), in: RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity)
    }
}

private struct DeviceMockupFrame<Content: View>: View {
    let device: DevicePreviewDevice
    let content: Content

    init(device: DevicePreviewDevice, @ViewBuilder content: () -> Content) {
        self.device = device
        self.content = content()
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: device == .iPhone ? 42 : 30)
                .fill(Color(hex: "#050607"))
                .overlay {
                    RoundedRectangle(cornerRadius: device == .iPhone ? 42 : 30)
                        .stroke(WidgetSyntaxTheme.silver.opacity(0.55), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 24, y: 12)

            content
                .clipShape(RoundedRectangle(cornerRadius: device == .iPhone ? 34 : 22))
                .padding(device == .iPhone ? 9 : 8)

            if device == .iPhone {
                VStack {
                    Capsule()
                        .fill(Color.black)
                        .frame(width: 94, height: 26)
                        .padding(.top, 13)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if device == .iPhone {
                Capsule().fill(.white.opacity(0.8)).frame(width: 104, height: 4).padding(.bottom, 13)
            }
        }
    }
}

private extension Color {
    init(hex: String) {
        let value = UInt64(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
        self.init(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255, opacity: 1)
    }
}
