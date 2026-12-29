import Foundation

public struct MDNSServiceRecord: Codable, Sendable, Equatable, Hashable {
    public var stableID: String
    public var name: String
    public var serviceType: String
    public var lastAddress: String?
    public var vendor: String?

    public init(stableID: String, name: String, serviceType: String, lastAddress: String? = nil, vendor: String? = nil) {
        self.stableID = stableID
        self.name = name
        self.serviceType = serviceType
        self.lastAddress = lastAddress
        self.vendor = vendor
    }

    public var classificationHints: ClassificationHints {
        ClassificationHints(mdnsServices: [serviceType], vendor: vendor, probeSource: "mdns", name: name)
    }
}

public protocol MDNSBrowsing: Sendable {
    func browse() async -> [MDNSServiceRecord]
}

public struct ProbeObservation: Sendable, Equatable {
    public var stableID: String
    public var name: String
    public var address: String?
    public var hardware: String?
    public var hints: ClassificationHints
    public var reachability: DeviceReachability
    public var isTrackWhenOffline: Bool

    public init(
        stableID: String,
        name: String,
        address: String? = nil,
        hardware: String? = nil,
        hints: ClassificationHints = ClassificationHints(),
        reachability: DeviceReachability = .online,
        isTrackWhenOffline: Bool = false
    ) {
        self.stableID = stableID
        self.name = name
        self.address = address
        self.hardware = hardware
        self.hints = hints
        self.reachability = reachability
        self.isTrackWhenOffline = isTrackWhenOffline
    }
}

public struct ReachabilityTracker: Sendable {
    public let failureThreshold: Int
    private var consecutiveFailures: [String: Int] = [:]

    public init(failureThreshold: Int = 3) {
        self.failureThreshold = max(1, failureThreshold)
    }

    public mutating func recordSuccess(id: String, at _: Date) -> DeviceReachability {
        consecutiveFailures[id] = 0
        return .online
    }

    public mutating func recordFailure(id: String, at _: Date) -> DeviceReachability {
        let count = (consecutiveFailures[id] ?? 0) + 1
        consecutiveFailures[id] = count
        return count >= failureThreshold ? .offline : .online
    }
}

public struct ApplianceSleepStateMachine: Sendable {
    public let sleepAfter: TimeInterval
    public let offlineAfter: TimeInterval

    public init(sleepAfter: TimeInterval = 60, offlineAfter: TimeInterval = 300) {
        self.sleepAfter = sleepAfter
        self.offlineAfter = max(sleepAfter, offlineAfter)
    }

    public mutating func transition(
        current: DeviceReachability,
        lastSeen: Date?,
        now: Date
    ) -> (reachability: DeviceReachability, lastSeen: Date?) {
        guard let lastSeen else { return (.unknown, nil) }
        let elapsed = now.timeIntervalSince(lastSeen)
        if elapsed >= offlineAfter {
            return (.offline, lastSeen)
        }
        if elapsed >= sleepAfter {
            return (.sleeping, lastSeen)
        }
        return (current == .unknown ? .online : current, lastSeen)
    }
}

public struct SiteSnapshot: Codable, Sendable, Equatable {
    public var siteID: String
    public var capturedAt: Date
    public var devices: [DeviceNode]

    public init(siteID: String, capturedAt: Date, devices: [DeviceNode]) {
        self.siteID = siteID
        self.capturedAt = capturedAt
        self.devices = devices
    }

    public static func build(siteID: String, devices: [DeviceNode], capturedAt: Date) -> SiteSnapshot {
        let visible = devices.filter(\.isVisible)
        return SiteSnapshot(siteID: siteID, capturedAt: capturedAt, devices: visible)
    }
}

public enum GatewayAdapter {
    public static func decodeFixture(from data: Data, siteID: String, at date: Date) throws -> [DeviceNode] {
        struct RawGateway: Decodable {
            let id: String
            let name: String
            let hardware: String?
            let vendor: String?
            let reachability: DeviceReachability?
        }
        struct RawChild: Decodable {
            let id: String
            let name: String
            let kind: DeviceKind
            let hardware: String?
            let reachability: DeviceReachability?
            let isTrackWhenOffline: Bool?
        }
        struct RawDocument: Decodable {
            let gateway: RawGateway
            let children: [RawChild]
        }

        let doc = try JSONDecoder().decode(RawDocument.self, from: data)
        let classifier = DeviceClassifier()
        var nodes: [DeviceNode] = []

        let gwHints = ClassificationHints(deviceKind: .bluetoothController, vendor: doc.gateway.vendor, name: doc.gateway.name)
        let gwNode = classifier.classify(
            DeviceNode(
                id: doc.gateway.id,
                siteID: siteID,
                name: doc.gateway.name,
                hardware: doc.gateway.hardware,
                kind: .bluetoothController,
                reachability: doc.gateway.reachability ?? .online,
                lastSeen: date
            ),
            hints: gwHints
        )
        nodes.append(gwNode)

        for child in doc.children {
            let childHints = ClassificationHints(deviceKind: child.kind, vendor: doc.gateway.vendor, name: child.name)
            let node = classifier.classify(
                DeviceNode(
                    id: child.id,
                    siteID: siteID,
                    parentID: doc.gateway.id,
                    name: child.name,
                    hardware: child.hardware,
                    kind: child.kind,
                    reachability: child.reachability ?? .unknown,
                    lastSeen: child.reachability == .online ? date : nil,
                    isTrackWhenOffline: child.isTrackWhenOffline ?? (child.kind == .appliance)
                ),
                hints: childHints
            )
            nodes.append(node)
        }
        return nodes
    }
}

public struct LANProber: Sendable {
    public let http: any HTTPFetching

    public init(http: any HTTPFetching = URLSessionHTTPFetcher()) {
        self.http = http
    }

    public func probeHTTPHealth(url: URL, timeoutSeconds: TimeInterval = 3) async -> Bool {
        var request = URLRequest(url: url, timeoutInterval: timeoutSeconds)
        request.httpMethod = "GET"
        guard let response = try? await http.fetch(request) else { return false }
        return (200..<300).contains(response.statusCode)
    }

    public static func merge(
        siteID: String,
        observations: [ProbeObservation],
        classifier: DeviceClassifier = DeviceClassifier(),
        at date: Date
    ) -> [DeviceNode] {
        var byID: [String: (obs: ProbeObservation, services: Set<String>, capabilities: Set<DeviceCapability>, os: String?, vendor: String?, kind: DeviceKind?, source: String?)] = [:]
        for obs in observations {
            var entry = byID[obs.stableID] ?? (obs, [], [], nil, nil, nil, nil)
            entry.services.formUnion(obs.hints.mdnsServices)
            if let os = obs.hints.operatingSystem { entry.os = os }
            if let vendor = obs.hints.vendor { entry.vendor = vendor }
            if let kind = obs.hints.deviceKind { entry.kind = kind }
            if let source = obs.hints.probeSource {
                entry.source = source
                if source == "telemetry" { entry.capabilities.insert(.readOnlyTelemetry) }
                if source == "localai" { entry.capabilities.insert(.localAI) }
            }
            if obs.hardware != nil { entry.obs.hardware = obs.hardware }
            if obs.isTrackWhenOffline { entry.obs.isTrackWhenOffline = true }
            entry.obs.reachability = obs.reachability
            byID[obs.stableID] = entry
        }

        return byID.keys.sorted().compactMap { id in
            guard let entry = byID[id] else { return nil }
            let mergedHints = ClassificationHints(
                deviceKind: entry.kind,
                operatingSystem: entry.os,
                mdnsServices: Array(entry.services).sorted(),
                vendor: entry.vendor,
                probeSource: entry.source,
                name: entry.obs.name
            )
            let node = DeviceNode(
                id: id,
                siteID: siteID,
                name: entry.obs.name,
                hardware: entry.obs.hardware,
                kind: entry.kind ?? .unknown,
                reachability: entry.obs.reachability,
                lastSeen: entry.obs.reachability == .online ? date : nil,
                isTrackWhenOffline: entry.obs.isTrackWhenOffline,
                capabilities: entry.capabilities
            )
            return classifier.classify(node, hints: mergedHints)
        }
    }
}
