import Foundation

/// Single shared classifier for Tailscale peer connection paths across all views.
public enum TailscalePeerPath: Codable, Sendable, Equatable, Hashable {
    case thisDevice
    case direct
    case peerRelay(String)
    case derp(String)
    case idle
    case offline

    public var displayLabel: String {
        switch self {
        case .thisDevice:
            return "This device"
        case .direct:
            return "Direct"
        case .peerRelay(let host):
            return "Peer relay · \(host)"
        case .derp(let region):
            let trimmed = region.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.lowercased() == "derp" {
                return "DERP"
            }
            return "DERP · \(trimmed.uppercased())"
        case .idle:
            return "Idle"
        case .offline:
            return "Offline"
        }
    }
}

public struct TailscalePeer: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var hostName: String
    public var dnsName: String
    public var os: String
    public var isOnline: Bool
    public var isActive: Bool
    public var currentAddress: String?
    public var relay: String?
    public var peerRelay: String?
    public var peerRelayHost: String?
    public var isSelf: Bool
    public var tailscaleIPs: [String]
    public var rxBytes: UInt64
    public var txBytes: UInt64
    public var isExitNode: Bool
    public var isExitNodeOption: Bool

    public init(
        id: String,
        hostName: String,
        dnsName: String = "",
        os: String = "",
        isOnline: Bool,
        isActive: Bool = false,
        currentAddress: String? = nil,
        relay: String? = nil,
        peerRelay: String? = nil,
        peerRelayHost: String? = nil,
        isSelf: Bool = false,
        tailscaleIPs: [String] = [],
        rxBytes: UInt64 = 0,
        txBytes: UInt64 = 0,
        isExitNode: Bool = false,
        isExitNodeOption: Bool = false
    ) {
        self.id = id
        self.hostName = hostName
        self.dnsName = dnsName
        self.os = os
        self.isOnline = isOnline
        self.isActive = isActive
        self.currentAddress = currentAddress
        self.relay = relay
        self.peerRelay = peerRelay
        self.peerRelayHost = peerRelayHost
        self.isSelf = isSelf
        self.tailscaleIPs = tailscaleIPs
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.isExitNode = isExitNode
        self.isExitNodeOption = isExitNodeOption
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.hostName = try c.decode(String.self, forKey: .hostName)
        self.dnsName = try c.decodeIfPresent(String.self, forKey: .dnsName) ?? ""
        self.os = try c.decodeIfPresent(String.self, forKey: .os) ?? ""
        self.isOnline = try c.decodeIfPresent(Bool.self, forKey: .isOnline) ?? false
        self.isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
        self.currentAddress = try c.decodeIfPresent(String.self, forKey: .currentAddress)
        self.relay = try c.decodeIfPresent(String.self, forKey: .relay)
        self.peerRelay = try c.decodeIfPresent(String.self, forKey: .peerRelay)
        self.peerRelayHost = try c.decodeIfPresent(String.self, forKey: .peerRelayHost)
        self.isSelf = try c.decodeIfPresent(Bool.self, forKey: .isSelf) ?? false
        self.tailscaleIPs = try c.decodeIfPresent([String].self, forKey: .tailscaleIPs) ?? []
        self.rxBytes = try c.decodeIfPresent(UInt64.self, forKey: .rxBytes) ?? 0
        self.txBytes = try c.decodeIfPresent(UInt64.self, forKey: .txBytes) ?? 0
        self.isExitNode = try c.decodeIfPresent(Bool.self, forKey: .isExitNode) ?? false
        self.isExitNodeOption = try c.decodeIfPresent(Bool.self, forKey: .isExitNodeOption) ?? false
    }

    /// Extracts the host/IP portion from a Tailscale `PeerRelay` string such as
    /// `"198.51.100.12:41641:vni:12345"` or `"[2001:db8::1]:41641:vni:12345"`.
    public static func extractHost(fromPeerRelay raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if let vniRange = s.range(of: ":vni:", options: .caseInsensitive) {
            s = String(s[..<vniRange.lowerBound])
        }
        if s.hasPrefix("[") {
            guard let close = s.firstIndex(of: "]") else { return nil }
            let host = String(s[s.index(after: s.startIndex)..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
            return host.isEmpty ? nil : host
        }
        if s.filter({ $0 == ":" }).count == 1 {
            let host = String(s.prefix(while: { $0 != ":" })).trimmingCharacters(in: .whitespacesAndNewlines)
            return host.isEmpty ? nil : host
        }
        return s.isEmpty ? nil : s
    }

    /// Shared peer path classifier:
    /// - `Self` → `.thisDevice` (`"This device"`)
    /// - Offline → `.offline` (`"Offline"`)
    /// - Non-empty `CurAddr` → `.direct` (`"Direct"`)
    /// - Non-empty `PeerRelay` → `.peerRelay(<host>)` (`"Peer relay · <host>"`)
    /// - Inactive with no `CurAddr` / `PeerRelay` → `.idle` (`"Idle"`)
    /// - Active with no `CurAddr` / `PeerRelay` → `.derp(<region>)` (`"DERP · <REGION>"` or `"DERP"`)
    public var path: TailscalePeerPath {
        if isSelf { return .thisDevice }
        guard isOnline else { return .offline }
        if let addr = currentAddress, !addr.isEmpty {
            return .direct
        }
        if let prHost = peerRelayHost?.trimmingCharacters(in: .whitespacesAndNewlines), !prHost.isEmpty {
            return .peerRelay(prHost)
        }
        if let rawPR = peerRelay, let extracted = Self.extractHost(fromPeerRelay: rawPR) {
            return .peerRelay(extracted)
        }
        guard isActive else { return .idle }
        if let relay, !relay.isEmpty {
            return .derp(relay)
        }
        return .derp("derp")
    }
}

public struct TailscaleStatus: Codable, Sendable, Equatable {
    public var version: String
    public var selfPeer: TailscalePeer
    public var peers: [TailscalePeer]

    public init(version: String = "", selfPeer: TailscalePeer, peers: [TailscalePeer]) {
        self.version = version
        self.selfPeer = selfPeer
        self.peers = peers
    }

    public static func decode(from data: Data) throws -> TailscaleStatus {
        struct RawPeer: Decodable {
            let ID: String
            let HostName: String
            let DNSName: String?
            let OS: String?
            let Online: Bool?
            let Active: Bool?
            let CurAddr: String?
            let Relay: String?
            let PeerRelay: String?
            let TailscaleIPs: [String]?
            let RxBytes: UInt64?
            let TxBytes: UInt64?
            let ExitNode: Bool?
            let ExitNodeOption: Bool?

            func toPeer(isSelf: Bool) -> TailscalePeer {
                TailscalePeer(
                    id: ID,
                    hostName: HostName,
                    dnsName: DNSName ?? "",
                    os: OS ?? "",
                    isOnline: Online ?? false,
                    isActive: Active ?? false,
                    currentAddress: (CurAddr?.isEmpty == false) ? CurAddr : nil,
                    relay: (Relay?.isEmpty == false) ? Relay : nil,
                    peerRelay: (PeerRelay?.isEmpty == false) ? PeerRelay : nil,
                    isSelf: isSelf,
                    tailscaleIPs: TailscaleIPs ?? [],
                    rxBytes: RxBytes ?? 0,
                    txBytes: TxBytes ?? 0,
                    isExitNode: ExitNode ?? false,
                    isExitNodeOption: ExitNodeOption ?? false
                )
            }
        }
        struct RawStatus: Decodable {
            let Version: String?
            let `Self`: RawPeer
            let Peer: [String: RawPeer]?
        }

        let raw = try JSONDecoder().decode(RawStatus.self, from: data)
        var selfPeer = raw.`Self`.toPeer(isSelf: true)
        var peers = (raw.Peer ?? [:]).values.map { $0.toPeer(isSelf: false) }.sorted { $0.hostName < $1.hostName }

        // Build IP -> hostName lookup to turn raw PeerRelay endpoints into friendly peer names
        var ipToHost: [String: String] = [:]
        for p in [selfPeer] + peers {
            for ip in p.tailscaleIPs {
                if let clean = DeviceDeduplicator.canonicalIP(ip) {
                    ipToHost[clean] = p.hostName
                }
            }
            if let addr = p.currentAddress, let clean = DeviceDeduplicator.canonicalIP(addr) {
                ipToHost[clean] = p.hostName
            }
        }

        func resolveRelayHost(_ peer: inout TailscalePeer) {
            guard let rawPR = peer.peerRelay,
                  let extracted = TailscalePeer.extractHost(fromPeerRelay: rawPR) else { return }
            let cleanKey = DeviceDeduplicator.canonicalIP(extracted) ?? extracted.lowercased()
            peer.peerRelayHost = ipToHost[cleanKey] ?? extracted
        }

        resolveRelayHost(&selfPeer)
        for idx in peers.indices {
            resolveRelayHost(&peers[idx])
        }

        return TailscaleStatus(version: raw.Version ?? "", selfPeer: selfPeer, peers: peers)
    }

    public func toDeviceNodes(siteID: String, sampledAt: Date = Date()) -> [DeviceNode] {
        ([selfPeer] + peers).map { peer in
            DeviceNode(
                id: "ts-\(peer.id)",
                siteID: siteID,
                name: peer.hostName,
                hardware: peer.os.isEmpty ? nil : peer.os,
                kind: .computer,
                autoCategory: DeviceCategory.computers.id,
                reachability: peer.isOnline ? .online : .offline,
                lastSeen: peer.isOnline ? sampledAt : nil,
                isTrackWhenOffline: true,
                capabilities: [.tailscalePeer]
            )
        }
    }
}
