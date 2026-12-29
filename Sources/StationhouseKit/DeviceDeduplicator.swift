import Foundation

/// A single discovery observation from one protocol or interface (Tailscale,
/// wired/Wi-Fi ARP, Bonjour/mDNS, telemetry agent, or Local AI metadata).
public struct DiscoveryObservation: Sendable, Equatable {
    public var stableID: String
    public var siteID: String
    public var parentID: String?
    public var name: String
    public var hostnames: [String]
    public var ipAddresses: [String]
    public var macAddresses: [String]
    public var mdnsServices: [String]
    public var hardware: String?
    public var operatingSystem: String?
    public var vendor: String?
    public var kind: DeviceKind
    public var reachability: DeviceReachability
    public var lastSeen: Date?
    public var isTrackWhenOffline: Bool
    public var capabilities: Set<DeviceCapability>
    public var control: ControlCapability
    public var source: String
    public var isSelfHost: Bool

    public init(
        stableID: String,
        siteID: String,
        parentID: String? = nil,
        name: String,
        hostnames: [String] = [],
        ipAddresses: [String] = [],
        macAddresses: [String] = [],
        mdnsServices: [String] = [],
        hardware: String? = nil,
        operatingSystem: String? = nil,
        vendor: String? = nil,
        kind: DeviceKind = .unknown,
        reachability: DeviceReachability = .unknown,
        lastSeen: Date? = nil,
        isTrackWhenOffline: Bool = false,
        capabilities: Set<DeviceCapability> = [],
        control: ControlCapability = .readOnly,
        source: String,
        isSelfHost: Bool = false
    ) {
        self.stableID = stableID
        self.siteID = siteID
        self.parentID = parentID
        self.name = name
        self.hostnames = hostnames
        self.ipAddresses = ipAddresses
        self.macAddresses = macAddresses
        self.mdnsServices = mdnsServices
        self.hardware = hardware
        self.operatingSystem = operatingSystem
        self.vendor = vendor
        self.kind = kind
        self.reachability = reachability
        self.lastSeen = lastSeen
        self.isTrackWhenOffline = isTrackWhenOffline
        self.capabilities = capabilities
        self.control = control
        self.source = source
        self.isSelfHost = isSelfHost
    }
}

/// Output from `DeviceDeduplicator.mergeWithMetadata`.
public struct DeviceMergeResult: Sendable, Equatable {
    public var nodes: [DeviceNode]
    public var ipAddressesByDeviceID: [String: [String]]
    public var mdnsServicesByDeviceID: [String: [String]]
    /// Updated full alias table (`observation stableID` -> canonical `device.id`).
    public var updatedAliases: [String: String]
    /// Mapping for observations seen in this cycle (`observation stableID` -> canonical `device.id`).
    public var aliasToCanonicalID: [String: String]
    /// Overrides migrated when a secondary observation ID consolidated into a canonical ID.
    public var migratedOverrides: [String: String]

    public init(
        nodes: [DeviceNode] = [],
        ipAddressesByDeviceID: [String: [String]] = [:],
        mdnsServicesByDeviceID: [String: [String]] = [:],
        updatedAliases: [String: String] = [:],
        aliasToCanonicalID: [String: String] = [:],
        migratedOverrides: [String: String] = [:]
    ) {
        self.nodes = nodes
        self.ipAddressesByDeviceID = ipAddressesByDeviceID
        self.mdnsServicesByDeviceID = mdnsServicesByDeviceID
        self.updatedAliases = updatedAliases
        self.aliasToCanonicalID = aliasToCanonicalID
        self.migratedOverrides = migratedOverrides
    }
}

/// Deduplicates and merges devices discovered across multiple interfaces and
/// protocols (wired Ethernet, Wi-Fi, Bonjour/mDNS, Tailscale, telemetry, and
/// Local AI) using site-scoped transitive union-find matching and canonical IDs.
public enum DeviceDeduplicator {
    /// Parses a Bonjour/mDNS instance name to extract any `<12-hex-MAC>@` prefix
    /// (used by `_raop._tcp` AirPlay Audio) and strip trailing service/collision
    /// parentheticals such as `(SMB)`, `(AFP)`, `(HTTP)`, or `(2)`.
    public static func parseBonjourInstanceName(_ raw: String) -> (cleanName: String, embeddedMAC: String?) {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var embeddedMAC: String? = nil

        if let atIdx = name.firstIndex(of: "@") {
            let prefix = String(name[..<atIdx])
            let macHex = prefix.lowercased().filter { $0.isHexDigit }
            if prefix.count == 12 && macHex.count == 12 && macHex != "ffffffffffff" && macHex != "000000000000" {
                var formatted = ""
                let chars = Array(macHex)
                for i in stride(from: 0, to: 12, by: 2) {
                    if !formatted.isEmpty { formatted.append(":") }
                    formatted.append(chars[i])
                    formatted.append(chars[i + 1])
                }
                embeddedMAC = formatted
                name = String(name[name.index(after: atIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        // Strip trailing parenthetical service labels or numeric collision suffixes
        let stripSuffixes = ["(smb)", "(afp)", "(http)", "(https)", "(airplay)", "(ssh)", "(time machine)", "(printer)", "(ipp)"]
        var changed = true
        while changed {
            changed = false
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowered = trimmed.lowercased()
            for suffix in stripSuffixes where lowered.hasSuffix(suffix) {
                name = String(trimmed.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
            if !changed, let open = trimmed.lastIndex(of: "("), trimmed.hasSuffix(")") {
                let inside = trimmed[trimmed.index(after: open)..<trimmed.index(before: trimmed.endIndex)]
                if !inside.isEmpty && inside.allSatisfy(\.isNumber) {
                    name = String(trimmed[..<open]).trimmingCharacters(in: .whitespacesAndNewlines)
                    changed = true
                }
            }
        }

        return (name.trimmingCharacters(in: .whitespacesAndNewlines), embeddedMAC)
    }

    /// Normalizes a hostname or Bonjour instance name for cross-protocol matching.
    public static func canonicalHostname(_ raw: String) -> String? {
        var s = parseBonjourInstanceName(raw).cleanName.lowercased()
        while s.hasSuffix(".") { s.removeLast() }
        let suffixes = [".local", ".lan", ".home", ".home.arpa", ".example.invalid", ".invalid"]
        for suffix in suffixes where s.hasSuffix(suffix) {
            s.removeLast(suffix.count)
        }
        if let tsRange = s.range(of: ".ts.net") {
            let prefix = s[..<tsRange.lowerBound]
            if let dot = prefix.firstIndex(of: ".") {
                s = String(prefix[..<dot])
            } else {
                s = String(prefix)
            }
        }
        let cleaned = String(s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        guard cleaned.count >= 3 else { return nil }
        let generic: Set<String> = ["localhost", "router", "gateway", "device", "unknown", "lanhost", "localaiserver"]
        if generic.contains(cleaned) { return nil }
        return cleaned
    }

    public static func canonicalMAC(_ raw: String) -> String? {
        let hex = raw.lowercased().filter { $0.isHexDigit }
        guard hex.count == 12, hex != "ffffffffffff", hex != "000000000000" else { return nil }
        return hex
    }

    public static func canonicalIP(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostPart: String
        if trimmed.hasPrefix("[") {
            hostPart = String(trimmed.dropFirst().prefix(while: { $0 != "]" }))
        } else if trimmed.filter({ $0 == ":" }).count == 1 {
            hostPart = String(trimmed.prefix(while: { $0 != ":" }))
        } else {
            hostPart = trimmed
        }
        guard !hostPart.isEmpty else { return nil }
        if hostPart == "127.0.0.1" || hostPart == "::1" || hostPart == "0.0.0.0" { return nil }
        return hostPart.lowercased()
    }

    /// Maps `site-local` and `site-tailnet` into a shared local-mesh bucket so
    /// the local Tailscale peer merges with local ARP/Bonjour/Local AI, while
    /// keeping every other site isolated so identical private IPs across two
    /// different homes never merge.
    public static func siteBucket(for siteID: String) -> String {
        if siteID == "site-local" || siteID == "site-tailnet" {
            return "local-mesh"
        }
        return "site:\(siteID)"
    }

    /// Merges multi-protocol observations into deduplicated `DeviceNode` values.
    public static func merge(
        observations: [DiscoveryObservation],
        classifier: DeviceClassifier = DeviceClassifier()
    ) -> [DeviceNode] {
        mergeWithMetadata(observations: observations, classifier: classifier).nodes
    }

    /// Merges multi-protocol observations with canonical stable IDs, alias
    /// migration, control opt-in reapplication, and unioned IP/mDNS metadata.
    public static func mergeWithMetadata(
        observations: [DiscoveryObservation],
        classifier: DeviceClassifier = DeviceClassifier(),
        existingAliases: [String: String] = [:],
        controlOptIns: [String: ControlCapability] = [:]
    ) -> DeviceMergeResult {
        guard !observations.isEmpty else {
            return DeviceMergeResult(updatedAliases: existingAliases)
        }

        var parent = Array(0..<observations.count)
        func find(_ i: Int) -> Int {
            var x = i
            while parent[x] != x {
                parent[x] = parent[parent[x]]
                x = parent[x]
            }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[rb] = ra }
        }

        var keyToIndex: [String: Int] = [:]
        func registerKey(_ key: String, for index: Int) {
            if let existing = keyToIndex[key] {
                union(existing, index)
            } else {
                keyToIndex[key] = index
            }
        }

        for (idx, obs) in observations.enumerated() {
            let bucket = siteBucket(for: obs.siteID)
            registerKey("\(bucket)|id:\(obs.stableID)", for: idx)
            if obs.isSelfHost {
                registerKey("\(bucket)|self-host", for: idx)
            }
            for mac in obs.macAddresses {
                if let c = canonicalMAC(mac) { registerKey("\(bucket)|mac:\(c)", for: idx) }
            }
            for ip in obs.ipAddresses {
                if let c = canonicalIP(ip) { registerKey("\(bucket)|ip:\(c)", for: idx) }
            }
            for host in obs.hostnames + [obs.name] {
                if let c = canonicalHostname(host) { registerKey("\(bucket)|host:\(c)", for: idx) }
            }
        }

        var groups: [Int: [DiscoveryObservation]] = [:]
        for (idx, obs) in observations.enumerated() {
            groups[find(idx), default: []].append(obs)
        }

        var mergedNodes: [DeviceNode] = []
        var ipMap: [String: [String]] = [:]
        var mdnsMap: [String: [String]] = [:]
        var updatedAliases = existingAliases
        var cycleMap: [String: String] = [:]
        var migratedOverrides: [String: String] = [:]

        mergedNodes.reserveCapacity(groups.count)
        for root in groups.keys.sorted() {
            guard let group = groups[root], !group.isEmpty else { continue }
            let resolved = mergeGroup(
                group,
                classifier: classifier,
                existingAliases: existingAliases,
                controlOptIns: controlOptIns
            )
            let node = resolved.node
            mergedNodes.append(node)

            for obs in group {
                updatedAliases[obs.stableID] = node.id
                cycleMap[obs.stableID] = node.id
            }
            updatedAliases[node.id] = node.id
            cycleMap[node.id] = node.id

            if let overrideCat = node.manualCategoryOverride {
                migratedOverrides[node.id] = overrideCat
            }

            var ips: [String] = []
            var seenIPs: Set<String> = []
            var services: Set<String> = []
            for obs in group {
                for rawIP in obs.ipAddresses {
                    let clean = canonicalIP(rawIP) ?? rawIP
                    if !clean.isEmpty, seenIPs.insert(clean).inserted {
                        ips.append(clean)
                    }
                }
                services.formUnion(obs.mdnsServices)
            }
            if !ips.isEmpty { ipMap[node.id] = ips }
            if !services.isEmpty { mdnsMap[node.id] = services.sorted() }
        }

        let sorted = mergedNodes.sorted { ($0.effectiveCategory, $0.name, $0.id) < ($1.effectiveCategory, $1.name, $1.id) }
        return DeviceMergeResult(
            nodes: sorted,
            ipAddressesByDeviceID: ipMap,
            mdnsServicesByDeviceID: mdnsMap,
            updatedAliases: updatedAliases,
            aliasToCanonicalID: cycleMap,
            migratedOverrides: migratedOverrides
        )
    }

    private static func isLocallyAdministeredMAC(_ hex: String) -> Bool {
        guard hex.count >= 2, let byte = UInt8(hex.prefix(2), radix: 16) else { return false }
        return (byte & 0x02) != 0
    }

    private static func chooseCanonicalID(
        for group: [DiscoveryObservation],
        ranked: [DiscoveryObservation],
        existingAliases: [String: String]
    ) -> String {
        // 1. Reuse any previously persisted canonical ID matched by an alias
        for obs in ranked {
            if let existing = existingAliases[obs.stableID] {
                return existing
            }
        }
        // 2. Prefer deterministic non-private MAC-derived canonical ID when available
        let sortedMACs = group.flatMap(\.macAddresses)
            .compactMap(canonicalMAC)
            .sorted()
        if let globalMAC = sortedMACs.first(where: { !isLocallyAdministeredMAC($0) }) {
            return "mac-\(globalMAC)"
        }
        if let anyMAC = sortedMACs.first {
            return "mac-\(anyMAC)"
        }
        // 3. Fallback to highest-priority observation's stableID
        return ranked[0].stableID
    }

    private static func mergeGroup(
        _ group: [DiscoveryObservation],
        classifier: DeviceClassifier,
        existingAliases: [String: String],
        controlOptIns: [String: ControlCapability]
    ) -> (node: DeviceNode, canonicalID: String) {
        let ranked = group.sorted { sourcePriority($0.source) < sourcePriority($1.source) }
        let primary = ranked[0]
        let canonicalID = chooseCanonicalID(for: group, ranked: ranked, existingAliases: existingAliases)

        let bestName = ranked.first(where: { !$0.name.hasPrefix("LAN Host") && $0.name != "Local AI Server" })?.name ?? primary.name
        let bestKind = group.map(\.kind).max { kindSpecificity($0) < kindSpecificity($1) } ?? .unknown
        let bestReachability = group.map(\.reachability).max { reachabilityRank($0) < reachabilityRank($1) } ?? .unknown
        let latestSeen = group.compactMap(\.lastSeen).max()

        var capabilities: Set<DeviceCapability> = []
        var services: Set<String> = []
        var sources: [String] = []
        var os: String? = nil
        var vendor: String? = nil
        var parentID: String? = nil
        var isTrackWhenOffline = false
        var bestControl: ControlCapability = .readOnly

        for obs in ranked {
            capabilities.formUnion(obs.capabilities)
            services.formUnion(obs.mdnsServices)
            if !sources.contains(obs.source) { sources.append(obs.source) }
            if os == nil, let o = obs.operatingSystem, !o.isEmpty { os = o }
            if vendor == nil, let v = obs.vendor, !v.isEmpty, v != "Private MAC", v != "Private Wi-Fi" { vendor = v }
            if parentID == nil, let p = obs.parentID { parentID = p }
            if obs.isTrackWhenOffline { isTrackWhenOffline = true }
            if obs.control.isEnabled || !obs.control.supportedActions.isEmpty {
                bestControl = obs.control
            }
        }

        // Reapply persisted control opt-in across canonical ID and observation aliases
        let allIDs = [canonicalID] + group.map(\.stableID)
        for candidateID in allIDs {
            if let savedControl = controlOptIns[candidateID] {
                bestControl = savedControl
                capabilities.insert(.controllable)
                break
            }
        }

        let hardwareParts: [String] = {
            var parts: [String] = []
            if let hw = ranked.compactMap(\.hardware).first(where: { !$0.isEmpty }) {
                parts.append(hw)
            } else if let os {
                parts.append(os)
            } else if let vendor {
                parts.append(vendor)
            }
            if sources.count > 1 {
                let tags = sources.map { formatSourceLabel($0) }.joined(separator: " + ")
                if !parts.contains(where: { $0.contains(tags) }) {
                    parts.append(tags)
                }
            }
            return parts
        }()

        // Resolve manual override across canonical ID and every observation ID in the group
        let manualOverride = allIDs.compactMap { classifier.manualOverrides[$0] }.first(where: { classifier.category(id: $0) != nil })

        let hints = ClassificationHints(
            deviceKind: bestKind,
            operatingSystem: os,
            mdnsServices: Array(services).sorted(),
            vendor: vendor,
            probeSource: primary.source,
            name: bestName
        )

        let resolvedSiteID = group.contains(where: { $0.siteID == "site-local" }) ? "site-local" : primary.siteID

        var node = DeviceNode(
            id: canonicalID,
            siteID: resolvedSiteID,
            parentID: parentID,
            name: bestName,
            hardware: hardwareParts.isEmpty ? nil : hardwareParts.joined(separator: " · "),
            kind: bestKind,
            manualCategoryOverride: manualOverride,
            reachability: bestReachability,
            lastSeen: latestSeen,
            isTrackWhenOffline: isTrackWhenOffline,
            capabilities: capabilities,
            control: bestControl
        )
        node = classifier.classify(node, hints: hints)
        if let manualOverride, classifier.category(id: manualOverride) != nil {
            node.manualCategoryOverride = manualOverride
        }
        return (node, canonicalID)
    }

    private static func sourcePriority(_ source: String) -> Int {
        switch source.lowercased() {
        case "tailscale": 0
        case "telemetry": 1
        case "miio": 2
        case "mdns": 3
        case "localai": 4
        case "arp": 5
        default: 6
        }
    }

    private static func kindSpecificity(_ kind: DeviceKind) -> Int {
        switch kind {
        case .unknown: 0
        case .hub: 1
        case .mediaPlayer, .smartHome: 2
        case .appleTV, .homePod, .smartSpeaker: 3
        case .computer, .server, .singleBoardComputer, .phone, .tablet, .nas, .router, .accessPoint,
             .bluetoothController, .light, .sensor, .appliance: 5
        }
    }

    private static func reachabilityRank(_ r: DeviceReachability) -> Int {
        switch r {
        case .unknown: 0
        case .offline: 1
        case .sleeping: 2
        case .online: 3
        }
    }

    private static func formatSourceLabel(_ source: String) -> String {
        switch source.lowercased() {
        case "tailscale": "Tailscale"
        case "arp": "LAN"
        case "mdns": "Bonjour"
        case "miio": "MiIO"
        case "localai": "Local AI"
        case "telemetry": "Telemetry"
        default: source.capitalized
        }
    }
}
