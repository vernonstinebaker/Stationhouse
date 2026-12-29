import SwiftUI
import StationhouseKit

public struct DevicesView: View {
    @Bindable var viewModel: StationhouseViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 18) {
            // Main device card grid column
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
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
                            ContentUnavailableView(
                                viewModel.searchText.isEmpty ? "Discovering Devices…" : "No Matching Devices",
                                systemImage: viewModel.searchText.isEmpty ? "dot.radiowaves.left.and.right" : "magnifyingglass",
                                description: Text(viewModel.searchText.isEmpty
                                    ? "Probing Tailscale, ARP neighbor table, Bonjour/mDNS, and Local AI metadata."
                                    : "Try clearing your search or switching category.")
                            )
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
                                            latencyMS: viewModel.latencyMSByDevice[device.id],
                                            childCount: viewModel.children(of: device).count,
                                            now: viewModel.now
                                        ) {
                                            if viewModel.children(of: device).count > 0 || device.kind == .bluetoothController {
                                                viewModel.selectedGateway = device
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Right-hand inspector column: Tailscale traffic + Local models (shown on wide windows)
            rightInspectorColumn
                .frame(width: 280)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .sheet(item: $viewModel.selectedGateway) { gateway in
            GatewayDetailSheet(
                gateway: gateway,
                children: viewModel.children(of: gateway),
                now: viewModel.now,
                onClose: { viewModel.selectedGateway = nil }
            )
        }
    }

    private var rightInspectorColumn: some View {
        ScrollView {
            VStack(spacing: 14) {
                // Tailscale live peers card
                GlassCard(cornerRadius: 18, padding: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Tailscale")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                            Spacer()
                            let onlinePeers = viewModel.tailscalePeers.filter(\.isOnline).count
                            Text("\(onlinePeers) of \(viewModel.tailscalePeers.count) online")
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }

                        if viewModel.tailscalePeers.isEmpty {
                            Text(viewModel.tailscaleStatusNote ?? "No Tailscale peers reported.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            let activePeers = viewModel.tailscalePeers
                                .sorted { ($0.isOnline ? 0 : 1, $1.rxBytes + $1.txBytes) < ($1.isOnline ? 0 : 1, $0.rxBytes + $0.txBytes) }
                                .prefix(5)
                            ForEach(Array(activePeers)) { peer in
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
                                        Text(pathLabel(peer.path))
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(.secondary)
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
            .padding(.bottom, 24)
        }
    }

    private func pathLabel(_ path: TailscalePeerPath) -> String {
        switch path {
        case .direct: "Direct"
        case .relay(let r): "Relay · \(r.uppercased())"
        case .offline: "Offline"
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
                    if let telemetry {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 10) {
                                metricInline("CPU", DashboardFormatting.formatPercent(telemetry.cpuPercent))
                                metricInline("GPU", DashboardFormatting.formatPercent(telemetry.gpuPercent))
                                metricInline("MEM", telemetry.memUsedMB.map { "\($0 / 1024)G" } ?? "--")
                            }
                            HStack(spacing: 8) {
                                utilizationBar(percent: telemetry.cpuPercent, tint: StationhousePalette.accentBright)
                                utilizationBar(percent: telemetry.gpuPercent, tint: .orange)
                            }
                        }
                    } else if let latencyMS {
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

    private var topBadgeText: String {
        if let hw = device.hardware {
            if hw.contains("Direct") { return "Direct" }
            if hw.contains("Relay") { return "Relay" }
            if hw.contains("Bonjour") { return "Home LAN" }
        }
        if device.reachability == .sleeping { return "Sleeping" }
        if device.reachability == .offline { return "Offline" }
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
        .frame(minWidth: 440, idealWidth: 500, minHeight: 360, idealHeight: 420)
    }
}
