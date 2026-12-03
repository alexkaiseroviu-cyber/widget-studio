import SwiftUI

/// Native, resolution-independent Widget Forge identity mark.
struct WidgetForgeMark: View {
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.13, green: 0.17, blue: 0.24),
                                 Color(red: 0.04, green: 0.06, blue: 0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                        .stroke(Color(red: 0.28, green: 0.34, blue: 0.45), lineWidth: 0.8)
                }

            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height
                let points: [CGPoint] = [
                    CGPoint(x: w * 0.19, y: h * 0.29),
                    CGPoint(x: w * 0.34, y: h * 0.72),
                    CGPoint(x: w * 0.50, y: h * 0.44),
                    CGPoint(x: w * 0.66, y: h * 0.72),
                    CGPoint(x: w * 0.81, y: h * 0.29)
                ]
                Path { path in
                    path.move(to: points[0])
                    path.addLines(points.dropFirst())
                }
                .stroke(
                    LinearGradient(
                        colors: [Color(red: 0.96, green: 0.97, blue: 1.0),
                                 Color(red: 0.66, green: 0.73, blue: 0.86),
                                 Color(red: 0.43, green: 0.55, blue: 0.85)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: max(2, size * 0.075), lineCap: .round, lineJoin: .round)
                )
            }
            .padding(size * 0.12)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct WidgetForgeWordmark: View {
    var body: some View {
        HStack(spacing: 9) {
            WidgetForgeMark(size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("WIDGET")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(Color.primary)
                Text("FORGE")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .tracking(2.5)
                    .foregroundStyle(Color(red: 0.62, green: 0.72, blue: 0.94))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Widget Forge")
    }
}
