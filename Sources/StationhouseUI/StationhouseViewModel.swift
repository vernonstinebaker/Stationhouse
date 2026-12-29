import Foundation
import Observation
import StationhouseKit

public enum StationhouseTab: String, CaseIterable, Identifiable, Sendable {
    case devices
    case agents
    case activity
    case localAI
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .devices: "Devices"
        case .agents: "Agents"
        case .activity: "Activity"
        case .localAI: "Local AI"
        case .settings: "Settings"
        }
    }

    public var symbolName: String {
        switch self {
        case .devices: "square.grid.2x2"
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
    public var searchText: String = ""
    public var isRefreshing: Bool = false
    public var lastErrorMessage: String? = nil
    public var isEmptyStateForced: Bool = false
    public var isDemoMode: Bool = false
    public var tailscaleStatusNote: String? = nil
    public var now: Date

    public var sites: [Site]
    public var devices: [DeviceNode]
    public var classifier: DeviceClassifier
    public var tailscalePeers: [TailscalePeer]
    public var trafficSeries: [TrafficSample]
    public var telemetryByDevice: [String: StatV2Snapshot]
    public var latencyMSByDevice: [String: Double] = [:]
    public var arpEntryCount: Int = 0
    public var bonjourRecordCount: Int = 0
    public var localAIStatuses: [LocalAIStatus]
    public var activityEvents: [ActivityEvent]
    public var controlAuditLog: [ControlAuditEntry] = []

    public var selectedGateway: DeviceNode? = nil
    public var siteEditorDraft: SiteEditorDraft? = nil
    public var categoryEditorDraft: CategoryEditorDraft? = nil

    private let storeFile: any StorePersisting
    private let controlExecutor = AuthenticatedControlExecutor()
    private let liveProvider = LiveDataProvider()
    private var activityLog = ActivityLog(maxEntries: 200)
    private var pollTask: Task<Void, Never>? = nil

    public static func defaultDiskStore() -> DiskStoreFile {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let url = appSupport.appendingPathComponent("Stationhouse/store.json")
        return DiskStoreFile(url: url)
    }

    public init(
        storeFile: any StorePersisting = InMemoryStoreFile(),
        loadDemoFixtures: Bool = false,
        now: Date = Date()
    ) {
        self.storeFile = storeFile
        self.isDemoMode = loadDemoFixtures
        self.now = loadDemoFixtures ? DemoFixtureData.referenceDate : now
        if loadDemoFixtures {
            self.sites = DemoFixtureData.sites()
            self.devices = DemoFixtureData.devices()
            self.classifier = DeviceClassifier()
            self.tailscalePeers = DemoFixtureData.tailscalePeers()
            self.trafficSeries = DemoFixtureData.trafficSeries()
            self.telemetryByDevice = DemoFixtureData.telemetryByDevice()
            self.localAIStatuses = DemoFixtureData.localAIStatuses()
            self.activityEvents = DemoFixtureData.activityEvents()
            self.selectedSiteID = "site-primary"
        } else {
            let loaded = (try? storeFile.load()) ?? .empty()
            self.sites = loaded.sites
            self.devices = loaded.devices
            self.classifier = loaded.classifier
            self.tailscalePeers = []
            self.trafficSeries = []
            self.telemetryByDevice = [:]
            self.localAIStatuses = []
            self.activityEvents = []
            self.selectedSiteID = nil
            if self.sites.isEmpty {
                self.sites = [
                    Site(id: "site-tailnet", name: "Tailnet", kind: .tailnet, connectivity: .offline, sortOrder: 0),
                    Site(id: "site-local", name: "This Mac", kind: .home, connectivity: .online, lastSeen: now, sortOrder: 1)
                ]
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
        if isEmptyStateForced { return [] }
        let tree = DeviceTree(nodes: scopedDevices)
        let topLevel = tree.roots
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = topLevel.filter { node in
            if let selectedCategoryID, node.effectiveCategory != selectedCategoryID {
                return false
            }
            if query.isEmpty { return true }
            return node.name.lowercased().contains(query) ||
                (node.hardware?.lowercased().contains(query) ?? false) ||
                node.kind.rawValue.lowercased().contains(query)
        }
        return filtered.sorted { ($0.effectiveCategory, $0.name) < ($1.effectiveCategory, $1.name) }
    }

    public var scopedDevices: [DeviceNode] {
        if isEmptyStateForced { return [] }
        if let selectedSiteID {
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

    public func startLivePolling() {
        guard !isDemoMode, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    public func refresh() async {
        isRefreshing = true
        lastErrorMessage = nil
        let sampleTime = Date()

        if isDemoMode {
            try? await Task.sleep(for: .milliseconds(200))
            isRefreshing = false
            return
        }

        let result = await liveProvider.probe(at: sampleTime)
        now = sampleTime
        localAIStatuses = result.aiStatuses
        arpEntryCount = result.arpEntries.count
        bonjourRecordCount = result.bonjourRecords.count
        for (id, rtt) in result.latencyMSByDeviceID {
            latencyMSByDevice[id] = rtt
        }
        for (id, snap) in result.telemetryByDeviceID {
            telemetryByDevice[id] = snap
        }

        var nextDevices: [DeviceNode] = []

        // 1. Live Tailscale peers (with Direct / Relay / Offline paths)
        if let tsState = result.tailscaleState {
            switch tsState {
            case .available(let status):
                tailscaleStatusNote = nil
                let allPeers = [status.selfPeer] + status.peers
                tailscalePeers = allPeers
                trafficSeries = await liveProvider.aggregateTrafficSeries(for: allPeers)

                if let idx = sites.firstIndex(where: { $0.id == "site-tailnet" }) {
                    sites[idx] = SiteReachability.afterSuccessfulProbe(sites[idx], at: sampleTime)
                }

                for peer in allPeers {
                    let nodeID = "ts-\(peer.id)"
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
                        peer.isOnline ? (peer.currentAddress != nil ? "Direct" : (peer.relay.map { "Relay \($0.uppercased())" } ?? "Relay")) : "Offline"
                    ].compactMap { $0 }
                    let rawNode = DeviceNode(
                        id: nodeID,
                        siteID: "site-tailnet",
                        name: peer.hostName,
                        hardware: hardwareParts.joined(separator: " · "),
                        kind: inferredKind,
                        reachability: peer.isOnline ? .online : .offline,
                        lastSeen: peer.isOnline ? sampleTime : nil,
                        isTrackWhenOffline: true,
                        capabilities: [.tailscalePeer]
                    )
                    let classified = classifier.classify(
                        rawNode,
                        hints: ClassificationHints(deviceKind: inferredKind, operatingSystem: peer.os, probeSource: "tailscale", name: peer.hostName)
                    )
                    activityLog.record(device: classified, at: sampleTime)
                    nextDevices.append(classified)
                }
            case .unavailable(let reason):
                tailscaleStatusNote = reason
                if let idx = sites.firstIndex(where: { $0.id == "site-tailnet" }) {
                    sites[idx] = SiteReachability.afterFailedProbe(sites[idx])
                }
            }
        }

        // 2. Live kernel ARP / neighbor table hosts (Home LAN)
        for entry in result.arpEntries {
            let vendor = DeepLANProbe.vendorHint(forMAC: entry.macAddress)
            let inferredKind: DeviceKind = {
                if let v = vendor?.lowercased() {
                    if v.contains("ubiquiti") || v.contains("asus") { return .router }
                    if v.contains("synology") || v.contains("qnap") { return .nas }
                    if v.contains("raspberry") { return .singleBoardComputer }
                    if v.contains("xiaomi") || v.contains("aqara") { return .bluetoothController }
                    if v.contains("nest") || v.contains("resideo") { return .sensor }
                }
                return .hub
            }()
            let displayName = vendor.map { "\($0) (\((entry.ipAddress.split(separator: ".").last).map(String.init) ?? "LAN"))" } ?? "LAN Host .\((entry.ipAddress.split(separator: ".").last).map(String.init) ?? "?")"
            let rawNode = DeviceNode(
                id: "arp-\(entry.macAddress)",
                siteID: "site-local",
                name: displayName,
                hardware: [entry.ipAddress, vendor].compactMap { $0 }.joined(separator: " · "),
                kind: inferredKind,
                reachability: .online,
                lastSeen: sampleTime,
                isTrackWhenOffline: true
            )
            let classified = classifier.classify(
                rawNode,
                hints: ClassificationHints(deviceKind: inferredKind, vendor: vendor, probeSource: "arp", name: displayName)
            )
            activityLog.record(device: classified, at: sampleTime)
            nextDevices.append(classified)
        }

        // 3. Live Bonjour / mDNS discovered services
        var bonjourByName: [String: [String]] = [:]
        for rec in result.bonjourRecords {
            bonjourByName[rec.name, default: []].append(rec.serviceType)
        }
        for (name, services) in bonjourByName.sorted(by: { $0.key < $1.key }) {
            let kind = DeepLANProbe.kindFromServices(services)
            let cleanServices = services.prefix(2).map { $0.replacingOccurrences(of: "._tcp", with: "").replacingOccurrences(of: "_", with: "") }.joined(separator: ", ")
            let rawNode = DeviceNode(
                id: "mdns-\(name.lowercased())",
                siteID: "site-local",
                name: name,
                hardware: "Bonjour · \(cleanServices)",
                kind: kind,
                reachability: .online,
                lastSeen: sampleTime,
                isTrackWhenOffline: true
            )
            let classified = classifier.classify(
                rawNode,
                hints: ClassificationHints(deviceKind: kind, mdnsServices: services, probeSource: "mdns", name: name)
            )
            activityLog.record(device: classified, at: sampleTime)
            nextDevices.append(classified)
        }

        // 4. Live Local AI server node
        if result.aiStatuses.contains(where: { $0.health == .healthy }) {
            let loadedNames = result.aiStatuses.flatMap(\.loadedModels).map(\.id)
            let localNode = classifier.classify(
                DeviceNode(
                    id: "local-ai-host",
                    siteID: "site-local",
                    name: "Local AI Server",
                    hardware: loadedNames.isEmpty ? "Metadata reachable" : "\(loadedNames.count) model(s) loaded",
                    kind: .server,
                    reachability: .online,
                    lastSeen: sampleTime,
                    isTrackWhenOffline: true,
                    capabilities: [.localAI]
                ),
                hints: ClassificationHints(deviceKind: .server, probeSource: "localai")
            )
            activityLog.record(device: localNode, at: sampleTime)
            nextDevices.append(localNode)
        }

        if !nextDevices.isEmpty {
            devices = nextDevices
        }
        activityEvents = activityLog.events.reversed()
        persist()
        isRefreshing = false
    }

    public func saveSiteDraft(_ draft: SiteEditorDraft) {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let idx = sites.firstIndex(where: { $0.id == draft.id }) {
            let order = sites[idx].sortOrder
            sites[idx] = draft.makeSite(sortOrder: order)
        } else {
            let nextOrder = (sites.map(\.sortOrder).max() ?? -1) + 1
            sites.append(draft.makeSite(sortOrder: nextOrder))
        }
        persist()
        siteEditorDraft = nil
    }

    public func deleteSite(id: String) {
        sites.removeAll { $0.id == id }
        if selectedSiteID == id { selectedSiteID = sites.first?.id }
        persist()
    }

    public func saveCategoryDraft(_ draft: CategoryEditorDraft) {
        let trimmed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            if let existingID = draft.id {
                try classifier.renameCategory(id: existingID, to: trimmed)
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
        persist()
    }

    public func runDryRunControl(deviceID: String, action: ControlAction) async {
        guard let device = devices.first(where: { $0.id == deviceID }) else { return }
        let auth = ControlAuthContext(subject: "local-owner", authenticatedAt: Date(), method: "biometric-simulated")
        _ = try? await controlExecutor.executeDryRun(
            request: ControlRequest(deviceID: device.id, action: action, requestedAt: Date()),
            on: device,
            auth: auth
        )
        controlAuditLog = await controlExecutor.auditLog
    }

    private func persist() {
        let store = StationhouseStore(savedAt: Date(), sites: sites, devices: devices, classifier: classifier)
        try? storeFile.save(store)
    }

    public static var appVersionDisplay: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "2026.12.29"
        let build = info?["CFBundleVersion"] as? String ?? "2026122901"
        let commit = info?["GitCommit"] as? String ?? "dev"
        return "\(short) (\(build), \(commit))"
    }
}
