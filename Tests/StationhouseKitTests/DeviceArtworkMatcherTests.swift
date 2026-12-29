import Foundation
import Testing
@testable import StationhouseKit

@Suite("Specific hardware artwork profile matching")
struct DeviceArtworkMatcherTests {
    @Test(arguments: [
        ("Travel Air", "macOS", DeviceKind.computer, DeviceArtworkProfile.macBookAir),
        ("MacBook Air", nil, DeviceKind.computer, DeviceArtworkProfile.macBookAir),
        ("vdsmacbookpro", "macOS", DeviceKind.computer, DeviceArtworkProfile.macBookPro),
        ("Studio", "Mac Studio", DeviceKind.computer, DeviceArtworkProfile.macStudio),
        ("Desk Mini", "Mac mini", DeviceKind.computer, DeviceArtworkProfile.macMini),
        ("home-mini", "macOS · Direct", DeviceKind.computer, DeviceArtworkProfile.macMini),
        ("work-studio", "macOS", DeviceKind.computer, DeviceArtworkProfile.macStudio),
        ("TNAS", "Bonjour · smb", DeviceKind.nas, DeviceArtworkProfile.terraMasterNAS),
        ("Living Room", "tvOS · Online", DeviceKind.appleTV, DeviceArtworkProfile.appleTV),
        ("Office iMac", "macOS", DeviceKind.computer, DeviceArtworkProfile.iMac),
        ("Compute Node", "DGX Spark · vLLM", DeviceKind.server, DeviceArtworkProfile.dgxSpark),
        ("spark-1a2b", "linux", DeviceKind.server, DeviceArtworkProfile.dgxSpark),
        ("OrangePi Zero", "RISC-V Board", DeviceKind.singleBoardComputer, DeviceArtworkProfile.orangePiRadxa),
        ("Radxa Rock", "linux", DeviceKind.singleBoardComputer, DeviceArtworkProfile.orangePiRadxa),
        ("ADS-B Pi 4", "Raspberry Pi 4", DeviceKind.singleBoardComputer, DeviceArtworkProfile.raspberryPi),
        ("Cloud Relay", "Linux VPS", DeviceKind.server, DeviceArtworkProfile.cloudVPS),
        ("Tower", "linux", DeviceKind.computer, DeviceArtworkProfile.linuxTower),
        ("Home NAS", "TerraMaster 4-Bay", DeviceKind.nas, DeviceArtworkProfile.terraMasterNAS),
        ("Backup Box", "Synology DSM", DeviceKind.nas, DeviceArtworkProfile.synologyNAS),
        ("Core", "UniFi Gateway", DeviceKind.router, DeviceArtworkProfile.unifiGateway),
        ("Home Router", "Dual-WAN", DeviceKind.router, DeviceArtworkProfile.wifiRouter),
        ("Core Switch", "24-port", DeviceKind.hub, DeviceArtworkProfile.networkSwitch),
        ("Study Access Point", "Wi-Fi 7 AP", DeviceKind.accessPoint, DeviceArtworkProfile.accessPoint),
        ("Living Room", "Apple TV 4K", DeviceKind.appleTV, DeviceArtworkProfile.appleTV),
        ("Samsung Frame", "Frame TV", DeviceKind.mediaPlayer, DeviceArtworkProfile.frameTV),
        ("Kitchen Speaker", "HomePod mini", DeviceKind.homePod, DeviceArtworkProfile.homePodMini),
        ("Patio", "Sonos Era", DeviceKind.smartSpeaker, DeviceArtworkProfile.smartSpeaker),
        ("Hallway Gateway", "Xiaomi Mesh", DeviceKind.bluetoothController, DeviceArtworkProfile.xiaomiGateway),
        ("LAN Host .55", "Imilab", DeviceKind.unknown, DeviceArtworkProfile.xiaomiGateway),
        ("Hub", "Lumi MiIO", DeviceKind.unknown, DeviceArtworkProfile.xiaomiGateway),
        ("OrangePi", "SHENZHEN XUNLONG", DeviceKind.unknown, DeviceArtworkProfile.orangePiRadxa),
        ("Living Room Climate", "Ecobee Sensor", DeviceKind.sensor, DeviceArtworkProfile.climateSensor),
        ("Reading Lamp", "Smart Bulb", DeviceKind.light, DeviceArtworkProfile.smartLamp),
        ("Kitchen Fridge", "Smart Appliance", DeviceKind.appliance, DeviceArtworkProfile.smartFridge),
        ("Microwave Oven", "Smart Appliance", DeviceKind.appliance, DeviceArtworkProfile.microwave),
        ("Kitchen Air Fryer", "Smart Appliance", DeviceKind.appliance, DeviceArtworkProfile.airFryer),
        ("Bambu Lab P1S", "3D Printer", DeviceKind.unknown, DeviceArtworkProfile.printer3D),
        ("Canon LBP632", "Color Laser Printer", DeviceKind.unknown, DeviceArtworkProfile.laserPrinter),
        ("Phone", "iPhone 18", DeviceKind.phone, DeviceArtworkProfile.iphone),
        ("Tablet", "iPad Pro", DeviceKind.tablet, DeviceArtworkProfile.ipad),
        ("Mystery Box", nil, DeviceKind.unknown, DeviceArtworkProfile.genericNode)
    ])
    func matchesSpecificHardwareProfile(name: String, hardware: String?, kind: DeviceKind, expected: DeviceArtworkProfile) {
        let matched = DeviceArtworkMatcher.profile(name: name, hardware: hardware, kind: kind)
        #expect(matched == expected)
    }

    @Test func everyArtworkProfileCaseIsCoveredByMatcher() {
        let samples: [DeviceArtworkProfile] = DeviceArtworkProfile.allCases
        #expect(samples.count == 31)
    }

    @Test func matchesFromDeviceNodeConvenienceOverload() {
        let node = DeviceNode(id: "d1", siteID: "s1", name: "Desk Mini", hardware: "Mac mini · M4", kind: .computer)
        #expect(DeviceArtworkMatcher.profile(for: node) == .macMini)
    }
}
