import Foundation

/// Data-driven rule used by `DeviceClassifier` to infer a device's automatic
/// category. Lower `priority` values are evaluated first; ties break by `id`.
public struct ClassificationRule: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var priority: Int
    public var categoryID: String
    public var deviceKinds: [DeviceKind]
    public var mdnsServices: [String]
    public var osSubstrings: [String]
    public var vendorSubstrings: [String]
    public var probeSources: [String]

    public init(
        id: String,
        priority: Int,
        categoryID: String,
        deviceKinds: [DeviceKind] = [],
        mdnsServices: [String] = [],
        osSubstrings: [String] = [],
        vendorSubstrings: [String] = [],
        probeSources: [String] = []
    ) {
        self.id = id
        self.priority = priority
        self.categoryID = categoryID
        self.deviceKinds = deviceKinds
        self.mdnsServices = mdnsServices
        self.osSubstrings = osSubstrings
        self.vendorSubstrings = vendorSubstrings
        self.probeSources = probeSources
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.priority = try c.decode(Int.self, forKey: .priority)
        self.categoryID = try c.decode(String.self, forKey: .categoryID)
        self.deviceKinds = try c.decodeIfPresent([DeviceKind].self, forKey: .deviceKinds) ?? []
        self.mdnsServices = try c.decodeIfPresent([String].self, forKey: .mdnsServices) ?? []
        self.osSubstrings = try c.decodeIfPresent([String].self, forKey: .osSubstrings) ?? []
        self.vendorSubstrings = try c.decodeIfPresent([String].self, forKey: .vendorSubstrings) ?? []
        self.probeSources = try c.decodeIfPresent([String].self, forKey: .probeSources) ?? []
    }

    /// Returns true if any matcher configured on this rule matches `hints`.
    public func matches(_ hints: ClassificationHints) -> Bool {
        if !deviceKinds.isEmpty, let kind = hints.deviceKind, kind != .unknown, deviceKinds.contains(kind) {
            return true
        }
        if !mdnsServices.isEmpty {
            let advertised = Set(hints.mdnsServices.map { $0.lowercased() })
            let target = Set(mdnsServices.map { $0.lowercased() })
            if !advertised.isDisjoint(with: target) { return true }
        }
        if !osSubstrings.isEmpty, let os = hints.operatingSystem?.lowercased() {
            if osSubstrings.contains(where: { os.contains($0.lowercased()) }) { return true }
        }
        if !vendorSubstrings.isEmpty, let vendor = hints.vendor?.lowercased() {
            if vendorSubstrings.contains(where: { vendor.contains($0.lowercased()) }) { return true }
        }
        if !probeSources.isEmpty, let source = hints.probeSource?.lowercased() {
            if probeSources.contains(where: { $0.lowercased() == source }) { return true }
        }
        return false
    }

    /// Built-in classification rules matching the original heuristic ordering.
    public static let defaultRules: [ClassificationRule] = [
        ClassificationRule(
            id: "kind-computer",
            priority: 100,
            categoryID: DeviceCategory.computers.id,
            deviceKinds: [.computer, .server, .singleBoardComputer, .phone, .tablet, .nas]
        ),
        ClassificationRule(
            id: "kind-network",
            priority: 100,
            categoryID: DeviceCategory.network.id,
            deviceKinds: [.router, .hub, .accessPoint]
        ),
        ClassificationRule(
            id: "kind-media",
            priority: 100,
            categoryID: DeviceCategory.media.id,
            deviceKinds: [.appleTV, .homePod, .smartSpeaker, .mediaPlayer]
        ),
        ClassificationRule(
            id: "kind-home",
            priority: 100,
            categoryID: DeviceCategory.home.id,
            deviceKinds: [.bluetoothController, .smartHome, .light, .sensor, .appliance]
        ),
        ClassificationRule(
            id: "mdns-media",
            priority: 200,
            categoryID: DeviceCategory.media.id,
            mdnsServices: ["_airplay._tcp", "_raop._tcp", "_googlecast._tcp", "_spotify-connect._tcp"]
        ),
        ClassificationRule(
            id: "mdns-home",
            priority: 210,
            categoryID: DeviceCategory.home.id,
            mdnsServices: ["_hap._tcp", "_matter._tcp", "_miio._udp"]
        ),
        ClassificationRule(
            id: "mdns-network",
            priority: 220,
            categoryID: DeviceCategory.network.id,
            mdnsServices: ["_printer._tcp", "_ipp._tcp", "_pdl-datastream._tcp"]
        ),
        ClassificationRule(
            id: "os-computer",
            priority: 300,
            categoryID: DeviceCategory.computers.id,
            osSubstrings: ["macos", "ios", "ipados", "linux", "windows", "ubuntu", "debian"]
        ),
        ClassificationRule(
            id: "os-network",
            priority: 310,
            categoryID: DeviceCategory.network.id,
            osSubstrings: ["router", "openwrt"]
        ),
        ClassificationRule(
            id: "vendor-home",
            priority: 400,
            categoryID: DeviceCategory.home.id,
            vendorSubstrings: ["xiaomi", "aqara", "imilab", "lumi", "mijia", "lierda", "espressif"]
        ),
        ClassificationRule(
            id: "vendor-nas",
            priority: 410,
            categoryID: DeviceCategory.computers.id,
            vendorSubstrings: ["terramaster", "synology", "qnap"]
        ),
        ClassificationRule(
            id: "source-computer",
            priority: 500,
            categoryID: DeviceCategory.computers.id,
            probeSources: ["telemetry", "localai"]
        ),
        ClassificationRule(
            id: "source-network",
            priority: 510,
            categoryID: DeviceCategory.network.id,
            probeSources: ["router", "unifi"]
        )
    ]
}
