import Foundation

/// Current reachability of a device.
public enum DeviceReachability: String, Codable, Sendable, CaseIterable {
    case online
    /// Reachable recently but currently asleep or in low-power mode.
    case sleeping
    case offline
    case unknown
}

/// What a device can provide or (later, opt-in) accept.
public enum DeviceCapability: String, Codable, Sendable, CaseIterable, Hashable {
    case readOnlyTelemetry
    case tailscalePeer
    case localAI
    case controllable
}

/// One discovered or configured device, optionally nested under a parent
/// (for example a Bluetooth controller and its connected sub-devices).
public struct DeviceNode: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var siteID: String
    /// Parent device for hierarchical drill-down; nil for top-level devices.
    public var parentID: String?
    public var name: String
    /// Hardware model or short subtitle shown under the name.
    public var hardware: String?
    public var kind: DeviceKind
    public var autoCategory: String
    public var manualCategoryOverride: String?
    public var reachability: DeviceReachability
    public var lastSeen: Date?
    /// Keep showing the device (with last-seen) when it sleeps or drops
    /// offline, as smart appliances such as a fridge or air fryer do.
    public var isTrackWhenOffline: Bool
    public var capabilities: Set<DeviceCapability>
    public var control: ControlCapability

    public init(
        id: String,
        siteID: String,
        parentID: String? = nil,
        name: String,
        hardware: String? = nil,
        kind: DeviceKind = .unknown,
        autoCategory: String = DeviceCategory.computers.id,
        manualCategoryOverride: String? = nil,
        reachability: DeviceReachability = .unknown,
        lastSeen: Date? = nil,
        isTrackWhenOffline: Bool = false,
        capabilities: Set<DeviceCapability> = [],
        control: ControlCapability = .readOnly
    ) {
        self.id = id
        self.siteID = siteID
        self.parentID = parentID
        self.name = name
        self.hardware = hardware
        self.kind = kind
        self.autoCategory = autoCategory
        self.manualCategoryOverride = manualCategoryOverride
        self.reachability = reachability
        self.lastSeen = lastSeen
        self.isTrackWhenOffline = isTrackWhenOffline
        self.capabilities = capabilities
        self.control = control
    }

    /// Manual override if present, otherwise the automatic category.
    public var effectiveCategory: String {
        manualCategoryOverride ?? autoCategory
    }

    public var categorySource: CategorySource {
        manualCategoryOverride == nil ? .automatic : .manual
    }

    /// Whether the device should appear on the dashboard right now.
    public var isVisible: Bool {
        if reachability == .online { return true }
        return isTrackWhenOffline
    }

    /// True when the device is shown but not currently reachable.
    public var showsLastSeenBadge: Bool {
        reachability != .online && isTrackWhenOffline
    }

    /// Controls are never offered unless the device declares the capability
    /// and the user has opted in.
    public func canOffer(_ action: ControlAction) -> Bool {
        capabilities.contains(.controllable) && control.allows(action)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.siteID = try c.decode(String.self, forKey: .siteID)
        self.parentID = try c.decodeIfPresent(String.self, forKey: .parentID)
        self.name = try c.decode(String.self, forKey: .name)
        self.hardware = try c.decodeIfPresent(String.self, forKey: .hardware)
        self.kind = try c.decodeIfPresent(DeviceKind.self, forKey: .kind) ?? .unknown
        self.autoCategory = try c.decodeIfPresent(String.self, forKey: .autoCategory) ?? DeviceCategory.computers.id
        self.manualCategoryOverride = try c.decodeIfPresent(String.self, forKey: .manualCategoryOverride)
        self.reachability = try c.decodeIfPresent(DeviceReachability.self, forKey: .reachability) ?? .unknown
        self.lastSeen = try c.decodeIfPresent(Date.self, forKey: .lastSeen)
        self.isTrackWhenOffline = try c.decodeIfPresent(Bool.self, forKey: .isTrackWhenOffline) ?? false
        self.capabilities = try c.decodeIfPresent(Set<DeviceCapability>.self, forKey: .capabilities) ?? []
        self.control = try c.decodeIfPresent(ControlCapability.self, forKey: .control) ?? .readOnly
    }
}
