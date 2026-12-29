import Foundation

/// What kind of place a site represents.
public enum SiteKind: String, Codable, Sendable, CaseIterable {
    /// A home or apartment with its own LAN and (optionally) its own collector.
    case home
    /// A remote cloud host or VPS, usually reached over the tailnet.
    case remoteCloud
    /// A logical grouping of tailnet peers that do not belong to a physical site.
    case tailnet
}

/// Reachability of a whole site.
///
/// Secondary homes can be unpowered or disconnected for weeks. They are
/// `dormant`: still listed, still showing their last-known devices, and
/// expected to come back when someone visits and powers the network on.
public enum SiteConnectivity: String, Codable, Sendable, CaseIterable {
    case online
    case offline
    case dormant
}

/// A home, apartment, remote cloud location, or tailnet grouping.
public struct Site: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var kind: SiteKind
    public var connectivity: SiteConnectivity
    public var lastSeen: Date?
    /// Base URL of the site's read-only collector, if it has one.
    public var collectorEndpoint: URL?
    /// Display order in the site switcher.
    public var sortOrder: Int

    public init(
        id: String,
        name: String,
        kind: SiteKind,
        connectivity: SiteConnectivity = .offline,
        lastSeen: Date? = nil,
        collectorEndpoint: URL? = nil,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.connectivity = connectivity
        self.lastSeen = lastSeen
        self.collectorEndpoint = collectorEndpoint
        self.sortOrder = sortOrder
    }

    /// Sites are never dropped from the catalog because they are unreachable.
    public var isListedWhenUnreachable: Bool { true }

    /// True when live probing should be attempted for this site.
    public var expectsLiveData: Bool { connectivity == .online }

    /// True when the UI should present last-known data instead of an error.
    public var showsLastKnownData: Bool { connectivity != .online }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.kind = try c.decode(SiteKind.self, forKey: .kind)
        self.connectivity = try c.decodeIfPresent(SiteConnectivity.self, forKey: .connectivity) ?? .offline
        self.lastSeen = try c.decodeIfPresent(Date.self, forKey: .lastSeen)
        self.collectorEndpoint = try c.decodeIfPresent(URL.self, forKey: .collectorEndpoint)
        self.sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
    }
}

/// Pure state transitions for site reachability, so multi-site behaviour is
/// testable without networking.
public enum SiteReachability {
    /// A failed probe marks an online site offline. A site the user (or a
    /// previous long absence) marked dormant stays dormant: it is expected to
    /// be away, not broken.
    public static func afterFailedProbe(_ site: Site) -> Site {
        var updated = site
        if site.connectivity == .online {
            updated.connectivity = .offline
        }
        return updated
    }

    /// Any successful contact brings a site back online, including a dormant
    /// secondary home that was powered on during a visit.
    public static func afterSuccessfulProbe(_ site: Site, at date: Date) -> Site {
        var updated = site
        updated.connectivity = .online
        updated.lastSeen = date
        return updated
    }

    /// Explicitly park a site (for example a secondary apartment left unpowered).
    public static func markDormant(_ site: Site) -> Site {
        var updated = site
        updated.connectivity = .dormant
        return updated
    }
}
