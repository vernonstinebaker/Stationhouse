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
    public var now: Date

    public var sites: [Site]
    public var devices: [DeviceNode]
    public var classifier: DeviceClassifier
    public var tailscalePeers: [TailscalePeer]
    public var trafficSeries: [TrafficSample]
    public var telemetryByDevice: [String: StatV2Snapshot]
    public var localAIStatuses: [LocalAIStatus]
    public var activityEvents: [ActivityEvent]
    public var controlAuditLog: [ControlAuditEntry] = []

    public var selectedGateway: DeviceNode? = nil
    public var siteEditorDraft: SiteEditorDraft? = nil
    public var categoryEditorDraft: CategoryEditorDraft? = nil

    private let storeFile: any StorePersisting
    private let controlExecutor = AuthenticatedControlExecutor()

    public init(
        storeFile: any StorePersisting = InMemoryStoreFile(),
        loadDemoFixtures: Bool = true,
        now: Date = DemoFixtureData.referenceDate
    ) {
        self.storeFile = storeFile
        self.now = now
        if loadDemoFixtures {
            self.sites = DemoFixtureData.sites()
            self.devices = DemoFixtureData.devices()
            self.classifier = DeviceClassifier()
            self.tailscalePeers = DemoFixtureData.tailscalePeers()
            self.trafficSeries = DemoFixtureData.trafficSeries()
            self.telemetryByDevice = DemoFixtureData.telemetryByDevice()
            self.localAIStatuses = DemoFixtureData.localAIStatuses()
            self.activityEvents = DemoFixtureData.activityEvents()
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

    public func refresh() async {
        isRefreshing = true
        lastErrorMessage = nil
        try? await Task.sleep(for: .milliseconds(250))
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
