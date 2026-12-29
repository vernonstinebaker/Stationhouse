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

/// Layered translucent glass card with dual-hairline borders (matches DESIGN.md & llmchat-mac-settings-ui).
public struct GlassCard<Content: View>: View {
    public let cornerRadius: CGFloat
    public let padding: CGFloat
    @ViewBuilder public let content: () -> Content

    public init(cornerRadius: CGFloat = 16, padding: CGFloat = 16, @ViewBuilder content: @escaping () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.thinMaterial)
                    .shadow(color: .black.opacity(0.06), radius: 10, x: 0, y: 4)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .inset(by: 0.75)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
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
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let maxVal = max(values.max() ?? 1, 1)
            if values.count >= 2 {
                let step = w / CGFloat(values.count - 1)
                let points = values.enumerated().map { idx, val in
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
