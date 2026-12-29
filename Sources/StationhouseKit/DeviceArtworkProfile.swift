import Foundation

/// Specific hardware visual profiles matched from device name, hardware string,
/// OS, vendor, and `DeviceKind` so every card renders recognizable hardware
/// rather than a generic icon.
public enum DeviceArtworkProfile: String, Codable, Sendable, CaseIterable, Equatable, Hashable {
    case macBookPro
    case macBookAir
    case macMini
    case macStudio
    case iMac
    case dgxSpark
    case linuxTower
    case cloudVPS
    case raspberryPi
    case orangePiRadxa
    case iphone
    case ipad
    case synologyNAS
    case terraMasterNAS
    case unifiGateway
    case wifiRouter
    case accessPoint
    case networkSwitch
    case appleTV
    case frameTV
    case homePodMini
    case smartSpeaker
    case xiaomiGateway
    case climateSensor
    case smartLamp
    case smartFridge
    case microwave
    case airFryer
    case printer3D
    case laserPrinter
    case genericNode
}

public enum DeviceArtworkMatcher {
    public static func profile(for device: DeviceNode) -> DeviceArtworkProfile {
        profile(name: device.name, hardware: device.hardware, kind: device.kind)
    }

    public static func profile(name: String, hardware: String?, kind: DeviceKind) -> DeviceArtworkProfile {
        let combined = "\(name) \(hardware ?? "")".lowercased()

        // Explicit mobile / tablet / media hardware first
        if combined.contains("ipad") { return .ipad }
        if combined.contains("iphone") { return .iphone }
        if combined.contains("homepod") {
            return (combined.contains("sensor") && kind == .sensor) ? .climateSensor : .homePodMini
        }
        if combined.contains("apple tv") || combined.contains("appletv") || combined.contains("tvos") {
            return .appleTV
        }

        // Specific Apple computers
        if combined.contains("macbook air") || combined.contains("macbookair") || combined.contains("travel-air") || combined.contains("travel air") || combined.contains("mba") {
            return .macBookAir
        }
        if combined.contains("macbook") || combined.contains("mbp") {
            return .macBookPro
        }
        if combined.contains("mac studio") || combined.contains("macstudio") || (combined.contains("studio") && kind == .computer) {
            return .macStudio
        }
        if combined.contains("mac mini") || combined.contains("macmini") || combined.contains("desk mini") || combined.contains("desk-mini") || (combined.contains("mini") && (kind == .computer || combined.contains("macos"))) {
            return .macMini
        }
        if combined.contains("imac") {
            return .iMac
        }

        // Specific AI / compute / servers
        if combined.contains("dgx") || combined.contains("spark") {
            return .dgxSpark
        }
        if combined.contains("orangepi") || combined.contains("orange pi") || combined.contains("xunlong") || combined.contains("radxa") || combined.contains("risc-v") || combined.contains("riscv") {
            return .orangePiRadxa
        }
        if combined.contains("raspberry") || combined.contains("rpi") || combined.contains("pi 4") || combined.contains("pi 5") || combined.contains("ads-b") {
            return .raspberryPi
        }
        if combined.contains("vps") || combined.contains("cloud relay") || combined.contains("cloud-relay") || combined.contains("droplet") {
            return .cloudVPS
        }

        // Specific storage / NAS
        if combined.contains("terramaster") || combined.contains("terra") || combined.contains("tnas") {
            return .terraMasterNAS
        }
        if combined.contains("synology") || combined.contains("qnap") || combined.contains("unraid") {
            return .synologyNAS
        }

        // Specific network gear
        if combined.contains("udm") || combined.contains("unifi") || combined.contains("ubiquiti") {
            if combined.contains("switch") { return .networkSwitch }
            if combined.contains("ap") || combined.contains("access point") || combined.contains("u6") || combined.contains("u7") { return .accessPoint }
            return .unifiGateway
        }
        if combined.contains("switch") {
            return .networkSwitch
        }
        if combined.contains("access point") || combined.contains("wi-fi") || combined.contains("wifi 7") {
            return .accessPoint
        }

        // Specific media
        if combined.contains("apple tv") || combined.contains("appletv") {
            return .appleTV
        }
        if combined.contains("frame") || combined.contains("samsung") || combined.contains("lg oled") || combined.contains("tv") {
            return .frameTV
        }
        if combined.contains("homepod") {
            return .homePodMini
        }
        if combined.contains("sonos") || combined.contains("alexa") || combined.contains("echo") || combined.contains("speaker") {
            return .smartSpeaker
        }

        // Specific smart home & appliances
        if combined.contains("bambu") || combined.contains("3d printer") || combined.contains("prusa") {
            return .printer3D
        }
        if combined.contains("laser") || combined.contains("printer") || combined.contains("canon") || combined.contains("brother") {
            return .laserPrinter
        }
        if combined.contains("fridge") || combined.contains("refrigerator") {
            return .smartFridge
        }
        if combined.contains("microwave") {
            return .microwave
        }
        if combined.contains("air fryer") || combined.contains("airfryer") {
            return .airFryer
        }
        if combined.contains("xiaomi") || combined.contains("imilab") || combined.contains("lumi") || combined.contains("mijia") || combined.contains("miio") || combined.contains("aqara") || combined.contains("gateway") || combined.contains("bluetooth") {
            return .xiaomiGateway
        }
        if combined.contains("ecobee") || combined.contains("thermostat") || combined.contains("climate") || combined.contains("temp") || combined.contains("sensor") {
            return .climateSensor
        }
        if combined.contains("lamp") || combined.contains("bulb") || combined.contains("light") {
            return .smartLamp
        }

        // Apple mobile
        if combined.contains("iphone") { return .iphone }
        if combined.contains("ipad") { return .ipad }

        // Fallback by DeviceKind
        switch kind {
        case .computer: return combined.contains("tower") || combined.contains("linux") ? .linuxTower : .macBookPro
        case .server: return .linuxTower
        case .singleBoardComputer: return .raspberryPi
        case .phone: return .iphone
        case .tablet: return .ipad
        case .nas: return .synologyNAS
        case .router: return .wifiRouter
        case .hub: return .networkSwitch
        case .accessPoint: return .accessPoint
        case .bluetoothController, .smartHome: return .xiaomiGateway
        case .appleTV: return .appleTV
        case .mediaPlayer: return .frameTV
        case .homePod: return .homePodMini
        case .smartSpeaker: return .smartSpeaker
        case .light: return .smartLamp
        case .sensor: return .climateSensor
        case .appliance: return .airFryer
        case .unknown: return .genericNode
        }
    }
}
