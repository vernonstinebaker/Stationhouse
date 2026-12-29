import SwiftUI
import StationhouseKit

public struct DevicesView: View {
    @Bindable var viewModel: StationhouseViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        GeometryReader { proxy in
            let showSideInspector = proxy.size.width >= 900
            HStack(alignment: .top, spacing: 18) {
                // Main device card grid column
                ScrollViewReader { scrollProxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Color.clear.frame(height: 0).id("devices-top")
                            if let error = viewModel.lastErrorMessage {
                            GlassCard(cornerRadius: 14, padding: 12) {
                                HStack(spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.orange)
                                    Text(error)
                                        .font(.callout)
                                    Spacer()
                                    Button("Dismiss") { viewModel.lastErrorMessage = nil }
                                        .buttonStyle(.borderless)
                                }
                            }
                        }

                        if let site = viewModel.selectedSite, site.connectivity == .dormant {
                            GlassCard(cornerRadius: 14, padding: 14) {
                                HStack(spacing: 12) {
                                    Image(systemName: "moon.zzz.fill")
                                        .font(.title3)
                                        .foregroundStyle(StationhousePalette.siteColor(for: .dormant))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(site.name) is dormant")
                                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                                        Text("Showing last-known devices. Resumes automatically when reachable.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    StatusPill("Dormant", color: StationhousePalette.siteColor(for: .dormant))
                                }
                            }
                        }

                        if viewModel.groupedDevices.isEmpty {
                            GlassCard(cornerRadius: 18, padding: 32) {
                                let catName = viewModel.selectedCategoryID.flatMap { viewModel.classifier.category(id: $0)?.displayName }
                                let siteName = viewModel.selectedSite?.name
                                let isFiltering = !viewModel.searchText.isEmpty || viewModel.selectedCategoryID != nil || viewModel.hideOfflineDevices
                                let isEmptySite = viewModel.isEmptyStateForced || (!viewModel.isDemoMode && !viewModel.devices.isEmpty)
                                let title: String = {
                                    if let catName, let siteName { return "No \(catName) Devices in \(siteName)" }
                                    if let catName { return "No \(catName) Devices" }
                                    if isFiltering { return "No Matching Devices" }
                                    return isEmptySite ? "No Devices in This Site" : "Discovering Devices…"
                                }()
                                VStack(spacing: 12) {
                                    ContentUnavailableView(
                                        title,
                                        systemImage: isFiltering ? "magnifyingglass" : (isEmptySite ? "tray" : "dot.radiowaves.left.and.right"),
                                        description: Text(isFiltering
                                            ? "Try clearing filters or switching sites to see matching devices."
                                            : (isEmptySite
                                                ? "Add a collector or switch to another site to inspect devices."
                                                : "Probing Tailscale, ARP neighbor table, Bonjour/mDNS, and Local AI metadata."))
                                    )
                                    HStack(spacing: 8) {
                                        if !viewModel.searchText.isEmpty {
                                            Button("Clear Search") { viewModel.searchText = "" }
                                                .buttonStyle(.bordered)
                                        }
                                        if viewModel.hideOfflineDevices {
                                            Button("Show Offline") { viewModel.hideOfflineDevices = false }
                                                .buttonStyle(.bordered)
                                        }
                                        if viewModel.selectedSiteID != nil && viewModel.selectedCategoryID != nil {
                                            Button("Show All Sites") { viewModel.selectedSiteID = nil }
                                                .buttonStyle(.borderedProminent)
                                                .tint(StationhousePalette.accent)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            ForEach(viewModel.groupedDevices, id: \.category.id) { group in
                                let onlineInGroup = group.devices.filter { $0.reachability == .online }.count
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        Text(group.category.displayName.uppercased())
                                            .font(.system(size: 11, weight: .bold, design: .rounded))
                                            .tracking(0.8)
                                            .foregroundStyle(.primary.opacity(0.75))
                                        Spacer()
                                        Text("\(onlineInGroup) of \(group.devices.count) online")
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 4)

                                    LazyVGrid(
                                        columns: [GridItem(.adaptive(minimum: 220, maximum: 300), spacing: 14)],
                                        spacing: 14
                                    ) {
                                        ForEach(group.devices) { device in
                                            DeviceCardView(
                                                device: device,
                                                telemetry: viewModel.telemetryByDevice[device.id],
                                                memoryPeak: viewModel.memoryPeaksByDevice[device.id],
                                                cpuHistory: viewModel.cpuHistoryByDevice[device.id] ?? [],
                                                latencyMS: viewModel.latencyMSByDevice[device.id],
                                                childCount: viewModel.children(of: device).count,
                                                now: viewModel.now
                                            ) {
                                                if viewModel.children(of: device).count > 0 || device.kind == .bluetoothController {
                                                    viewModel.selectedGateway = device
                                                } else {
                                                    viewModel.selectedDeviceDetail = device
                                                }
                                            }
                                            .contextMenu {
                                                Button {
                                                    viewModel.selectedDeviceDetail = device
                                                } label: {
                                                    Label("Inspect Device", systemImage: "info.circle")
                                                }
                                                Menu("Move to Category") {
                                                    ForEach(viewModel.classifier.sortedCategories) { cat in
                                                        Button {
                                                            viewModel.setManualOverride(deviceID: device.id, categoryID: cat.id)
                                                        } label: {
                                                            Label(cat.displayName, systemImage: cat.symbolName)
                                                        }
                                                    }
                                                    if device.manualCategoryOverride != nil {
                                                        Divider()
                                                        Button("Reset to Automatic") {
                                                            viewModel.setManualOverride(deviceID: device.id, categoryID: nil)
                                                        }
                                                    }
                                                }
                                                if viewModel.ipAddressesByDeviceID[device.id]?.contains(where: { !$0.contains(":") && $0 != "127.0.0.1" }) == true {
                                                    Button {
                                                        viewModel.selectedDeviceDetail = device
                                                        Task { await viewModel.scanPorts(for: device) }
                                                    } label: {
                                                        Label("Scan Ports", systemImage: "dot.scope")
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if !showSideInspector {
                            inspectorCards
                        }
                    }
                    .padding(.bottom, 24)
                    }
                    .onChange(of: viewModel.selectedCategoryID) { _, _ in
                        scrollProxy.scrollTo("devices-top", anchor: .top)
                    }
                    .onChange(of: viewModel.selectedSiteID) { _, _ in
                        scrollProxy.scrollTo("devices-top", anchor: .top)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Right-hand inspector column shown on wide windows (>= 900 pt)
                if showSideInspector {
                    rightInspectorColumn
                        .frame(width: 280)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
        }
        .sheet(item: $viewModel.selectedGateway) { gateway in
            GatewayDetailSheet(
                gateway: gateway,
                children: viewModel.children(of: gateway),
                now: viewModel.now,
                onClose: { viewModel.selectedGateway = nil }
            )
        }
        .sheet(item: $viewModel.selectedDeviceDetail) { device in
            DeviceInspectorSheet(
                device: device,
                viewModel: viewModel,
                onClose: { viewModel.selectedDeviceDetail = nil }
            )
        }
    }

    private var rightInspectorColumn: some View {
        ScrollView {
            inspectorCards
                .padding(.bottom, 24)
        }
    }

    private var inspectorCards: some View {
        let isSecondarySite: Bool = {
            guard let site = viewModel.selectedSite else { return false }
            return site.connectivity == .dormant || (site.id != "site-local" && site.id != "site-tailnet" && site.id != "site-primary")
        }()
        return VStack(spacing: 14) {
            if isSecondarySite, let site = viewModel.selectedSite {
                GlassCard(cornerRadius: 18, padding: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(site.name)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                            Spacer()
                            StatusPill(site.connectivity.rawValue.capitalized, color: StationhousePalette.siteColor(for: site.connectivity))
                        }
                        Text("Tailscale mesh and local AI panels are scoped to the local host site. Switch to All Sites or Primary Home to view them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                // Tailscale live peers card
                GlassCard(cornerRadius: 18, padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 6) {
                            Text("Tailscale")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                            Spacer()
                            let onlinePeers = viewModel.tailscalePeers.filter(\.isOnline).count
                            Text("\(onlinePeers) of \(viewModel.tailscalePeers.count) online")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        if let note = viewModel.tailscaleStatusNote {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.orange)
                                Text(viewModel.tailscalePeers.isEmpty ? note : "Stale: \(note)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.orange)
                                    .lineLimit(2)
                            }
                        }

                        if !viewModel.tailscalePeers.isEmpty {
                            HStack {
                                Button {
                                    viewModel.showOfflineTailscalePeers.toggle()
                                } label: {
                                    Text(viewModel.showOfflineTailscalePeers ? "Showing All" : "Online Only")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(StationhousePalette.accentBright)
                                Spacer()
                                Text("Scroll for more")
                                    .font(.system(size: 9))
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        if viewModel.tailscalePeers.isEmpty {
                            Text(viewModel.tailscaleStatusNote ?? "No Tailscale peers reported.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            let displayedPeers = viewModel.tailscalePeers
                                .filter { viewModel.showOfflineTailscalePeers || $0.isOnline }
                                .sorted { ($0.isOnline ? 0 : 1, $1.rxBytes + $1.txBytes) < ($1.isOnline ? 0 : 1, $0.rxBytes + $0.txBytes) }
                            ScrollView {
                                VStack(spacing: 6) {
                                    ForEach(displayedPeers) { peer in
                                        VStack(alignment: .leading, spacing: 5) {
                                            HStack(spacing: 6) {
                                                StatusDot(
                                                    color: peer.isOnline ? StationhousePalette.statusColor(for: .online) : StationhousePalette.statusColor(for: .offline),
                                                    size: 6,
                                                    glow: peer.isOnline
                                                )
                                                Text(peer.hostName)
                                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(peer.path.displayLabel)
                                                    .font(.system(size: 10, weight: .medium))
                                                    .foregroundStyle(peer.path == .thisDevice ? StationhousePalette.accentBright : .secondary)
                                            }
                                            HStack {
                                                VStack(alignment: .leading, spacing: 0) {
                                                    Text("Sent").font(.system(size: 9)).foregroundStyle(.tertiary)
                                                    Text(formatCompactBytes(peer.txBytes))
                                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                                        .monospacedDigit()
                                                }
                                                Spacer()
                                                VStack(alignment: .trailing, spacing: 0) {
                                                    Text("Received").font(.system(size: 9)).foregroundStyle(.tertiary)
                                                    Text(formatCompactBytes(peer.rxBytes))
                                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                                        .monospacedDigit()
                                                }
                                            }
                                            if peer.isOnline,
                                               let peerSamples = viewModel.trafficSeriesByPeer[peer.id],
                                               peerSamples.count >= 2 {
                                                SparklineView(
                                                    values: peerSamples.map(\.rxBytesPerSecond),
                                                    strokeColor: StationhousePalette.accentBright,
                                                    height: 18
                                                )
                                            }
                                        }
                                        .padding(.vertical, 3)
                                    }
                                }
                                .padding(.trailing, 4)
                            }
                            .frame(minHeight: 160, maxHeight: 360)
                        }

                        if !viewModel.trafficSeries.isEmpty {
                            Divider()
                                .opacity(0.35)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("AGGREGATE TRAFFIC")
                                    .font(.system(size: 9, weight: .bold, design: .rounded))
                                    .tracking(0.5)
                                    .foregroundStyle(.tertiary)
                                SparklineView(
                                    values: viewModel.trafficSeries.map(\.rxBytesPerSecond),
                                    strokeColor: StationhousePalette.accentBright,
                                    height: 34
                                )
                            }
                        }

                        if !viewModel.isDemoMode {
                            HStack(spacing: 8) {
                                TagBadge("ARP \(viewModel.arpEntryCount)", tint: StationhousePalette.accentBright)
                                TagBadge("mDNS \(viewModel.bonjourRecordCount)", tint: StationhousePalette.accentBright)
                            }
                        }
                    }
                }

                // Local models metadata-only card
                GlassCard(cornerRadius: 18, padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Local models")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                            Spacer()
                            TagBadge("GET only", tint: StationhousePalette.accentBright)
                        }
                        if viewModel.localAIStatuses.isEmpty {
                            Text("No local AI endpoints responding.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(viewModel.localAIStatuses) { status in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(status.name)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .lineLimit(1)
                                        Spacer()
                                        StatusDot(
                                            color: StationhousePalette.aiHealthColor(for: status.health),
                                            size: 6,
                                            glow: status.health == .healthy
                                        )
                                        Text(status.health == .healthy ? "Up" : status.health.rawValue.capitalized)
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(StationhousePalette.aiHealthColor(for: status.health))
                                    }
                                    if let firstModel = status.loadedModels.first {
                                        Text(firstModel.id)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        if status.loadedModels.count > 1 {
                                            Text("+\(status.loadedModels.count - 1) more model(s)")
                                                .font(.system(size: 9))
                                                .foregroundStyle(.tertiary)
                                        }
                                    } else if status.authRequired {
                                        Text("API key required to list models")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.orange)
                                    } else {
                                        Text(status.health == .unreachable ? "Unreachable (--)" : "No model loaded")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        Text("Polling reads metadata only and never loads a model.")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private func formatCompactBytes(_ bytes: UInt64) -> String {
        let d = Double(bytes)
        if d >= 1_073_741_824 { return String(format: "%.1f GB", d / 1_073_741_824) }
        if d >= 1_048_576 { return String(format: "%.1f MB", d / 1_048_576) }
        if d >= 1024 { return String(format: "%.0f KB", d / 1024) }
        return "\(bytes) B"
    }
}

struct DeviceCardView: View {
    let device: DeviceNode
    let telemetry: StatV2Snapshot?
    var memoryPeak: MemoryPeakRecord? = nil
    var cpuHistory: [Double] = []
    let latencyMS: Double?
    let childCount: Int
    let now: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            GlassCard(cornerRadius: 20, padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    // Top status header matching TailDeck cards
                    HStack(spacing: 6) {
                        StatusDot(
                            color: StationhousePalette.statusColor(for: device.reachability),
                            size: 7,
                            glow: device.reachability == .online
                        )
                        Text(topBadgeText)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.9))
                            .lineLimit(1)
                        Spacer()
                        if device.categorySource == .manual {
                            TagBadge("Pinned", tint: StationhousePalette.accentBright)
                        } else if childCount > 0 {
                            Text("\(childCount) linked")
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(StationhousePalette.accentBright)
                        }
                    }

                    // Prominent shaded hardware illustration
                    DeviceArtworkView(
                        kind: device.kind,
                        name: device.name,
                        hardware: device.hardware,
                        isOnline: device.reachability == .online,
                        size: 98
                    )
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 2)

                    // Title + subtitle
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.name)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(device.hardware ?? device.kind.rawValue.capitalized)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    // Live telemetry / latency / last-seen footer
                    if Self.shouldDisplayLiveTelemetry(telemetry, for: device, at: now), let telemetry {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                metricInline("CPU", DashboardFormatting.formatPercent(telemetry.cpuPercent))
                                metricInline("GPU", DashboardFormatting.formatPercent(telemetry.gpuPercent))
                                metricInline("MEM", DashboardFormatting.formatMemoryMB(telemetry.memUsedMB))
                            }
                            HStack(spacing: 8) {
                                utilizationBar(percent: telemetry.cpuPercent, tint: StationhousePalette.accentBright)
                                utilizationBar(percent: telemetry.gpuPercent, tint: .orange)
                            }
                            if let memoryPeak,
                               memoryPeak.pressureLevel != .normal || memoryPeak.peakUsedMB > (telemetry.memUsedMB ?? 0) {
                                let peakTint: Color = switch memoryPeak.pressureLevel {
                                case .critical: .red
                                case .elevated: .orange
                                case .normal: .secondary
                                }
                                HStack(spacing: 4) {
                                    Text("PK")
                                        .font(.system(size: 9, weight: .bold, design: .rounded))
                                        .foregroundStyle(peakTint.opacity(0.85))
                                    Text(DashboardFormatting.formatMemoryMB(memoryPeak.peakUsedMB))
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(peakTint)
                                    if let pct = memoryPeak.peakPercent {
                                        Text("· \(pct)%")
                                            .font(.system(size: 9, weight: .medium, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(peakTint.opacity(0.85))
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            if cpuHistory.count >= 2 {
                                SparklineView(
                                    values: cpuHistory,
                                    strokeColor: StationhousePalette.accentBright.opacity(0.85),
                                    height: 16
                                )
                            }
                        }
                    } else if let latencyMS, device.reachability == .online {
                        HStack(spacing: 6) {
                            Text(String(format: "RTT %.1f ms", latencyMS))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(StationhousePalette.statusColor(for: .online))
                            Spacer()
                            if let lastSeen = DashboardFormatting.lastSeenText(for: device, relativeTo: now) {
                                Text(lastSeen)
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    } else if let telemetry, telemetry.isStale(at: now, threshold: 30) {
                        Text("Telemetry stale · \(DashboardFormatting.lastSeenText(for: device, relativeTo: now) ?? "Offline")")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.orange)
                    } else if let lastSeen = DashboardFormatting.lastSeenText(for: device, relativeTo: now) {
                        Text("\(ReachabilityBadge.label(for: device.reachability)) · Seen \(lastSeen)")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(StationhousePalette.statusColor(for: device.reachability))
                    } else {
                        Text(device.reachability == .online ? "Reachable" : ReachabilityBadge.label(for: device.reachability))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(device.reachability == .online ? .secondary : StationhousePalette.statusColor(for: device.reachability))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 222, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(device.name), \(ReachabilityBadge.label(for: device.reachability))")
    }

    public static func shouldDisplayLiveTelemetry(
        _ snapshot: StatV2Snapshot?,
        for device: DeviceNode,
        at now: Date,
        staleThreshold: TimeInterval = 30
    ) -> Bool {
        guard device.reachability == .online, let snapshot else { return false }
        return !snapshot.isStale(at: now, threshold: staleThreshold)
    }

    private var topBadgeText: String {
        if device.reachability == .offline { return "Offline" }
        if device.reachability == .sleeping { return "Sleeping" }
        if let hw = device.hardware {
            if hw.contains("This device") { return "This device" }
            if hw.contains("Direct") { return "Direct" }
            if hw.contains("Peer relay") { return "Peer relay" }
            if hw.contains("DERP") { return "DERP" }
            if hw.contains("Idle") { return "Idle" }
            if hw.contains("Bonjour") { return "Home LAN" }
        }
        return device.siteID == "site-local" ? "Home LAN" : "Online"
    }

    private func metricInline(_ label: String, _ value: String) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }

    private func utilizationBar(percent: UInt8?, tint: Color) -> some View {
        let clamped = max(0.0, min(Double(percent ?? 0) / 100.0, 1.0))
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                if percent != nil {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(2, proxy.size.width * clamped))
                }
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}

public struct GatewayDetailSheet: View {
    public let gateway: DeviceNode
    public let children: [DeviceNode]
    public let now: Date
    public let onClose: () -> Void

    public init(gateway: DeviceNode, children: [DeviceNode], now: Date, onClose: @escaping () -> Void) {
        self.gateway = gateway
        self.children = children
        self.now = now
        self.onClose = onClose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionMicroLabel("Gateway Drill-Down", systemImage: "dot.radiowaves.left.and.right")
                    Text(gateway.name)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    if let hw = gateway.hardware {
                        Text(hw)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Done", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .tint(StationhousePalette.accent)
            }

            Divider()

            if children.isEmpty {
                ContentUnavailableView(
                    "No Sub-Devices",
                    systemImage: "dot.radiowaves.left.and.right",
                    description: Text("This gateway currently reports no connected child devices.")
                )
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(children) { child in
                            GlassCard(cornerRadius: 14, padding: 12) {
                                HStack(spacing: 12) {
                                    DeviceArtworkView(kind: child.kind, name: child.name, hardware: child.hardware, isOnline: child.reachability == .online, size: 40)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(child.name)
                                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                                        Text(child.hardware ?? child.kind.rawValue.capitalized)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if let seen = DashboardFormatting.lastSeenText(for: child, relativeTo: now) {
                                        Text(seen)
                                            .font(.caption2)
                                            .monospacedDigit()
                                            .foregroundStyle(.secondary)
                                    }
                                    StatusPill(
                                        ReachabilityBadge.label(for: child.reachability),
                                        color: StationhousePalette.statusColor(for: child.reachability),
                                        showDot: false
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 500, minHeight: 360, idealHeight: 420)
        #endif
    }
}

public struct DeviceInspectorSheet: View {
    public let device: DeviceNode
    @Bindable var viewModel: StationhouseViewModel
    public let onClose: () -> Void

    public init(device: DeviceNode, viewModel: StationhouseViewModel, onClose: @escaping () -> Void) {
        self.device = device
        self.viewModel = viewModel
        self.onClose = onClose
    }

    public var body: some View {
        let ips = viewModel.ipAddressesByDeviceID[device.id] ?? []
        let mdns = viewModel.mdnsServicesByDeviceID[device.id] ?? []
        let aiList = viewModel.aiStatuses(for: device)
        let ports = viewModel.scannedPortsByDeviceID[device.id]
        let isScanning = viewModel.scanningDeviceIDs.contains(device.id)
        let canScan = ips.contains(where: { !$0.contains(":") && $0 != "127.0.0.1" })
        let telemetry = viewModel.telemetryByDevice[device.id]
        let memoryPeak = viewModel.memoryPeaksByDevice[device.id]

        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                DeviceArtworkView(kind: device.kind, name: device.name, hardware: device.hardware, isOnline: device.reachability == .online, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(device.hardware ?? device.kind.rawValue.capitalized)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Done", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .tint(StationhousePalette.accent)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !ips.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            SectionMicroLabel("IP Addresses", systemImage: "network")
                            ForEach(ips, id: \.self) { ip in
                                Text(ip).font(.system(size: 12, design: .monospaced))
                            }
                        }
                    }

                    if telemetry != nil || memoryPeak != nil {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                SectionMicroLabel("Memory & Session Peak", systemImage: "memorychip")
                                Spacer()
                                Button("Reset Peak") {
                                    viewModel.resetMemoryPeak(for: device.id)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(memoryPeak == nil)
                            }
                            GlassCard(cornerRadius: 12, padding: 10) {
                                VStack(alignment: .leading, spacing: 6) {
                                    if let telemetry {
                                        let usedText = DashboardFormatting.formatMemoryMB(telemetry.memUsedMB)
                                        let totalText = telemetry.memTotalMB.map { DashboardFormatting.formatMemoryMB($0) }
                                        HStack {
                                            Text("Current")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Text(totalText.map { "\(usedText) / \($0)" } ?? usedText)
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .monospacedDigit()
                                        }
                                    }
                                    if let memoryPeak {
                                        let peakTint: Color = switch memoryPeak.pressureLevel {
                                        case .critical: .red
                                        case .elevated: .orange
                                        case .normal: .primary
                                        }
                                        let peakValue = DashboardFormatting.formatMemoryMB(memoryPeak.peakUsedMB)
                                        let totalValue = memoryPeak.totalMB.map { DashboardFormatting.formatMemoryMB($0) }
                                        let pctText = memoryPeak.peakPercent.map { " (\($0)%)" } ?? ""
                                        let combined = (totalValue.map { "\(peakValue) / \($0)" } ?? peakValue) + pctText
                                        HStack(spacing: 6) {
                                            Text("Session Peak")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.secondary)
                                            if memoryPeak.pressureLevel == .critical {
                                                TagBadge("Critical", tint: .red)
                                            } else if memoryPeak.pressureLevel == .elevated {
                                                TagBadge("High", tint: .orange)
                                            }
                                            Spacer()
                                            Text(combined)
                                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(peakTint)
                                        }
                                        Text("Recorded \(Self.relativePeakTime(from: memoryPeak.recordedAt, now: viewModel.now)) · Highest observed 10s sample this session")
                                            .font(.system(size: 10))
                                            .monospacedDigit()
                                            .foregroundStyle(.tertiary)
                                    } else {
                                        Text("Peak cleared — awaiting next telemetry sample.")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }

                    if !aiList.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionMicroLabel("LLM & AI Services", systemImage: "cpu")
                            ForEach(aiList) { status in
                                GlassCard(cornerRadius: 12, padding: 10) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(status.name)
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            Spacer()
                                            if status.authRequired {
                                                TagBadge("Auth Required", tint: .orange)
                                            }
                                            StatusPill(status.health.rawValue.capitalized, color: StationhousePalette.aiHealthColor(for: status.health))
                                        }
                                        if status.loadedModels.isEmpty {
                                            Text(status.authRequired ? "Online (API key required to list models)." : "No model names reported.")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        } else {
                                            ForEach(status.loadedModels) { m in
                                                Text("• \(m.id)")
                                                    .font(.system(size: 11, design: .monospaced))
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    if !mdns.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionMicroLabel("Advertised Services (Bonjour)", systemImage: "dot.radiowaves.left.and.right")
                            HStack(spacing: 6) {
                                ForEach(mdns, id: \.self) { svc in
                                    TagBadge(svc.replacingOccurrences(of: "._tcp", with: "").replacingOccurrences(of: "._udp", with: ""), tint: StationhousePalette.accentBright)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionMicroLabel("Open Ports (Lazy Scan)", systemImage: "dot.scope")
                            Spacer()
                            if canScan {
                                Button {
                                    Task { await viewModel.scanPorts(for: device) }
                                } label: {
                                    if isScanning {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Label(ports == nil ? "Scan Ports" : "Rescan", systemImage: "dot.scope")
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(isScanning)
                            }
                        }
                        if let ports {
                            if ports.isEmpty {
                                Text("No common TCP ports responded.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            } else {
                                ForEach(ports) { sp in
                                    HStack(spacing: 8) {
                                        Text(":\(sp.port)")
                                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                                            .foregroundStyle(StationhousePalette.accentBright)
                                        Text(sp.serviceName)
                                            .font(.system(size: 12, weight: .medium, design: .rounded))
                                        if let banner = sp.banner, !banner.isEmpty {
                                            Text("— \(banner)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                }
                            }
                        } else {
                            Text(canScan ? "Click Scan Ports to probe common read-only TCP ports." : "No scannable IPv4 address available.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 380, idealHeight: 460)
        #endif
    }

    private static func relativePeakTime(from date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 5 { return "just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        return "\(hours / 24)d ago"
    }
}
