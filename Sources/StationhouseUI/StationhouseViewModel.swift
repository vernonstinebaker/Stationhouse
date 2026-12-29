import Foundation
import Observation
import StationhouseKit

public enum StationhouseTab: String, CaseIterable, Identifiable, Sendable {
    case devices
    case tree
    case agents
    case activity
    case localAI
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .devices: "Devices"
        case .tree: "Tree"
        case .agents: "Agents"
        case .activity: "Activity"
        case .localAI: "Local AI"
        case .settings: "Settings"
        }
    }

    public var symbolName: String {
        switch self {
        case .devices: "square.grid.2x2"
        case .tree: "list.bullet.indent"
        case .agents: "point.3.connected.trianglepath.dotted"
        case .activity: "waveform.path.ecg"
        case .localAI: "cpu"
        case .settings: "gearshape"
        }
    }
}

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case sites
    case categories
    case overrides
    case controls
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .sites: "Sites"
        case .categories: "Categories"
        case .overrides: "Overrides"
        case .controls: "Controls"
        case .about: "About"
        }
    }

    public var subtitle: String {
        switch self {
        case .sites: "Manage homes, apartments, and remote cloud hosts."
        case .categories: "Built-in and custom device groups shown in the dashboard."
        case .overrides: "Manual category choices survive automatic rediscovery."
        case .controls: "Opt-in, authenticated dry-run seam. Disabled by default."
        case .about: "Version stamp, architecture, and read-only guarantees."
        }
    }

    public var symbolName: String {
        switch self {
        case .sites: "building.2"
        case .categories: "folder"
        case .overrides: "arrow.triangle.branch"
        case .controls: "lock.shield"
        case .about: "info.circle"
        }
    }
}

@MainActor
@Observable
public final class StationhouseViewModel {
    public var selectedTab: StationhouseTab = .devices
    public var selectedSettingsSection: SettingsSection = .sites
    /// `nil` means "All Sites".
    public var selectedSiteID: String? = "site-primary"
    public var selectedCategoryID: String? = nil
    public var hideOfflineDevices: Bool = false
    public var searchText: String = ""
    public var isRefreshing: Bool = false
    public var isAppActive: Bool = true
    public private(set) var activePollingCadence: PollingCadence = PollingPolicy.cadence(
        for: PollingContext(isAppActive: true, isOnBattery: false, isLowPowerMode: false)
    )
    public var lastErrorMessage: String? = nil
    public var isStoreCorrupted: Bool = false
    public var isEmptyStateForced: Bool = false
    public var isDemoMode: Bool = false
    public var tailscaleStatusNote: String? = nil
    public var now: Date

    public var sites: [Site]
    public var devices: [DeviceNode]
    public var classifier: DeviceClassifier
    public var deviceIDAliases: [String: String] = [:]
    public var controlOptIns: [String: ControlCapability] = [:]
    public var tailscalePeers: [TailscalePeer]
    public var trafficSeries: [TrafficSample]
    public var trafficSeriesByPeer: [String: [TrafficSample]] = [:]
    public var telemetryByDevice: [String: StatV2Snapshot]
    public var memoryPeaksByDevice: [String: MemoryPeakRecord] = [:]
    public var cpuHistoryByDevice: [String: [Double]] = [:]
    public var latencyMSByDevice: [String: Double] = [:]
    public var ipAddressesByDeviceID: [String: [String]] = [:]
    public var mdnsServicesByDeviceID: [String: [String]] = [:]
    public var scannedPortsByDeviceID: [String: [ScannedPort]] = [:]
    public var scanningDeviceIDs: Set<String> = []
    public var showOfflineTailscalePeers: Bool = false
    public var arpEntryCount: Int = 0
    public var bonjourRecordCount: Int = 0
    public var localAIStatuses: [LocalAIStatus]
    public var activityEvents: [ActivityEvent]
    public var controlAuditLog: [ControlAuditEntry] = []

    public var selectedGateway: DeviceNode? = nil
    public var selectedDeviceDetail: DeviceNode? = nil
    public var siteEditorDraft: SiteEditorDraft? = nil
    public var categoryEditorDraft: CategoryEditorDraft? = nil

    private let storeFile: any StorePersisting
    private let persistenceActor: StorePersistenceActor?
    private let controlExecutor = AuthenticatedControlExecutor()
    private let controlAuthenticator: any ControlAuthenticating
    private let liveProvider = LiveDataProvider()
    private let collectorClient: CollectorClient
    private var siteRegistry = SiteRegistry()
    private var siteBackoff = SiteProbeBackoff(baseInterval: 30, maxInterval: 600)
    private var lastCollectorAttemptBySite: [String: Date] = [:]
    private var activityLog = ActivityLog(maxEntries: 200)
    private var memoryPeakTracker = MemoryPeakTracker()
    private var pollTask: Task<Void, Never>? = nil

    public static func defaultDiskStore() -> DiskStoreFile {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = appSupport.appendingPathComponent("Stationhouse/store.json")
        return DiskStoreFile(url: url)
    }

    public init(
        storeFile: any StorePersisting = InMemoryStoreFile(),
        collectorHTTP: any HTTPFetching = URLSessionHTTPFetcher(),
        controlAuthenticator: any ControlAuthenticating = DryRunStubAuthenticator(),
        loadDemoFixtures: Bool = false,
        now: Date = Date()
    ) {
        self.storeFile = storeFile
        self.persistenceActor = (storeFile is DiskStoreFile) ? StorePersistenceActor(storeFile: storeFile) : nil
        self.controlAuthenticator = controlAuthenticator
        self.collectorClient = CollectorClient(http: collectorHTTP, timeoutSeconds: 3.0)
        self.isDemoMode = loadDemoFixtures
        self.now = loadDemoFixtures ? DemoFixtureData.referenceDate : now
        if loadDemoFixtures {
            self.sites = DemoFixtureData.sites()
            self.devices = DemoFixtureData.devices()
            self.classifier = DeviceClassifier()
            let demoPeers = DemoFixtureData.tailscalePeers()
            let demoSeries = DemoFixtureData.trafficSeries()
            self.tailscalePeers = demoPeers
            self.trafficSeries = demoSeries
            var byPeer: [String: [TrafficSample]] = [:]
            for (idx, peer) in demoPeers.enumerated() where peer.isOnline {
                let phase = Double(idx) * 1.4
                let scale = idx == 1 ? 1.15 : (idx == 2 ? 0.65 : 0.45)
                byPeer[peer.id] = demoSeries.enumerated().map { sIdx, sample in
                    let t = Double(sIdx)
                    let mod = 0.55 + 0.45 * sin(t * 0.35 + phase)
                    return TrafficSample(
                        timestamp: sample.timestamp,
                        rxBytesPerSecond: sample.rxBytesPerSecond * scale * mod,
                        txBytesPerSecond: sample.txBytesPerSecond * scale * (1.15 - mod * 0.4)
                    )
                }
            }
            self.trafficSeriesByPeer = byPeer
            let demoTelemetry = DemoFixtureData.telemetryByDevice()
            self.telemetryByDevice = demoTelemetry
            var seededTracker = MemoryPeakTracker()
            for (deviceID, snapshot) in demoTelemetry {
                seededTracker.record(deviceID: deviceID, snapshot: snapshot)
            }
            // Seed realistic earlier session peaks to showcase normal & elevated high-water marks
            seededTracker.record(
                deviceID: "dev-desk-mini",
                snapshot: StatV2Snapshot(
                    version: .v2,
                    memUsedMB: 16_384,
                    memTotalMB: 24_576,
                    sampledAt: DemoFixtureData.referenceDate.addingTimeInterval(-900)
                )
            )
            seededTracker.record(
                deviceID: "vps-edge",
                snapshot: StatV2Snapshot(
                    version: .v2,
                    memUsedMB: 3_620,
                    memTotalMB: 4_096,
                    sampledAt: DemoFixtureData.referenceDate.addingTimeInterval(-420)
                )
            )
            self.memoryPeakTracker = seededTracker
            self.memoryPeaksByDevice = seededTracker.allPeaks
            self.cpuHistoryByDevice = [
                "dev-desk-mini": [14, 16, 15, 22, 19, 17, 18, 20, 18],
                "dev-spark": [5, 7, 6, 8, 9, 6, 5, 7, 6]
            ]
            self.localAIStatuses = DemoFixtureData.localAIStatuses()
            self.ipAddressesByDeviceID = [
                "dev-desk-mini": ["192.0.2.10", "198.51.100.10"],
                "dev-spark": ["192.0.2.12", "198.51.100.12"],
                "dev-nas": ["192.0.2.20"],
                "dev-router": ["192.0.2.1"],
                "dev-ap": ["192.0.2.21"],
                "gw-hallway": ["192.0.2.42"],
                "dev-atv": ["192.0.2.60"],
                "dev-homepod": ["192.0.2.61"],
                "vps-edge": ["198.51.100.20"]
            ]
            self.mdnsServicesByDeviceID = [
                "dev-desk-mini": ["_airplay._tcp", "_raop._tcp"],
                "dev-nas": ["_smb._tcp"],
                "dev-atv": ["_airplay._tcp"],
                "dev-homepod": ["_airplay._tcp", "_raop._tcp"],
                "gw-hallway": ["_miio._udp", "_hap._tcp"]
            ]
            self.scannedPortsByDeviceID = [
                "dev-desk-mini": [
                    ScannedPort(port: 5280, serviceName: "Telemetry Agent"),
                    ScannedPort(port: 5801, serviceName: "LLMServerPlus"),
                    ScannedPort(port: 8889, serviceName: "TensorFold")
                ],
                "dev-spark": [
                    ScannedPort(port: 22, serviceName: "SSH"),
                    ScannedPort(port: 5280, serviceName: "Telemetry Agent"),
                    ScannedPort(port: 8888, serviceName: "TensorFold / vLLM")
                ]
            ]
            self.activityEvents = DemoFixtureData.activityEvents()
            self.selectedSiteID = "site-primary"
        } else {
            let loaded: StationhouseStore
            do {
                loaded = try storeFile.load()
                self.isStoreCorrupted = false
            } catch let error as StoreLoadError {
                loaded = .empty()
                self.isStoreCorrupted = true
                switch error {
                case .corruptFile(let backupURL, _):
                    if let backupURL {
                        self.lastErrorMessage = "Saved store was corrupt and preserved at \(backupURL.lastPathComponent). Fix or remove it before saving."
                    } else {
                        self.lastErrorMessage = "Saved store was corrupt and could not be decoded. Overwriting is paused to protect your data."
                    }
                }
            } catch {
                loaded = .empty()
                self.isStoreCorrupted = true
                self.lastErrorMessage = "Failed to load saved store: \(error.localizedDescription)"
            }
            self.sites = loaded.sites
            self.devices = loaded.devices
            self.classifier = loaded.classifier
            self.deviceIDAliases = loaded.deviceIDAliases
            self.controlOptIns = loaded.controlOptIns
            self.tailscalePeers = []
            self.trafficSeries = []
            self.telemetryByDevice = [:]
            self.localAIStatuses = []
            self.activityEvents = loaded.activityEvents
            for event in loaded.activityEvents {
                // Seed transition memory without re-emitting
                _ = event
            }
            self.selectedSiteID = nil
            if self.sites.isEmpty {
                self.sites = [
                    Site(id: "site-tailnet", name: "Tailnet", kind: .tailnet, connectivity: .offline, sortOrder: 0),
                    Site(id: "site-local", name: "Home LAN", kind: .home, connectivity: .online, lastSeen: now, sortOrder: 1)
                ]
            } else if let idx = self.sites.firstIndex(where: { $0.id == "site-local" && $0.name == "This Mac" }) {
                self.sites[idx].name = "Home LAN"
            }
            // Migrate legacy built-in "Home" category label to clearer "Smart Home"
            if let homeCat = self.classifier.category(id: DeviceCategory.home.id),
               homeCat.isBuiltIn,
               homeCat.displayName == "Home" {
                try? self.classifier.renameCategory(id: DeviceCategory.home.id, to: "Smart Home")
            }
        }
    }

    public var selectedSite: Site? {
        guard let selectedSiteID else { return nil }
        return sites.first { $0.id == selectedSiteID }
    }

    public var siteSwitcherItems: [SiteSwitcherItem] {
        DashboardFormatting.siteSwitcherItems(sites: sites)
    }

    public var visibleDevices: [DeviceNode] {
        filteredDevices(categoryID: selectedCategoryID)
    }

    public func deviceCount(forCategoryID categoryID: String?) -> Int {
        filteredDevices(categoryID: categoryID).count
    }

    private func filteredDevices(categoryID: String?) -> [DeviceNode] {
        if isEmptyStateForced { return [] }
        let tree = DeviceTree(nodes: scopedDevices)
        let topLevel = tree.roots
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = topLevel.filter { node in
            if hideOfflineDevices, node.reachability == .offline {
                return false
            }
            if let categoryID, node.effectiveCategory != categoryID {
                return false
            }
            if query.isEmpty { return true }
            if node.name.lowercased().contains(query) ||
                (node.hardware?.lowercased().contains(query) ?? false) ||
                node.kind.rawValue.lowercased().contains(query) {
                return true
            }
            if ipAddressesByDeviceID[node.id]?.contains(where: { $0.lowercased().contains(query) }) == true {
                return true
            }
            if tree.children(of: node.id).contains(where: { child in
                child.name.lowercased().contains(query) ||
                (child.hardware?.lowercased().contains(query) ?? false)
            }) {
                return true
            }
            return false
        }
        return filtered.sorted { ($0.effectiveCategory, $0.name) < ($1.effectiveCategory, $1.name) }
    }

    public var scopedDevices: [DeviceNode] {
        if isEmptyStateForced { return [] }
        if let selectedSiteID {
            if selectedSiteID == "site-tailnet" {
                return devices.filter { ($0.siteID == "site-tailnet" || $0.capabilities.contains(.tailscalePeer)) && $0.isVisible }
            }
            return devices.filter { $0.siteID == selectedSiteID && $0.isVisible }
        }
        return devices.filter(\.isVisible)
    }

    public var groupedDevices: [(category: DeviceCategory, devices: [DeviceNode])] {
        let grouped = DashboardGrouping.groupedByEffectiveCategory(devices: visibleDevices, classifier: classifier)
        return classifier.sortedCategories.compactMap { category in
            guard let items = grouped[category.id], !items.isEmpty else { return nil }
            return (category, items)
        }
    }

    public func children(of gateway: DeviceNode) -> [DeviceNode] {
        DeviceTree(nodes: devices.filter { $0.siteID == gateway.siteID }).children(of: gateway.id)
    }

    public func aiStatuses(for device: DeviceNode) -> [LocalAIStatus] {
        localAIStatuses.filter { status in
            if let hostID = status.hostDeviceID {
                if hostID == device.id { return true }
                if let canonical = deviceIDAliases[hostID], canonical == device.id { return true }
            }
            if isDemoMode {
                if device.id == "dev-desk-mini" && status.endpointID == "mlx-local" { return true }
                if device.id == "dev-spark" && status.endpointID == "spark-vllm" { return true }
            }
            return false
        }
    }

    public func scanPorts(for device: DeviceNode) async {
        guard !scanningDeviceIDs.contains(device.id) else { return }
        guard let hostIP = ipAddressesByDeviceID[device.id]?.first(where: { !$0.contains(":") && $0 != "127.0.0.1" }) else {
            return
        }
        scanningDeviceIDs.insert(device.id)
        defer { scanningDeviceIDs.remove(device.id) }
        let ports = await DeepLANProbe.scanPorts(host: hostIP)
        scannedPortsByDeviceID[device.id] = ports
    }

    public func siteName(for siteID: String) -> String {
        sites.first { $0.id == siteID }?.name ?? siteID
    }

    public var onlineDeviceCount: Int {
        scopedDevices.filter { $0.reachability == .online }.count
    }

    public var sleepingOrOfflineCount: Int {
        scopedDevices.filter { $0.reachability == .sleeping || $0.reachability == .offline }.count
    }

    public var healthyAICount: Int {
        localAIStatuses.filter { $0.health == .healthy }.count
    }

    public var latestRxRate: Double? { trafficSeries.last?.rxBytesPerSecond }
    public var latestTxRate: Double? { trafficSeries.last?.txBytesPerSecond }

    // MARK: Actions

    public func setAppActive(_ active: Bool) {
        let wasActive = isAppActive
        isAppActive = active
        activePollingCadence = PollingPolicy.cadence(for: PowerStateReader.currentContext(isAppActive: active))
        if active && !wasActive && !isDemoMode && pollTask != nil {
            pollTask?.cancel()
            pollTask = nil
            startLivePolling()
        }
    }

    public func startLivePolling() {
        guard !isDemoMode, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                let context = PowerStateReader.currentContext(isAppActive: self.isAppActive)
                let cadence = PollingPolicy.cadence(for: context)
                self.activePollingCadence = cadence
                if !cadence.shouldPausePolling {
                    await self.refresh(
                        forceLANDiscovery: false,
                        lanDiscoveryInterval: cadence.lanDiscoveryInterval
                    )
                }
                let sleepSeconds = max(5, Int(cadence.fastPollInterval))
                try? await Task.sleep(for: .seconds(sleepSeconds))
            }
        }
    }

    public func refresh(
        forceLANDiscovery: Bool = true,
        lanDiscoveryInterval: TimeInterval = 60
    ) async {
        // Red-team guard: prevent overlapping concurrent refresh runs
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        if !isStoreCorrupted {
            lastErrorMessage = nil
        }
        let sampleTime = Date()

        if isDemoMode {
            try? await Task.sleep(for: .milliseconds(200))
            return
        }

        let result = await liveProvider.probe(
            forceLANDiscovery: forceLANDiscovery,
            lanDiscoveryInterval: lanDiscoveryInterval,
            at: sampleTime
        )
        let lanSampleTime = result.lanCapturedAt ?? sampleTime
        now = sampleTime
        localAIStatuses = result.aiStatuses
        arpEntryCount = result.arpEntries.count
        bonjourRecordCount = result.bonjourRecords.count

        var observations: [DiscoveryObservation] = []
        var selfHostName: String? = nil
        let localIPs = result.localHostAddresses.ipAddresses
        let localMACs = result.localHostAddresses.macAddresses

        // 1. Live Tailscale peers (with Direct / Relay / Offline paths & TailscaleIPs)
        if let tsState = result.tailscaleState {
            switch tsState {
            case .available(let status):
                tailscaleStatusNote = nil
                selfHostName = status.selfPeer.hostName
                let allPeers = [status.selfPeer] + status.peers
                tailscalePeers = allPeers
                trafficSeries = await liveProvider.aggregateTrafficSeries(for: allPeers)
                var byPeer: [String: [TrafficSample]] = [:]
                for peer in allPeers where peer.isOnline {
                    let samples = await liveProvider.trafficSeries(for: peer.id)
                    if !samples.isEmpty {
                        byPeer[peer.id] = samples
                    }
                }
                trafficSeriesByPeer = byPeer

                if let idx = sites.firstIndex(where: { $0.id == "site-tailnet" }) {
                    sites[idx] = SiteReachability.afterSuccessfulProbe(sites[idx], at: sampleTime)
                }

                for peer in allPeers {
                    let isSelf = (peer.id == status.selfPeer.id)
                    let inferredKind: DeviceKind = {
                        let os = peer.os.lowercased()
                        let n = peer.hostName.lowercased()
                        if os == "ios" { return .phone }
                        if os == "ipados" { return .tablet }
                        if os.contains("tvos") { return .appleTV }
                        if n.contains("spark") || n.contains("gpu") { return .server }
                        if n.contains("pi") || n.contains("orangepi") || n.contains("radxa") { return .singleBoardComputer }
                        if n.contains("nas") || n.contains("terra") || n.contains("synology") { return .nas }
                        if n.contains("router") || n.contains("gw") { return .router }
                        if peer.isExitNode { return .server }
                        return .computer
                    }()
                    let hardwareParts = [
                        peer.os.isEmpty ? nil : peer.os,
                        peer.isExitNode ? "Exit Node" : nil,
                        peer.path.displayLabel
                    ].compactMap { $0 }
                    var ips = peer.tailscaleIPs
                    if let cur = peer.currentAddress, !cur.isEmpty { ips.append(cur) }
                    if isSelf {
                        ips.append(contentsOf: localIPs.sorted())
                    }
                    observations.append(DiscoveryObservation(
                        stableID: "ts-\(peer.id)",
                        siteID: "site-tailnet",
                        name: peer.hostName,
                        hostnames: [peer.hostName, peer.dnsName].filter { !$0.isEmpty },
                        ipAddresses: ips,
                        hardware: hardwareParts.joined(separator: " · "),
                        operatingSystem: peer.os.isEmpty ? nil : peer.os,
                        kind: inferredKind,
                        reachability: peer.isOnline ? .online : .offline,
                        lastSeen: peer.isOnline ? sampleTime : nil,
                        isTrackWhenOffline: true,
                        capabilities: [.tailscalePeer],
                        source: "tailscale",
                        isSelfHost: isSelf
                    ))
                }
            case .unavailable(let reason):
                tailscaleStatusNote = reason
                if let idx = sites.firstIndex(where: { $0.id == "site-tailnet" }) {
                    sites[idx] = SiteReachability.afterFailedProbe(sites[idx])
                }
            }
        }

        // 2. Live kernel ARP / neighbor table hosts (wired & Wi-Fi LAN)
        let routerVendors: Set<String> = Set(result.arpEntries.compactMap { entry -> String? in
            guard entry.ipAddress.hasSuffix(".1"), !DeepLANProbe.isVirtualBridgeIP(entry.ipAddress) else { return nil }
            let v = DeepLANProbe.vendorHint(forMAC: entry.macAddress)
            return (v == nil || v == "Private Wi-Fi") ? nil : v
        })

        for entry in result.arpEntries {
            let rawVendor = DeepLANProbe.vendorHint(forMAC: entry.macAddress)
            let isGatewayIP = entry.ipAddress.hasSuffix(".1")
            let isBridge = DeepLANProbe.isVirtualBridgeIP(entry.ipAddress) && DeepLANProbe.isLocallyAdministeredMAC(entry.macAddress)
            let isPrivateMAC = (rawVendor == "Private Wi-Fi")
            let shortOctet = (entry.ipAddress.split(separator: ".").last).map(String.init) ?? "LAN"

            let vendor: String? = isBridge ? nil : rawVendor
            let inferredKind: DeviceKind = {
                if isBridge { return .hub }
                if let v = vendor?.lowercased() {
                    if v.contains("xiaomi") || v.contains("imilab") || v.contains("lumi") || v.contains("aqara") || v.contains("mijia") {
                        return .bluetoothController
                    }
                    if v.contains("roborock") || v.contains("dreame") || v.contains("zhimi") || v.contains("viomi") || v.contains("yeelight") || v.contains("lierda") || v.contains("hue") {
                        return .smartHome
                    }
                    if v.contains("xunlong") || v.contains("orangepi") || v.contains("radxa") || v.contains("raspberry") {
                        return .singleBoardComputer
                    }
                    if v.contains("espressif") || v.contains("nest") || v.contains("resideo") || v.contains("ecobee") {
                        return .sensor
                    }
                    if v.contains("synology") || v.contains("qnap") || v.contains("terramaster") {
                        return .nas
                    }
                    if v.contains("ubiquiti") || v.contains("tp-link") || v.contains("netgear") || v.contains("cisco") {
                        return isGatewayIP ? .router : .accessPoint
                    }
                    if v.contains("asus") {
                        return isGatewayIP ? .router : .unknown
                    }
                    if v.contains("sonos") { return .smartSpeaker }
                    if v.contains("apple") { return .computer }
                }
                return isGatewayIP ? .router : .unknown
            }()

            let displayName: String = {
                if let host = entry.hostname, !host.isEmpty { return host }
                if isBridge { return "Virtual Bridge (.\(shortOctet))" }
                if isPrivateMAC { return isGatewayIP ? "Virtual Gateway (.\(shortOctet))" : "Private Wi-Fi (.\(shortOctet))" }
                if let v = vendor {
                    if isGatewayIP && (inferredKind == .router) {
                        return "\(v) Router (.\(shortOctet))"
                    }
                    if !isGatewayIP && inferredKind == .accessPoint && routerVendors.contains(v) {
                        return "\(v) Mesh / AP (.\(shortOctet))"
                    }
                    if v.lowercased().contains("asus") && !isGatewayIP {
                        return "ASUS Device (.\(shortOctet))"
                    }
                    return "\(v) (.\(shortOctet))"
                }
                return "LAN Host .\(shortOctet)"
            }()

            let hardwareLabel: String = {
                if isBridge { return "\(entry.ipAddress) · Local VM Bridge" }
                if isPrivateMAC { return "\(entry.ipAddress) · Randomized MAC" }
                return [entry.ipAddress, vendor].compactMap { $0 }.joined(separator: " · ")
            }()

            let isSelfInterface = localIPs.contains(entry.ipAddress) ||
                (DeviceDeduplicator.canonicalMAC(entry.macAddress).map { localMACs.contains($0) } ?? false)
            observations.append(DiscoveryObservation(
                stableID: "arp-\(entry.macAddress)",
                siteID: "site-local",
                name: displayName,
                hostnames: entry.hostname.map { [$0] } ?? [],
                ipAddresses: [entry.ipAddress],
                macAddresses: [entry.macAddress],
                hardware: hardwareLabel,
                vendor: vendor,
                kind: inferredKind,
                reachability: .online,
                lastSeen: lanSampleTime,
                isTrackWhenOffline: true,
                source: "arp",
                isSelfHost: isSelfInterface
            ))
        }

        // 3. Live Bonjour / mDNS discovered services (strip RAOP `<MAC>@` and `(SMB)` suffixes first)
        struct BonjourGroup {
            var displayName: String
            var services: Set<String> = []
            var macs: Set<String> = []
        }
        var bonjourGroups: [String: BonjourGroup] = [:]
        for rec in result.bonjourRecords {
            let parsed = DeviceDeduplicator.parseBonjourInstanceName(rec.name)
            let key = DeviceDeduplicator.canonicalHostname(parsed.cleanName) ?? parsed.cleanName.lowercased()
            guard !key.isEmpty else { continue }
            var group = bonjourGroups[key] ?? BonjourGroup(displayName: parsed.cleanName)
            if group.displayName.count < parsed.cleanName.count && !parsed.cleanName.contains("(") {
                group.displayName = parsed.cleanName
            }
            group.services.insert(rec.serviceType)
            if let mac = parsed.embeddedMAC { group.macs.insert(mac) }
            bonjourGroups[key] = group
        }
        for key in bonjourGroups.keys.sorted() {
            guard let group = bonjourGroups[key] else { continue }
            let services = Array(group.services).sorted()
            let kind = DeepLANProbe.kindFromServices(services, instanceName: group.displayName)
            let cleanServices = services.prefix(3).map {
                $0.replacingOccurrences(of: "._tcp", with: "")
                    .replacingOccurrences(of: "._udp", with: "")
                    .replacingOccurrences(of: "_", with: "")
            }.joined(separator: ", ")
            observations.append(DiscoveryObservation(
                stableID: "mdns-\(key)",
                siteID: "site-local",
                name: group.displayName,
                hostnames: [group.displayName],
                macAddresses: Array(group.macs).sorted(),
                mdnsServices: services,
                hardware: "Bonjour · \(cleanServices)",
                kind: kind,
                reachability: .online,
                lastSeen: lanSampleTime,
                isTrackWhenOffline: true,
                source: "mdns"
            ))
        }

        // 3b. Read-only MiIO hello-discovered Xiaomi hubs (merges onto ARP entry by IP)
        for rec in result.miioDevices {
            observations.append(DiscoveryObservation(
                stableID: "miio-\(rec.deviceIDHex)",
                siteID: "site-local",
                name: "Xiaomi Hub (\(rec.deviceIDHex.suffix(4)))",
                ipAddresses: [rec.ipAddress],
                hardware: "\(rec.ipAddress) · Xiaomi MiIO Hub",
                vendor: "Xiaomi",
                kind: .bluetoothController,
                reachability: .online,
                lastSeen: lanSampleTime,
                isTrackWhenOffline: true,
                source: "miio"
            ))
        }

        // 4. Live Local AI server node (merges onto self-host peer via `isSelfHost`)
        if result.aiStatuses.contains(where: { $0.health == .healthy }) {
            let loadedNames = result.aiStatuses.flatMap(\.loadedModels).map(\.id)
            observations.append(DiscoveryObservation(
                stableID: "local-ai-host",
                siteID: "site-local",
                name: selfHostName ?? "Local AI Server",
                hostnames: selfHostName.map { [$0] } ?? [],
                hardware: loadedNames.isEmpty ? "Local AI reachable" : "\(loadedNames.count) model(s) loaded",
                kind: .server,
                reachability: .online,
                lastSeen: sampleTime,
                isTrackWhenOffline: true,
                capabilities: [.localAI],
                source: "localai",
                isSelfHost: true
            ))
        }

        applyDiscoveryCycle(
            observations: observations,
            at: sampleTime,
            rawLatencyByID: result.latencyMSByDeviceID,
            rawTelemetryByID: result.telemetryByDeviceID
        )
        await pollConfiguredCollectors(at: sampleTime)
        pruneStaleCaches()
        persist()
    }

    /// Polls configured remote site `collectorEndpoint` URLs using `SiteProbeBackoff`
    /// and merges snapshots through `SiteRegistry` / `MultiSiteAggregator` without
    /// deleting last-known devices of unreachable or dormant sites.
    public func pollConfiguredCollectors(at sampleTime: Date) async {
        let remoteSites = sites.filter { $0.collectorEndpoint != nil && $0.id != "site-local" && $0.id != "site-tailnet" }
        guard !remoteSites.isEmpty else { return }

        for site in remoteSites {
            siteRegistry.upsertSite(site)
            let failures = siteRegistry.failureCount(for: site.id)
            guard siteBackoff.shouldProbe(siteID: site.id, failures: failures, lastAttempt: lastCollectorAttemptBySite[site.id], now: sampleTime),
                  let endpoint = site.collectorEndpoint else {
                continue
            }
            lastCollectorAttemptBySite[site.id] = sampleTime
            do {
                let snapshot = try await collectorClient.fetchSnapshot(from: endpoint)
                siteRegistry.recordSuccess(siteID: site.id, snapshot: snapshot, at: sampleTime)
            } catch {
                siteRegistry.recordFailure(siteID: site.id, at: sampleTime)
            }
        }

        // Sync updated site connectivity back into `sites`
        for updated in siteRegistry.sites {
            if let idx = sites.firstIndex(where: { $0.id == updated.id }) {
                sites[idx] = updated
            }
        }

        // Merge remote collector devices (namespaced) alongside local devices
        let remoteIDs = Set(remoteSites.map(\.id))
        let remoteNodes = siteRegistry.allDevices(classifier: classifier)
            .filter { remoteIDs.contains($0.siteID) }
        if !remoteNodes.isEmpty {
            let localAndExisting = devices.filter { !remoteIDs.contains($0.siteID) }
            devices = DeviceReconciler.reconcile(
                previous: localAndExisting + devices.filter { remoteIDs.contains($0.siteID) },
                incoming: localAndExisting + remoteNodes,
                aliases: deviceIDAliases,
                at: sampleTime
            )
            for node in remoteNodes {
                activityLog.record(device: node, at: sampleTime)
            }
            activityEvents = activityLog.events.reversed()
        }
    }

    private func pruneStaleCaches() {
        let liveIDs = Set(devices.map(\.id))
        latencyMSByDevice = latencyMSByDevice.filter { liveIDs.contains($0.key) }
        telemetryByDevice = telemetryByDevice.filter { liveIDs.contains($0.key) }
        scannedPortsByDeviceID = scannedPortsByDeviceID.filter { liveIDs.contains($0.key) }
        cpuHistoryByDevice = cpuHistoryByDevice.filter { liveIDs.contains($0.key) }
        memoryPeakTracker.prune(keepingDeviceIDs: liveIDs)
        memoryPeaksByDevice = memoryPeakTracker.allPeaks
        activityLog.prune(keepingDeviceIDs: liveIDs)
    }

    /// Merges one discovery cycle with canonical stable IDs, alias/override
    /// migration, control opt-in reapplication, offline retention, and
    /// canonicalized RTT/telemetry maps.
    public func applyDiscoveryCycle(
        observations: [DiscoveryObservation],
        at sampleTime: Date,
        rawLatencyByID: [String: Double] = [:],
        rawTelemetryByID: [String: StatV2Snapshot] = [:]
    ) {
        let mergeResult = DeviceDeduplicator.mergeWithMetadata(
            observations: observations,
            classifier: classifier,
            existingAliases: deviceIDAliases,
            controlOptIns: controlOptIns
        )
        deviceIDAliases = mergeResult.updatedAliases

        // Migrate any overrides that consolidated onto a canonical ID
        for (canonicalID, categoryID) in mergeResult.migratedOverrides {
            if classifier.manualOverrides[canonicalID] == nil {
                try? classifier.setManualOverride(deviceID: canonicalID, categoryID: categoryID)
            }
        }

        // Remap latency & telemetry onto canonical merged device IDs
        for (rawID, rtt) in rawLatencyByID {
            let canonical = mergeResult.aliasToCanonicalID[rawID] ?? deviceIDAliases[rawID] ?? rawID
            latencyMSByDevice[canonical] = rtt
        }
        for (rawID, snap) in rawTelemetryByID {
            let canonical = mergeResult.aliasToCanonicalID[rawID] ?? deviceIDAliases[rawID] ?? rawID
            telemetryByDevice[canonical] = snap
            memoryPeakTracker.record(deviceID: canonical, snapshot: snap)
            if let cpu = snap.cpuPercent {
                var series = cpuHistoryByDevice[canonical] ?? []
                series.append(Double(cpu))
                if series.count > 24 { series.removeFirst(series.count - 24) }
                cpuHistoryByDevice[canonical] = series
            }
        }
        if !rawTelemetryByID.isEmpty {
            memoryPeaksByDevice = memoryPeakTracker.allPeaks
        }

        // Retain tracked offline/sleeping devices from previous cycles
        let reconciled = DeviceReconciler.reconcile(
            previous: devices,
            incoming: mergeResult.nodes,
            aliases: deviceIDAliases,
            at: sampleTime
        )
        for node in reconciled {
            activityLog.record(device: node, at: sampleTime)
        }

        devices = reconciled
        for (id, ips) in mergeResult.ipAddressesByDeviceID {
            let prevIP = ipAddressesByDeviceID[id]?.first(where: { !$0.contains(":") && $0 != "127.0.0.1" })
            let nextIP = ips.first(where: { !$0.contains(":") && $0 != "127.0.0.1" })
            if let prevIP, let nextIP, prevIP != nextIP {
                scannedPortsByDeviceID[id] = nil
            }
            ipAddressesByDeviceID[id] = ips
        }
        for (id, svcs) in mergeResult.mdnsServicesByDeviceID {
            mdnsServicesByDeviceID[id] = svcs
        }

        // Never kick the user out of an empty or dormant site; only clear if deleted
        if let selectedSiteID, !sites.contains(where: { $0.id == selectedSiteID }) {
            self.selectedSiteID = nil
        }

        activityEvents = activityLog.events.reversed()
    }

    public func saveSiteDraft(_ draft: SiteEditorDraft) {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lastErrorMessage = "Site name cannot be empty."
            return
        }
        if case .failure(let err) = draft.validateCollectorURL() {
            switch err {
            case .invalidCollectorURL(let bad):
                lastErrorMessage = "Invalid collector URL '\(bad)'. Use http:// or https:// with a valid host."
            case .emptyName:
                lastErrorMessage = "Site name cannot be empty."
            }
            return
        }
        if let idx = sites.firstIndex(where: { $0.id == draft.id }) {
            let existing = sites[idx]
            sites[idx] = draft.makeSite(sortOrder: existing.sortOrder, preservingLastSeen: existing.lastSeen)
        } else {
            let nextOrder = (sites.map(\.sortOrder).max() ?? -1) + 1
            sites.append(draft.makeSite(sortOrder: nextOrder, preservingLastSeen: nil))
        }
        persist()
        siteEditorDraft = nil
    }

    public func deleteSite(id: String) {
        sites.removeAll { $0.id == id }
        siteRegistry.removeSite(id: id)
        lastCollectorAttemptBySite[id] = nil
        let removedIDs = Set(devices.filter { $0.siteID == id }.map(\.id))
        devices.removeAll { $0.siteID == id }
        for devID in removedIDs {
            telemetryByDevice[devID] = nil
            latencyMSByDevice[devID] = nil
            ipAddressesByDeviceID[devID] = nil
            mdnsServicesByDeviceID[devID] = nil
            scannedPortsByDeviceID[devID] = nil
            cpuHistoryByDevice[devID] = nil
            memoryPeakTracker.reset(deviceID: devID)
        }
        memoryPeaksByDevice = memoryPeakTracker.allPeaks
        if selectedSiteID == id { selectedSiteID = sites.first?.id }
        persist()
    }

    public func moveSite(id: String, offset: Int) {
        var ordered = sites.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        guard let idx = ordered.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + offset
        guard target >= 0 && target < ordered.count else { return }
        ordered.swapAt(idx, target)
        for i in ordered.indices { ordered[i].sortOrder = i }
        sites = ordered
        persist()
    }

    public func moveCategory(id: String, offset: Int) {
        var ids = classifier.sortedCategories.map(\.id)
        guard let idx = ids.firstIndex(of: id) else { return }
        let target = idx + offset
        guard target >= 0 && target < ids.count else { return }
        ids.swapAt(idx, target)
        try? classifier.reorderCategories(ids: ids)
        persist()
    }

    public func saveCategoryDraft(_ draft: CategoryEditorDraft) {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            if let existingID = draft.id {
                try classifier.updateCategory(id: existingID, name: trimmed, symbolName: draft.symbolName)
            } else {
                try classifier.addCustomCategory(named: trimmed, symbolName: draft.symbolName)
            }
            persist()
            categoryEditorDraft = nil
        } catch {
            lastErrorMessage = "Could not save category: \(trimmed)"
        }
    }

    public func deleteCustomCategory(id: String) {
        do {
            try classifier.removeCustomCategory(id: id)
            devices = devices.map { node in
                var updated = node
                if updated.manualCategoryOverride == id {
                    updated.manualCategoryOverride = nil
                }
                return updated
            }
            if selectedCategoryID == id { selectedCategoryID = nil }
            persist()
        } catch {
            lastErrorMessage = "Built-in categories cannot be removed."
        }
    }

    public func resetMemoryPeak(for deviceID: String) {
        memoryPeakTracker.reset(deviceID: deviceID)
        memoryPeaksByDevice = memoryPeakTracker.allPeaks
    }

    public func setManualOverride(deviceID: String, categoryID: String?) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }) else { return }
        if let categoryID {
            try? classifier.setManualOverride(deviceID: deviceID, categoryID: categoryID)
            devices[idx].manualCategoryOverride = categoryID
        } else {
            classifier.clearManualOverride(deviceID: deviceID)
            devices[idx].manualCategoryOverride = nil
        }
        persist()
    }

    public func toggleControlOptIn(deviceID: String) {
        guard let idx = devices.firstIndex(where: { $0.id == deviceID }),
              devices[idx].capabilities.contains(.controllable) else { return }
        if devices[idx].control.isEnabled {
            devices[idx].control = devices[idx].control.optedOut()
        } else {
            devices[idx].control = devices[idx].control.optedIn()
        }
        controlOptIns[deviceID] = devices[idx].control
        persist()
    }

    public func runDryRunControl(deviceID: String, action: ControlAction) async {
        guard let device = devices.first(where: { $0.id == deviceID }) else { return }
        let requestedAt = Date()
        let auth = await controlAuthenticator.authenticate(reason: "Dry-run control: \(action.rawValue) on \(device.name)", at: requestedAt)
        _ = try? await controlExecutor.executeDryRun(
            request: ControlRequest(deviceID: device.id, action: action, requestedAt: requestedAt),
            on: device,
            auth: auth
        )
        controlAuditLog = await controlExecutor.auditLog
    }

    private func persist() {
        guard !isStoreCorrupted else { return }
        let store = StationhouseStore(
            savedAt: Date(),
            sites: sites,
            devices: devices,
            classifier: classifier,
            deviceIDAliases: deviceIDAliases,
            controlOptIns: controlOptIns,
            activityEvents: Array(activityEvents.prefix(200))
        )
        if let persistenceActor {
            Task { [weak self] in
                do {
                    try await persistenceActor.save(store)
                } catch {
                    await MainActor.run {
                        self?.lastErrorMessage = "Failed to save store: \(error.localizedDescription)"
                    }
                }
            }
        } else {
            do {
                try storeFile.save(store)
            } catch {
                lastErrorMessage = "Failed to save store: \(error.localizedDescription)"
            }
        }
    }

    public static var appVersionDisplay: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "2026.12.29"
        let build = info?["CFBundleVersion"] as? String ?? "2026122901"
        let commit = info?["GitCommit"] as? String ?? "dev"
        return "\(short) (\(build), \(commit))"
    }
}
