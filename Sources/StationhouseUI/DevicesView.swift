import SwiftUI
import StationhouseKit

public struct DevicesView: View {
    @Bindable var viewModel: StationhouseViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerBanner

                if let error = viewModel.lastErrorMessage {
                    GlassCard(cornerRadius: 12, padding: 12) {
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
                                Text("Showing last-known devices. Stationhouse resumes automatically when this site comes online.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            StatusPill("Dormant", color: StationhousePalette.siteColor(for: .dormant))
                        }
                    }
                }

                kpiGrid

                categoryFilterStrip

                if viewModel.groupedDevices.isEmpty {
                    GlassCard(cornerRadius: 16, padding: 28) {
                        ContentUnavailableView(
                            viewModel.searchText.isEmpty ? "No Devices Recorded" : "No Matching Devices",
                            systemImage: viewModel.searchText.isEmpty ? "desktopcomputer" : "magnifyingglass",
                            description: Text(viewModel.searchText.isEmpty
                                ? "Configure a site collector or add a direct node in Settings."
                                : "Try clearing your search or switching sites.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(viewModel.groupedDevices, id: \.category.id) { group in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                SectionMicroLabel(group.category.displayName, systemImage: group.category.symbolName)
                                TagBadge("\(group.devices.count)", tint: StationhousePalette.accent)
                                Spacer()
                            }
                            .padding(.horizontal, 2)

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250, maximum: 420), spacing: 12)], spacing: 12) {
                                ForEach(group.devices) { device in
                                    DeviceCardView(
                                        device: device,
                                        telemetry: viewModel.telemetryByDevice[device.id],
                                        childCount: viewModel.children(of: device).count,
                                        siteLabel: viewModel.selectedSiteID == nil ? viewModel.siteName(for: device.siteID) : nil,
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
            .padding(20)
        }
        .sheet(item: $viewModel.selectedGateway) { gateway in
            GatewayDetailSheet(
                gateway: gateway,
                children: viewModel.children(of: gateway),
                now: viewModel.now,
                onClose: { viewModel.selectedGateway = nil }
            )
        }
    }

    private var headerBanner: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.selectedSite?.name ?? "All Sites")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                Text(subtitleText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let site = viewModel.selectedSite {
                StatusPill(
                    site.connectivity.rawValue.capitalized,
                    color: StationhousePalette.siteColor(for: site.connectivity)
                )
            }
        }
    }

    private var subtitleText: String {
        if viewModel.selectedSiteID == nil {
            return "\(viewModel.sites.count) sites · \(viewModel.scopedDevices.count) tracked devices"
        }
        return "\(viewModel.onlineDeviceCount) online · \(viewModel.sleepingOrOfflineCount) sleeping or offline"
    }

    private var kpiGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 12)], spacing: 12) {
            KPIStatCard(
                title: "Online",
                value: "\(viewModel.onlineDeviceCount)",
                subtitle: "Reachable now",
                systemImage: "checkmark.circle.fill",
                tint: StationhousePalette.statusColor(for: .online)
            )
            KPIStatCard(
                title: "Sleeping / Off",
                value: "\(viewModel.sleepingOrOfflineCount)",
                subtitle: "Tracked offline",
                systemImage: "moon.zzz.fill",
                tint: StationhousePalette.statusColor(for: .sleeping)
            )
            KPIStatCard(
                title: "Local AI",
                value: "\(viewModel.healthyAICount)/\(viewModel.localAIStatuses.count)",
                subtitle: "Healthy endpoints",
                systemImage: "cpu.fill",
                tint: StationhousePalette.accent
            )
            KPIStatCard(
                title: "Mesh Rx",
                value: DashboardFormatting.formatByteRate(viewModel.latestRxRate),
                subtitle: "Tx \(DashboardFormatting.formatByteRate(viewModel.latestTxRate))",
                systemImage: "arrow.up.arrow.down",
                tint: StationhousePalette.accentBright
            )
        }
    }

    private var categoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(title: "All", symbol: "square.grid.2x2", isSelected: viewModel.selectedCategoryID == nil) {
                    withAnimation(reduceMotion ? nil : .snappy) {
                        viewModel.selectedCategoryID = nil
                    }
                }
                ForEach(viewModel.classifier.sortedCategories) { category in
                    filterPill(
                        title: category.displayName,
                        symbol: category.symbolName,
                        isSelected: viewModel.selectedCategoryID == category.id
                    ) {
                        withAnimation(reduceMotion ? nil : .snappy) {
                            viewModel.selectedCategoryID = category.id
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func filterPill(title: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background {
                Capsule()
                    .fill(isSelected ? AnyShapeStyle(StationhousePalette.accent) : AnyShapeStyle(.thinMaterial))
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .overlay {
                Capsule()
                    .strokeBorder(isSelected ? Color.clear : Color.primary.opacity(0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}

struct DeviceCardView: View {
    let device: DeviceNode
    let telemetry: StatV2Snapshot?
    let childCount: Int
    let siteLabel: String?
    let now: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            GlassCard(cornerRadius: 16, padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: symbolName(for: device.kind))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StationhousePalette.statusColor(for: device.reachability))
                            .frame(width: 34, height: 34)
                            .background(
                                StationhousePalette.statusColor(for: device.reachability).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(device.name)
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if device.categorySource == .manual {
                                    TagBadge("Pinned", tint: StationhousePalette.accent)
                                }
                            }
                            Text(device.hardware ?? device.kind.rawValue.capitalized)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        StatusDot(
                            color: StationhousePalette.statusColor(for: device.reachability),
                            size: 8,
                            glow: device.reachability == .online
                        )
                    }

                        if let telemetry {
                            HStack(spacing: 12) {
                                metricChip(label: "CPU", value: DashboardFormatting.formatPercent(telemetry.cpuPercent))
                                metricChip(label: "GPU", value: DashboardFormatting.formatPercent(telemetry.gpuPercent))
                                metricChip(
                                    label: "MEM",
                                    value: telemetry.memUsedMB.map { "\($0 / 1024)G" } ?? "--"
                                )
                                metricChip(
                                    label: "TMP",
                                    value: telemetry.temperatureC.map { "\($0)°C" } ?? "--"
                                )
                            }
                        }

                        Spacer(minLength: 0)

                        HStack(spacing: 6) {
                        StatusPill(
                            ReachabilityBadge.label(for: device.reachability),
                            color: StationhousePalette.statusColor(for: device.reachability),
                            showDot: false
                        )
                        if let lastSeen = DashboardFormatting.lastSeenText(for: device, relativeTo: now) {
                            Text("Seen \(lastSeen)")
                                .font(.system(size: 10, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        if let siteLabel {
                            TagBadge(siteLabel, tint: .secondary)
                        }
                        Spacer()
                        if childCount > 0 {
                            HStack(spacing: 3) {
                                Text("\(childCount) linked")
                                    .font(.system(size: 10, weight: .semibold))
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .foregroundStyle(StationhousePalette.accent)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(device.name), \(ReachabilityBadge.label(for: device.reachability))")
    }

    private func metricChip(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.tertiary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }

    private func symbolName(for kind: DeviceKind) -> String {
        switch kind {
        case .computer: "desktopcomputer"
        case .server: "server.rack"
        case .singleBoardComputer: "memorychip"
        case .phone: "iphone"
        case .tablet: "ipad"
        case .nas: "externaldrive.connected.to.line.below"
        case .router: "wifi.router"
        case .hub: "point.3.connected.trianglepath.dotted"
        case .accessPoint: "wifi"
        case .bluetoothController: "dot.radiowaves.left.and.right"
        case .appleTV: "appletv"
        case .homePod: "homepodmini"
        case .smartSpeaker: "hifispeaker"
        case .mediaPlayer: "play.tv"
        case .smartHome: "house"
        case .light: "lightbulb.fill"
        case .sensor: "sensor.fill"
        case .appliance: "refrigerator"
        case .unknown: "questionmark.circle"
        }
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
                            GlassCard(cornerRadius: 12, padding: 12) {
                                HStack(spacing: 10) {
                                    StatusDot(
                                        color: StationhousePalette.statusColor(for: child.reachability),
                                        size: 8,
                                        glow: child.reachability == .online
                                    )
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
        .frame(minWidth: 420, idealWidth: 480, minHeight: 340, idealHeight: 400)
    }
}
