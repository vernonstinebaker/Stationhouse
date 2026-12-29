import Foundation

public enum TailscalePeerPath: Codable, Sendable, Equatable, Hashable {
    case direct
    case relay(String)
    case offline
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
        self.tailscaleIPs = tailscaleIPs
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.isExitNode = isExitNode
        self.isExitNodeOption = isExitNodeOption
    }

    public var path: TailscalePeerPath {
        guard isOnline else { return .offline }
        if let addr = currentAddress, !addr.isEmpty {
            return .direct
        }
        if let relay, !relay.isEmpty {
            return .relay(relay)
        }
        return .relay("derp")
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
            let TailscaleIPs: [String]?
            let RxBytes: UInt64?
            let TxBytes: UInt64?
            let ExitNode: Bool?
            let ExitNodeOption: Bool?

            func toPeer() -> TailscalePeer {
                TailscalePeer(
                    id: ID,
                    hostName: HostName,
                    dnsName: DNSName ?? "",
                    os: OS ?? "",
                    isOnline: Online ?? false,
                    isActive: Active ?? false,
                    currentAddress: (CurAddr?.isEmpty == false) ? CurAddr : nil,
                    relay: (Relay?.isEmpty == false) ? Relay : nil,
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
        let peers = (raw.Peer ?? [:]).values.map { $0.toPeer() }.sorted { $0.hostName < $1.hostName }
        return TailscaleStatus(version: raw.Version ?? "", selfPeer: raw.`Self`.toPeer(), peers: peers)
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
