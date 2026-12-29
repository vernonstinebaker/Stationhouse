import SwiftUI
import StationhouseKit

public enum StationhousePalette {
    /// Signal Teal accent — calm, architectural, high-contrast in Light and Dark.
    public static let accent = Color(red: 0.09, green: 0.56, blue: 0.52)
    public static let accentBright = Color(red: 0.18, green: 0.77, blue: 0.71)

    public static func statusColor(for reachability: DeviceReachability) -> Color {
        switch reachability {
        case .online: Color(red: 0.12, green: 0.69, blue: 0.43)
        case .sleeping: Color(red: 0.88, green: 0.56, blue: 0.08)
        case .offline: Color(red: 0.86, green: 0.24, blue: 0.24)
        case .unknown: .secondary
        }
    }

    public static func siteColor(for connectivity: SiteConnectivity) -> Color {
        switch connectivity {
        case .online: Color(red: 0.12, green: 0.69, blue: 0.43)
        case .dormant: Color(red: 0.42, green: 0.50, blue: 0.59)
        case .offline: Color(red: 0.86, green: 0.24, blue: 0.24)
        }
    }

    public static func aiHealthColor(for health: LocalAIHealth) -> Color {
        switch health {
        case .healthy: Color(red: 0.12, green: 0.69, blue: 0.43)
        case .degraded: Color(red: 0.88, green: 0.56, blue: 0.08)
        case .unreachable: Color(red: 0.86, green: 0.24, blue: 0.24)
        case .unknown: .secondary
        }
    }

    public static var windowBackground: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(uiColor: .systemGroupedBackground)
        #endif
    }
}

/// Atmospheric dusk mountain twilight canvas (matches the TailDeck glass aesthetic
/// without bundling any external copyrighted wallpaper images).
public struct DuskAtmosphereBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    public init() {}

    public var body: some View {
        ZStack {
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.16, green: 0.13, blue: 0.24), // deep twilight plum
                        Color(red: 0.28, green: 0.19, blue: 0.28), // dusty violet
                        Color(red: 0.44, green: 0.28, blue: 0.30), // warm dusk rose
                        Color(red: 0.22, green: 0.15, blue: 0.25)  // evening floor
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                // Warm horizon glow behind right ridge
                RadialGradient(
                    colors: [
                        Color(red: 0.90, green: 0.62, blue: 0.42).opacity(0.32),
                        Color(red: 0.68, green: 0.38, blue: 0.48).opacity(0.14),
                        .clear
                    ],
                    center: UnitPoint(x: 0.68, y: 0.72),
                    startRadius: 20,
                    endRadius: 560
                )
                // Layered translucent mountain silhouettes
                Canvas { ctx, size in
                    let w = size.width
                    let h = size.height

                    var backRidge = Path()
                    backRidge.move(to: CGPoint(x: 0, y: h * 0.78))
                    backRidge.addCurve(to: CGPoint(x: w * 0.34, y: h * 0.66), control1: CGPoint(x: w * 0.14, y: h * 0.74), control2: CGPoint(x: w * 0.22, y: h * 0.62))
                    backRidge.addCurve(to: CGPoint(x: w * 0.72, y: h * 0.72), control1: CGPoint(x: w * 0.48, y: h * 0.72), control2: CGPoint(x: w * 0.58, y: h * 0.66))
                    backRidge.addCurve(to: CGPoint(x: w, y: h * 0.60), control1: CGPoint(x: w * 0.84, y: h * 0.76), control2: CGPoint(x: w * 0.92, y: h * 0.64))
                    backRidge.addLine(to: CGPoint(x: w, y: h))
                    backRidge.addLine(to: CGPoint(x: 0, y: h))
                    backRidge.closeSubpath()
                    ctx.fill(backRidge, with: .color(Color(red: 0.14, green: 0.10, blue: 0.19).opacity(0.42)))

                    var frontRidge = Path()
                    frontRidge.move(to: CGPoint(x: 0, y: h * 0.86))
                    frontRidge.addCurve(to: CGPoint(x: w * 0.42, y: h * 0.80), control1: CGPoint(x: w * 0.18, y: h * 0.78), control2: CGPoint(x: w * 0.30, y: h * 0.84))
                    frontRidge.addCurve(to: CGPoint(x: w * 0.82, y: h * 0.76), control1: CGPoint(x: w * 0.56, y: h * 0.74), control2: CGPoint(x: w * 0.68, y: h * 0.82))
                    frontRidge.addLine(to: CGPoint(x: w, y: h * 0.79))
                    frontRidge.addLine(to: CGPoint(x: w, y: h))
                    frontRidge.addLine(to: CGPoint(x: 0, y: h))
                    frontRidge.closeSubpath()
                    ctx.fill(frontRidge, with: .color(Color(red: 0.10, green: 0.08, blue: 0.15).opacity(0.56)))
                }
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.95, blue: 0.97),
                        Color(red: 0.90, green: 0.93, blue: 0.96),
                        Color(red: 0.96, green: 0.94, blue: 0.93)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
        .ignoresSafeArea()
    }
}

/// Layered translucent glass card with dual-hairline borders (matches DESIGN.md & llmchat-mac-settings-ui).
public struct GlassCard<Content: View>: View {
    public let cornerRadius: CGFloat
    public let padding: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder public let content: () -> Content

    public init(cornerRadius: CGFloat = 18, padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(colorScheme == .dark
                          ? AnyShapeStyle(Color(red: 0.16, green: 0.12, blue: 0.20).opacity(0.56))
                          : AnyShapeStyle(Color.white.opacity(0.72)))
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.24 : 0.07), radius: 14, x: 0, y: 6)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.18) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .inset(by: 0.75)
                    .strokeBorder(Color.black.opacity(colorScheme == .dark ? 0.16 : 0.06), lineWidth: 0.5)
            }
    }
}

public struct SectionMicroLabel: View {
    public let title: String
    public let systemImage: String?

    public init(_ title: String, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .bold))
            }
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(0.65)
        }
        .foregroundStyle(.secondary)
    }
}

public struct StatusDot: View {
    public let color: Color
    public let size: CGFloat
    public let glow: Bool

    public init(color: Color, size: CGFloat = 8, glow: Bool = false) {
        self.color = color
        self.size = size
        self.glow = glow
    }

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: glow ? color.opacity(0.55) : .clear, radius: glow ? 4 : 0)
            .accessibilityHidden(true)
    }
}

public struct StatusPill: View {
    public let text: String
    public let color: Color
    public let showDot: Bool

    public init(_ text: String, color: Color, showDot: Bool = true) {
        self.text = text
        self.color = color
        self.showDot = showDot
    }

    public var body: some View {
        HStack(spacing: 5) {
            if showDot {
                StatusDot(color: color, size: 6, glow: false)
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
    }
}

public struct TagBadge: View {
    public let text: String
    public var tint: Color = .secondary

    public init(_ text: String, tint: Color = .secondary) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .tracking(0.45)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.10), in: Capsule())
    }
}

public struct KPIStatCard: View {
    public let title: String
    public let value: String
    public let subtitle: String
    public let systemImage: String
    public let tint: Color

    public init(title: String, value: String, subtitle: String, systemImage: String, tint: Color = StationhousePalette.accent) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        GlassCard(cornerRadius: 14, padding: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: 26, height: 26)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Spacer()
                }
                Text(value)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value), \(subtitle)")
    }
}

public struct SparklineView: View {
    public let values: [Double]
    public let strokeColor: Color
    public let height: CGFloat

    public init(values: [Double], strokeColor: Color = StationhousePalette.accentBright, height: CGFloat = 34) {
        self.values = values
        self.strokeColor = strokeColor
        self.height = height
    }

    public var body: some View {
        let displayValues: [Double] = {
            guard values.count > 64 else { return values }
            let samples = values.enumerated().map {
                TrafficSample(timestamp: Date(timeIntervalSince1970: Double($0.offset)), rxBytesPerSecond: $0.element, txBytesPerSecond: 0)
            }
            return SparklineDownsampler.downsample(samples, maxPoints: 64).map(\.rxBytesPerSecond)
        }()
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let maxVal = max(displayValues.max() ?? 1, 1)
            if displayValues.count >= 2 {
                let step = w / CGFloat(displayValues.count - 1)
                let points = displayValues.enumerated().map { idx, val in
                    CGPoint(x: CGFloat(idx) * step, y: h - (CGFloat(val / maxVal) * (h - 4)) - 2)
                }

                Path { path in
                    path.move(to: CGPoint(x: 0, y: h))
                    for pt in points { path.addLine(to: pt) }
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [strokeColor.opacity(0.28), strokeColor.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    path.move(to: points[0])
                    for pt in points.dropFirst() { path.addLine(to: pt) }
                }
                .stroke(strokeColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            } else {
                Rectangle()
                    .fill(Color.primary.opacity(0.06))
                    .frame(height: 1)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
