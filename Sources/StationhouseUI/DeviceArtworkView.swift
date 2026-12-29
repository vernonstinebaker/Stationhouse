import SwiftUI
import StationhouseKit

/// Realistic, layered 3D-shaded hardware illustrations for Stationhouse device
/// cards — replacing small monochrome SF Symbols with prominent hero artwork.
public struct DeviceArtworkView: View {
    public let kind: DeviceKind
    public let name: String
    public let isOnline: Bool
    public let size: CGFloat

    public init(kind: DeviceKind, name: String = "", isOnline: Bool = true, size: CGFloat = 104) {
        self.kind = kind
        self.name = name
        self.isOnline = isOnline
        self.size = size
    }

    public var body: some View {
        ZStack {
            // Soft ambient floor shadow
            Ellipse()
                .fill(Color.black.opacity(isOnline ? 0.34 : 0.22))
                .frame(width: size * 0.92, height: size * 0.16)
                .blur(radius: 6)
                .offset(y: size * 0.37)

            artwork
                .frame(width: size * 1.25, height: size)
                .opacity(isOnline ? 1.0 : 0.68)
                .saturation(isOnline ? 1.0 : 0.55)
        }
        .frame(width: size * 1.25, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var artwork: some View {
        let lower = name.lowercased()
        switch kind {
        case .computer:
            if lower.contains("mini") || lower.contains("studio") {
                macMiniArtwork
            } else if lower.contains("tower") || lower.contains("desktop") {
                towerArtwork
            } else {
                laptopArtwork
            }
        case .server:
            if lower.contains("spark") || lower.contains("compute") || lower.contains("ai") {
                computeCubeArtwork
            } else {
                towerArtwork
            }
        case .singleBoardComputer:
            sbcArtwork
        case .phone:
            iphoneArtwork
        case .tablet:
            ipadArtwork
        case .nas:
            nasArtwork
        case .router:
            routerArtwork
        case .hub, .accessPoint:
            accessPointArtwork
        case .bluetoothController, .smartHome:
            gatewayHubArtwork
        case .appleTV, .mediaPlayer:
            tvArtwork
        case .homePod, .smartSpeaker:
            speakerArtwork
        case .light:
            lampArtwork
        case .sensor:
            sensorArtwork
        case .appliance:
            if lower.contains("fridge") || lower.contains("refrigerator") {
                fridgeArtwork
            } else {
                applianceArtwork
            }
        case .unknown:
            genericNodeArtwork
        }
    }

    // MARK: - Laptop (MacBook-style)
    private var laptopArtwork: some View {
        VStack(spacing: 0) {
            ZStack {
                // Lid frame
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
                // Screen wallpaper
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LinearGradient(
                        colors: isOnline
                            ? [Color(red: 0.07, green: 0.14, blue: 0.22), Color(red: 0.16, green: 0.42, blue: 0.48), Color(red: 0.08, green: 0.10, blue: 0.16)]
                            : [Color(white: 0.10), Color(white: 0.06)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay {
                        if isOnline {
                            WaveHighlightShape()
                                .fill(Color.white.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                    .padding(4)
            }
            .frame(width: size * 0.90, height: size * 0.56)

            // Hinge & base deck
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.34), Color(white: 0.22)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 1.12, height: size * 0.075)
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black.opacity(0.45)).frame(width: size * 0.22, height: 2.5)
                }
        }
    }

    // MARK: - Mac mini
    private var macMiniArtwork: some View {
        VStack(spacing: 0) {
            // Top chamfered plate
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.62)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.86, height: size * 0.24)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .offset(y: size * 0.09)
                .zIndex(1)
            // Side body
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.58), Color(white: 0.34), Color(white: 0.24)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.86, height: size * 0.24)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(isOnline ? Color(red: 0.24, green: 0.90, blue: 0.62) : Color(white: 0.4))
                        .frame(width: 5, height: 5)
                        .shadow(color: isOnline ? Color.green.opacity(0.7) : .clear, radius: 3)
                        .padding(8)
                }
        }
    }

    // MARK: - Server Tower
    private var towerArtwork: some View {
        HStack(spacing: 0) {
            // Front bezel
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.26), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.36, height: size * 0.78)
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(isOnline ? Color(red: 0.22, green: 0.88, blue: 0.58) : Color(white: 0.35))
                        .frame(width: 5, height: 5)
                        .padding(6)
                }
                .overlay {
                    VStack(spacing: 4) {
                        Spacer()
                        ForEach(0..<4, id: \.self) { _ in
                            Capsule().fill(Color.black.opacity(0.55)).frame(width: size * 0.24, height: 2.5)
                        }
                    }.padding(.bottom, 10)
                }
            // Side panel with depth gradient
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.24, height: size * 0.74)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .offset(x: -4, y: 2)
        }
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }

    // MARK: - AI Compute Cube / DGX Spark
    private var computeCubeArtwork: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.28, green: 0.31, blue: 0.36), Color(red: 0.12, green: 0.14, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.76, height: size * 0.44)
            .overlay {
                // Fine metallic mesh vents
                HStack(spacing: 3) {
                    ForEach(0..<10, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 3, height: size * 0.24)
                    }
                }
            }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.72, blue: 0.42), Color(red: 0.62, green: 0.48, blue: 0.22)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.66, height: 3)
                    .padding(.top, 5)
            }
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(isOnline ? Color(red: 0.18, green: 0.90, blue: 0.74) : .gray)
                    .frame(width: 6, height: 6)
                    .shadow(color: isOnline ? Color.teal.opacity(0.9) : .clear, radius: 5)
                    .padding(8)
            }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
    }

    // MARK: - SBC / Raspberry Pi with Antenna
    private var sbcArtwork: some View {
        HStack(alignment: .bottom, spacing: 2) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.72, height: size * 0.34)
                .overlay {
                    HStack(spacing: 3) {
                        ForEach(0..<9, id: \.self) { _ in
                            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 2.5, height: size * 0.24)
                        }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 1).fill(Color.blue.opacity(0.8)).frame(width: 8, height: 6)
                        RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.35)).frame(width: 8, height: 6)
                    }
                    .padding(5)
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            // Vertical gold SMA antenna
            VStack(spacing: 0) {
                Capsule()
                    .fill(Color(white: 0.16))
                    .frame(width: 6, height: size * 0.44)
                Rectangle()
                    .fill(Color(red: 0.85, green: 0.68, blue: 0.28))
                    .frame(width: 6, height: 6)
            }
        }
    }

    // MARK: - iPhone
    private var iphoneArtwork: some View {
        HStack(spacing: 6) {
            // Front display
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.18, blue: 0.30), Color(red: 0.20, green: 0.42, blue: 0.56)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.34, height: size * 0.70)
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black).frame(width: 14, height: 4).padding(.top, 4)
                }
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(0.38), lineWidth: 1.5))
            // Back titanium + camera island
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.26, green: 0.29, blue: 0.35), Color(red: 0.15, green: 0.17, blue: 0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.34, height: size * 0.70)
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 14, height: 14)
                        .overlay {
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: -3, y: -3)
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: -3, y: 3)
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: 3, y: 0)
                        }
                        .padding(4)
                }
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5))
        }
    }

    // MARK: - iPad
    private var ipadArtwork: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.24, blue: 0.38), Color(red: 0.24, green: 0.50, blue: 0.58)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.76, height: size * 0.54)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(white: 0.78), lineWidth: 3))
    }

    // MARK: - NAS (4-Bay)
    private var nasArtwork: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.68, height: size * 0.60)
            .overlay {
                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(white: 0.16))
                            .frame(width: size * 0.11, height: size * 0.42)
                            .overlay(alignment: .top) {
                                Circle()
                                    .fill(isOnline ? (i == 1 ? Color.orange : Color.green) : .gray)
                                    .frame(width: 3.5, height: 3.5)
                                    .padding(.top, 4)
                            }
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
    }

    // MARK: - Router (Rackmount 1U)
    private var routerArtwork: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.90), Color(white: 0.68)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.98, height: size * 0.22)
            .overlay {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(white: 0.14))
                        .frame(width: size * 0.16, height: size * 0.10)
                    HStack(spacing: 2.5) {
                        ForEach(0..<8, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1).fill(Color(white: 0.15)).frame(width: 5, height: 6)
                        }
                    }
                    Spacer()
                    Circle()
                        .fill(isOnline ? Color.green : .gray)
                        .frame(width: 4.5, height: 4.5)
                }
                .padding(.horizontal, 8)
            }
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
    }

    // MARK: - Access Point Puck
    private var accessPointArtwork: some View {
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.94), Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.74, height: size * 0.24)
            Capsule()
                .strokeBorder(isOnline ? Color(red: 0.18, green: 0.72, blue: 0.98) : Color.gray.opacity(0.5), lineWidth: 2.5)
                .frame(width: size * 0.34, height: size * 0.08)
                .shadow(color: isOnline ? Color.cyan.opacity(0.8) : .clear, radius: 5)
        }
    }

    // MARK: - Smart Home Gateway Hub
    private var gatewayHubArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.76)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.62, height: size * 0.34)
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
            Capsule()
                .fill(isOnline ? Color(red: 0.18, green: 0.85, blue: 0.76) : .gray)
                .frame(width: size * 0.22, height: 4)
                .shadow(color: isOnline ? Color.teal.opacity(0.9) : .clear, radius: 5)
        }
    }

    // MARK: - Framed TV / Apple TV
    private var tvArtwork: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(LinearGradient(
                colors: isOnline
                    ? [Color(red: 0.76, green: 0.56, blue: 0.38), Color(red: 0.26, green: 0.30, blue: 0.42), Color(red: 0.14, green: 0.16, blue: 0.22)]
                    : [Color(white: 0.16), Color(white: 0.08)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            .frame(width: size * 0.96, height: size * 0.56)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(red: 0.72, green: 0.62, blue: 0.50), lineWidth: 3))
    }

    // MARK: - Smart Speaker / HomePod
    private var speakerArtwork: some View {
        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.48, height: size * 0.54)
            .overlay(alignment: .top) {
                Ellipse()
                    .fill(isOnline ? Color(red: 0.95, green: 0.72, blue: 0.48).opacity(0.75) : Color(white: 0.22))
                    .frame(width: size * 0.30, height: size * 0.08)
                    .padding(.top, 5)
            }
            .overlay(RoundedRectangle(cornerRadius: size * 0.26).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: - Smart Lamp
    private var lampArtwork: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(RadialGradient(
                    colors: isOnline ? [Color(red: 1.0, green: 0.95, blue: 0.72), Color(red: 0.98, green: 0.74, blue: 0.26)] : [Color(white: 0.5), Color(white: 0.3)],
                    center: .center, startRadius: 4, endRadius: size * 0.24
                ))
                .frame(width: size * 0.42, height: size * 0.42)
                .shadow(color: isOnline ? Color.yellow.opacity(0.55) : .clear, radius: 12)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.70), Color(white: 0.40)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.18, height: size * 0.16)
        }
    }

    // MARK: - Climate Sensor / Thermostat
    private var sensorArtwork: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.58, height: size * 0.58)
            .overlay {
                Text("22°")
                    .font(.system(size: size * 0.20, weight: .light, design: .rounded))
                    .foregroundStyle(isOnline ? Color.white : Color.white.opacity(0.4))
            }
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.30), lineWidth: 1.5))
    }

    // MARK: - Smart Fridge
    private var fridgeArtwork: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.84), Color(white: 0.56)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.44, height: size * 0.74)
            .overlay {
                Rectangle().fill(Color.black.opacity(0.28)).frame(height: 1.5).offset(y: -size * 0.04)
            }
            .overlay(alignment: .trailing) {
                VStack(spacing: 14) {
                    Capsule().fill(Color.white.opacity(0.75)).frame(width: 3, height: 14)
                    Capsule().fill(Color.white.opacity(0.75)).frame(width: 3, height: 18)
                }.padding(.trailing, 7)
            }
    }

    // MARK: - Smart Appliance
    private var applianceArtwork: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.54, height: size * 0.62)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.65)).frame(width: size * 0.26, height: 10).padding(.top, 10)
            }
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
    }

    // MARK: - Generic Node
    private var genericNodeArtwork: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.14)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.64, height: size * 0.42)
            .overlay(Circle().fill(isOnline ? Color.teal : .gray).frame(width: 10, height: 10))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
    }
}

private struct WaveHighlightShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height * 0.65))
        path.addCurve(
            to: CGPoint(x: rect.width, y: rect.height * 0.30),
            control1: CGPoint(x: rect.width * 0.35, y: rect.height * 0.15),
            control2: CGPoint(x: rect.width * 0.65, y: rect.height * 0.85)
        )
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}
