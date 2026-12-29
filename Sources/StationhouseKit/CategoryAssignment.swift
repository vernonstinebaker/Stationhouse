import Foundation

/// Where a device's category came from.
public enum CategorySource: String, Codable, Sendable, CaseIterable {
    case automatic
    case manual
}

/// The resolved category of one device, recording whether the user chose it.
public struct CategoryAssignment: Codable, Sendable, Equatable, Hashable {
    public var deviceID: String
    public var categoryID: String
    public var source: CategorySource

    public init(deviceID: String, categoryID: String, source: CategorySource) {
        self.deviceID = deviceID
        self.categoryID = categoryID
        self.source = source
    }
}

/// Coarse device kind inferred from discovery hints.
public enum DeviceKind: String, Codable, Sendable, CaseIterable {
    case computer
    case server
    case singleBoardComputer
    case phone
    case tablet
    case nas
    case router
    case hub
    case accessPoint
    case bluetoothController
    case appleTV
    case homePod
    case smartSpeaker
    case mediaPlayer
    case smartHome
    case light
    case sensor
    case appliance
    case unknown
}

/// Signals gathered by discovery and probing, used for automatic classification.
public struct ClassificationHints: Codable, Sendable, Equatable, Hashable {
    public var deviceKind: DeviceKind?
    /// Free-form OS string, for example "macOS", "iPadOS", "Linux".
    public var operatingSystem: String?
    /// Advertised Bonjour/mDNS service types, for example "_airplay._tcp".
    public var mdnsServices: [String]
    public var vendor: String?
    /// Which probe produced the device, for example "telemetry", "tailscale", "mdns".
    public var probeSource: String?
    public var name: String?

    public init(
        deviceKind: DeviceKind? = nil,
        operatingSystem: String? = nil,
        mdnsServices: [String] = [],
        vendor: String? = nil,
        probeSource: String? = nil,
        name: String? = nil
    ) {
        self.deviceKind = deviceKind
        self.operatingSystem = operatingSystem
        self.mdnsServices = mdnsServices
        self.vendor = vendor
        self.probeSource = probeSource
        self.name = name
    }
}
