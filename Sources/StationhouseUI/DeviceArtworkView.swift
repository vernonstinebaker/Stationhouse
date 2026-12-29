import SwiftUI
import StationhouseKit

/// Realistic, layered 3D-shaded hardware illustrations for all 31 specific
/// `DeviceArtworkProfile` hardware silhouettes — matched via `DeviceArtworkMatcher`.
public struct DeviceArtworkView: View {
    public let kind: DeviceKind
    public let name: String
    public let hardware: String?
    public let isOnline: Bool
    public let size: CGFloat

    public init(kind: DeviceKind, name: String = "", hardware: String? = nil, isOnline: Bool = true, size: CGFloat = 104) {
        self.kind = kind
        self.name = name
        self.hardware = hardware
        self.isOnline = isOnline
        self.size = size
    }

    public var resolvedProfile: DeviceArtworkProfile {
        DeviceArtworkMatcher.profile(name: name, hardware: hardware, kind: kind)
    }

    public var body: some View {
        ZStack {
            Ellipse()
                .fill(Color.black.opacity(isOnline ? 0.34 : 0.22))
                .frame(width: size * 0.92, height: size * 0.16)
                .blur(radius: 6)
                .offset(y: size * 0.37)

            artwork(for: resolvedProfile)
                .frame(width: size * 1.25, height: size)
                .opacity(isOnline ? 1.0 : 0.68)
                .saturation(isOnline ? 1.0 : 0.55)
        }
        .frame(width: size * 1.25, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func artwork(for profile: DeviceArtworkProfile) -> some View {
        switch profile {
        case .macBookPro: macBookArtwork(isAir: false)
        case .macBookAir: macBookArtwork(isAir: true)
        case .macMini: macMiniArtwork
        case .macStudio: macStudioArtwork
        case .iMac: iMacArtwork
        case .dgxSpark: dgxSparkArtwork
        case .linuxTower: towerArtwork
        case .cloudVPS: cloudVPSArtwork
        case .raspberryPi: raspberryPiArtwork
        case .orangePiRadxa: orangePiArtwork
        case .iphone: iphoneArtwork
        case .ipad: ipadArtwork
        case .synologyNAS: nasArtwork(isSilver: false)
        case .terraMasterNAS: nasArtwork(isSilver: true)
        case .unifiGateway: unifiGatewayArtwork
        case .wifiRouter: wifiRouterArtwork
        case .accessPoint: accessPointArtwork
        case .networkSwitch: networkSwitchArtwork
        case .appleTV: appleTVArtwork
        case .frameTV: frameTVArtwork
        case .homePodMini: homePodMiniArtwork
        case .smartSpeaker: smartSpeakerArtwork
        case .xiaomiGateway: xiaomiGatewayArtwork
        case .climateSensor: climateSensorArtwork
        case .smartLamp: lampArtwork
        case .smartFridge: fridgeArtwork
        case .microwave: microwaveArtwork
        case .airFryer: airFryerArtwork
        case .printer3D: printer3DArtwork
        case .laserPrinter: laserPrinterArtwork
        case .genericNode: genericNodeArtwork
        }
    }

    // MARK: - Laptops
    private func macBookArtwork(isAir: Bool) -> some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: isAir ? 6 : 7, style: .continuous)
                    .fill(LinearGradient(
                        colors: isAir ? [Color(white: 0.78), Color(white: 0.52)] : [Color(white: 0.24), Color(white: 0.08)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay(RoundedRectangle(cornerRadius: isAir ? 6 : 7, style: .continuous).strokeBorder(Color.white.opacity(isAir ? 0.5 : 0.28), lineWidth: 1))
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LinearGradient(
                        colors: isOnline
                            ? (isAir
                                ? [Color(red: 0.16, green: 0.28, blue: 0.44), Color(red: 0.26, green: 0.54, blue: 0.64), Color(red: 0.18, green: 0.24, blue: 0.36)]
                                : [Color(red: 0.06, green: 0.10, blue: 0.18), Color(red: 0.16, green: 0.42, blue: 0.48), Color(red: 0.06, green: 0.08, blue: 0.12)])
                            : [Color(white: 0.10), Color(white: 0.06)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .overlay {
                        if isOnline {
                            WaveHighlightShape()
                                .fill(Color.white.opacity(isAir ? 0.18 : 0.12))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                    .overlay(alignment: .top) {
                        if !isAir {
                            RoundedRectangle(cornerRadius: 1.5).fill(Color.black).frame(width: size * 0.16, height: 3.5)
                        }
                    }
                    .padding(isAir ? 3.5 : 4)
            }
            .frame(width: size * (isAir ? 0.86 : 0.92), height: size * (isAir ? 0.52 : 0.58))

            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(LinearGradient(
                    colors: isAir ? [Color(white: 0.86), Color(white: 0.58)] : [Color(white: 0.44), Color(white: 0.18)],
                    startPoint: .top, endPoint: .bottom
                ))
                .frame(width: size * (isAir ? 1.06 : 1.14), height: size * (isAir ? 0.055 : 0.08))
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black.opacity(0.45)).frame(width: size * 0.22, height: 2)
                }
        }
    }

    // MARK: - Desktops
    private var macMiniArtwork: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.88), Color(white: 0.64)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.84, height: size * 0.22)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
                .offset(y: size * 0.08)
                .zIndex(1)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.58), Color(white: 0.34), Color(white: 0.24)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.84, height: size * 0.22)
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(isOnline ? Color(red: 0.24, green: 0.90, blue: 0.62) : Color(white: 0.4))
                        .frame(width: 5, height: 5).shadow(color: isOnline ? .green.opacity(0.7) : .clear, radius: 3).padding(8)
                }
        }
    }

    private var macStudioArtwork: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.76, height: size * 0.16)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                .offset(y: size * 0.06)
                .zIndex(1)
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.78), Color(white: 0.54), Color(white: 0.44)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.76, height: size * 0.42)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 8) {
                        Capsule().fill(Color.black.opacity(0.55)).frame(width: 4, height: 7)
                        Capsule().fill(Color.black.opacity(0.55)).frame(width: 4, height: 7)
                        RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.55)).frame(width: 10, height: 3.5)
                        Spacer()
                        Circle().fill(isOnline ? Color.green : .gray).frame(width: 4.5, height: 4.5)
                    }
                    .padding(.horizontal, 12).padding(.bottom, 10)
                }
        }
    }

    private var iMacArtwork: some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.64, blue: 0.72), Color(red: 0.28, green: 0.48, blue: 0.58)], startPoint: .top, endPoint: .bottom))
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(LinearGradient(colors: isOnline ? [Color(red: 0.12, green: 0.24, blue: 0.36), Color(red: 0.24, green: 0.58, blue: 0.64)] : [Color(white: 0.12), Color(white: 0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .padding(3)
                    Rectangle().fill(Color.clear).frame(height: size * 0.09)
                }
            }
            .frame(width: size * 0.88, height: size * 0.58)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
            Rectangle()
                .fill(LinearGradient(colors: [Color(white: 0.84), Color(white: 0.60)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.18, height: size * 0.14)
            Capsule()
                .fill(Color(white: 0.78))
                .frame(width: size * 0.34, height: 4)
        }
    }

    // MARK: - Servers & SBCs
    private var dgxSparkArtwork: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.32, blue: 0.36), Color(red: 0.12, green: 0.14, blue: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.78, height: size * 0.44)
            .overlay {
                HStack(spacing: 3) {
                    ForEach(0..<11, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.48)).frame(width: 2.5, height: size * 0.24)
                    }
                }
            }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.90, green: 0.76, blue: 0.44), Color(red: 0.64, green: 0.48, blue: 0.20)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: size * 0.68, height: 3.5).padding(.top, 5)
            }
            .overlay(alignment: .bottomTrailing) {
                Circle().fill(isOnline ? Color(red: 0.18, green: 0.90, blue: 0.74) : .gray)
                    .frame(width: 6, height: 6).shadow(color: isOnline ? .teal.opacity(0.9) : .clear, radius: 5).padding(8)
            }
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
    }

    private var towerArtwork: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.26), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.36, height: size * 0.78)
                .overlay(alignment: .topTrailing) {
                    Circle().fill(isOnline ? Color(red: 0.22, green: 0.88, blue: 0.58) : Color(white: 0.35)).frame(width: 5, height: 5).padding(6)
                }
                .overlay {
                    VStack(spacing: 4) {
                        Spacer()
                        ForEach(0..<4, id: \.self) { _ in
                            Capsule().fill(Color.black.opacity(0.55)).frame(width: size * 0.24, height: 2.5)
                        }
                    }.padding(.bottom, 10)
                }
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.24, height: size * 0.74)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                .offset(x: -4, y: 2)
        }
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
    }

    private var cloudVPSArtwork: some View {
        VStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { row in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.22, green: 0.28, blue: 0.34), Color(red: 0.10, green: 0.14, blue: 0.19)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.82, height: size * 0.18)
                    .overlay {
                        HStack(spacing: 5) {
                            ForEach(0..<5, id: \.self) { _ in
                                Rectangle().fill(Color.black.opacity(0.45)).frame(width: 6, height: 4)
                            }
                            Spacer()
                            Circle().fill(isOnline ? (row == 1 ? Color.cyan : Color.green) : .gray).frame(width: 4.5, height: 4.5)
                        }.padding(.horizontal, 10)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
            }
        }
    }

    private var raspberryPiArtwork: some View {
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
                    }.padding(5)
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            VStack(spacing: 0) {
                Capsule().fill(Color(white: 0.16)).frame(width: 6, height: size * 0.44)
                Rectangle().fill(Color(red: 0.85, green: 0.68, blue: 0.28)).frame(width: 6, height: 6)
            }
        }
    }

    private var orangePiArtwork: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.18, green: 0.20, blue: 0.24), Color(red: 0.08, green: 0.09, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.80, height: size * 0.40)
            .overlay(alignment: .top) {
                // Exposed gold GPIO pin header strip
                HStack(spacing: 2.5) {
                    ForEach(0..<14, id: \.self) { _ in
                        Circle().fill(Color(red: 0.90, green: 0.72, blue: 0.30)).frame(width: 2.5, height: 2.5)
                    }
                }.padding(.top, 5)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 4) {
                    Circle().fill(isOnline ? Color.orange : .gray).frame(width: 4, height: 4)
                    Circle().fill(isOnline ? Color.cyan : .gray).frame(width: 4, height: 4)
                }.padding(6)
            }
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))
    }

    // MARK: - Mobile
    private var iphoneArtwork: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.18, blue: 0.30), Color(red: 0.20, green: 0.42, blue: 0.56)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.34, height: size * 0.70)
                .overlay(alignment: .top) {
                    Capsule().fill(Color.black).frame(width: 14, height: 4).padding(.top, 4)
                }
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(0.38), lineWidth: 1.5))
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.26, green: 0.29, blue: 0.35), Color(red: 0.15, green: 0.17, blue: 0.22)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.34, height: size * 0.70)
                .overlay(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.35)).frame(width: 14, height: 14)
                        .overlay {
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: -3, y: -3)
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: -3, y: 3)
                            Circle().fill(Color.white.opacity(0.35)).frame(width: 4, height: 4).offset(x: 3, y: 0)
                        }.padding(4)
                }
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5))
        }
    }

    private var ipadArtwork: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.24, blue: 0.38), Color(red: 0.24, green: 0.50, blue: 0.58)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.76, height: size * 0.54)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(white: 0.78), lineWidth: 3))
    }

    // MARK: - Storage & Network
    private func nasArtwork(isSilver: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(
                colors: isSilver ? [Color(white: 0.86), Color(white: 0.56)] : [Color(white: 0.24), Color(white: 0.10)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ))
            .frame(width: size * 0.68, height: size * 0.60)
            .overlay {
                HStack(spacing: 4) {
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(isSilver ? Color(white: 0.34) : Color(white: 0.16))
                            .frame(width: size * 0.11, height: size * 0.42)
                            .overlay(alignment: .top) {
                                Circle().fill(isOnline ? (i == 1 ? Color.orange : Color.green) : .gray).frame(width: 3.5, height: 3.5).padding(.top, 4)
                            }
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(isSilver ? 0.55 : 0.22), lineWidth: 1))
    }

    private var unifiGatewayArtwork: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.90), Color(white: 0.68)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.98, height: size * 0.22)
            .overlay {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.14)).frame(width: size * 0.16, height: size * 0.10)
                    HStack(spacing: 2.5) {
                        ForEach(0..<8, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 1).fill(Color(white: 0.15)).frame(width: 5, height: 6)
                        }
                    }
                    Spacer()
                    Circle().fill(isOnline ? Color.green : .gray).frame(width: 4.5, height: 4.5)
                }.padding(.horizontal, 8)
            }
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
    }

    private var wifiRouterArtwork: some View {
        VStack(spacing: 0) {
            HStack(spacing: size * 0.28) {
                Capsule().fill(Color(white: 0.18)).frame(width: 4.5, height: size * 0.30).rotationEffect(.degrees(-14))
                Capsule().fill(Color(white: 0.18)).frame(width: 4.5, height: size * 0.30).rotationEffect(.degrees(14))
            }
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.26), Color(white: 0.10)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.78, height: size * 0.18)
                .overlay {
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { i in
                            Circle().fill(isOnline ? (i == 0 ? Color.cyan : Color.green) : .gray).frame(width: 3.5, height: 3.5)
                        }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        }
    }

    private var networkSwitchArtwork: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.62)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 1.02, height: size * 0.19)
            .overlay {
                HStack(spacing: 2.5) {
                    ForEach(0..<12, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1).fill(Color(white: 0.14)).frame(width: 4.5, height: 6)
                            .overlay(alignment: .top) {
                                if isOnline && idx % 3 == 0 {
                                    Circle().fill(Color.green).frame(width: 2, height: 2).offset(y: -3)
                                }
                            }
                    }
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
    }

    private var accessPointArtwork: some View {
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.94), Color(white: 0.72)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.74, height: size * 0.24)
            Capsule()
                .strokeBorder(isOnline ? Color(red: 0.18, green: 0.72, blue: 0.98) : Color.gray.opacity(0.5), lineWidth: 2.5)
                .frame(width: size * 0.34, height: size * 0.08)
                .shadow(color: isOnline ? .cyan.opacity(0.8) : .clear, radius: 5)
        }
    }

    // MARK: - Media
    private var appleTVArtwork: some View {
        HStack(alignment: .bottom, spacing: 10) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.50, height: size * 0.24)
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                .overlay(alignment: .bottomTrailing) {
                    Circle().fill(isOnline ? Color.white : .gray).frame(width: 3.5, height: 3.5).padding(6)
                }
            // Slim aluminum Siri Remote
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.84), Color(white: 0.58)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.14, height: size * 0.50)
                .overlay(alignment: .top) {
                    Circle().fill(Color(white: 0.20)).frame(width: 9, height: 9).padding(.top, 5)
                }
        }
    }

    private var frameTVArtwork: some View {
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

    private var homePodMiniArtwork: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.28), Color(white: 0.08)], center: .center, startRadius: 6, endRadius: size * 0.30))
                .frame(width: size * 0.52, height: size * 0.48)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            Ellipse()
                .fill(isOnline ? Color(red: 1.0, green: 0.76, blue: 0.44).opacity(0.85) : Color(white: 0.22))
                .frame(width: size * 0.26, height: size * 0.07)
                .offset(y: -size * 0.19)
                .shadow(color: isOnline ? .orange.opacity(0.6) : .clear, radius: 6)
        }
    }

    private var smartSpeakerArtwork: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.46, height: size * 0.58)
            .overlay(alignment: .top) {
                Capsule().fill(isOnline ? Color(red: 0.22, green: 0.78, blue: 0.96).opacity(0.8) : Color(white: 0.22)).frame(width: size * 0.28, height: 3.5).padding(.top, 5)
            }
            .overlay(RoundedRectangle(cornerRadius: size * 0.22).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    // MARK: - Smart Home & Appliances
    private var xiaomiGatewayArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.76)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.62, height: size * 0.34)
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
            Capsule()
                .fill(isOnline ? Color(red: 0.18, green: 0.85, blue: 0.76) : .gray)
                .frame(width: size * 0.22, height: 4)
                .shadow(color: isOnline ? .teal.opacity(0.9) : .clear, radius: 5)
        }
    }

    private var climateSensorArtwork: some View {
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

    private var lampArtwork: some View {
        VStack(spacing: 0) {
            Circle()
                .fill(RadialGradient(
                    colors: isOnline ? [Color(red: 1.0, green: 0.95, blue: 0.72), Color(red: 0.98, green: 0.74, blue: 0.26)] : [Color(white: 0.5), Color(white: 0.3)],
                    center: .center, startRadius: 4, endRadius: size * 0.24
                ))
                .frame(width: size * 0.42, height: size * 0.42)
                .shadow(color: isOnline ? .yellow.opacity(0.55) : .clear, radius: 12)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.70), Color(white: 0.40)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.18, height: size * 0.16)
        }
    }

    private var fridgeArtwork: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.86), Color(white: 0.58)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.48, height: size * 0.74)
            .overlay {
                ZStack {
                    Rectangle().fill(Color.black.opacity(0.28)).frame(width: 1.2).offset(y: -size * 0.14).frame(height: size * 0.42)
                    Rectangle().fill(Color.black.opacity(0.28)).frame(height: 1.5).offset(y: size * 0.08)
                    // Water/ice dispenser
                    RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.42)).frame(width: 10, height: 14).offset(x: -size * 0.12, y: -size * 0.08)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.45), lineWidth: 1))
    }

    private var microwaveArtwork: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.82), Color(white: 0.56)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.82, height: size * 0.42)
            .overlay {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.10)).frame(width: size * 0.50, height: size * 0.28)
                    VStack(spacing: 3) {
                        Text("12:00").font(.system(size: 7, weight: .bold, design: .monospaced)).foregroundStyle(isOnline ? Color.green : .gray)
                        RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.4)).frame(width: 14, height: 12)
                    }
                }.padding(.horizontal, 6)
            }
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.white.opacity(0.4), lineWidth: 1))
    }

    private var airFryerArtwork: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 0.54, height: size * 0.62)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.65)).frame(width: size * 0.26, height: 10).padding(.top, 10)
            }
            .overlay(alignment: .bottom) {
                Capsule().fill(Color(white: 0.36)).frame(width: 6, height: 18).padding(.bottom, 8)
            }
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
    }

    private var printer3DArtwork: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.10)], startPoint: .top, endPoint: .bottom))
            .frame(width: size * 0.64, height: size * 0.66)
            .overlay {
                RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.48))
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color(white: 0.36)).frame(height: 5).padding(.horizontal, 6).padding(.bottom, 8)
                    }
                    .overlay(alignment: .top) {
                        Rectangle().fill(isOnline ? Color.white.opacity(0.75) : .clear).frame(height: 2).padding(.top, 5)
                    }
                    .padding(7)
            }
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
    }

    private var laserPrinterArtwork: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(white: 0.90))
                .frame(width: size * 0.72, height: size * 0.16)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.10)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.72, height: size * 0.30)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 1).fill(Color(white: 0.86)).frame(width: size * 0.42, height: 4).padding(.top, 5)
                }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
    }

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
