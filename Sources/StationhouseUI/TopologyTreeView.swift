import SwiftUI
import StationhouseKit

/// Multi-root expandable topology tree organized by site/location root nodes.
/// Each device expands to reveal connected sub-devices, LLM/AI services & models,
/// advertised Bonjour/mDNS services, lazily scanned open ports, and IP addresses.
public struct TopologyTreeView: View {
    @Bindable var viewModel: StationhouseViewModel
    @State private var expandedSites: Set<String> = []
    @State private var expandedDevices: Set<String> = []
    @State private var hasInitializedExpansion = false

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    private var visibleSites: [Site] {
        let base: [Site]
        if let selected = viewModel.selectedSite {
            base = [selected]
        } else {
            base = viewModel.sites.sorted { $0.sortOrder < $1.sortOrder }
        }
        return base
    }

    private func devices(in site: Site) -> [DeviceNode] {
        let siteDevices: [DeviceNode]
        if site.id == "site-tailnet" {
            siteDevices = viewModel.devices.filter {
                ($0.siteID == "site-tailnet" || $0.capabilities.contains(.tailscalePeer)) && $0.isVisible
            }
        } else {
            siteDevices = viewModel.devices.filter { $0.siteID == site.id && $0.isVisible }
        }
        let tree = DeviceTree(nodes: siteDevices)
        let query = viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let roots = tree.roots.filter { node in
            if viewModel.hideOfflineDevices, node.reachability == .offline { return false }
            if query.isEmpty { return true }
            if node.name.lowercased().contains(query) ||
                (node.hardware?.lowercased().contains(query) ?? false) ||
                node.kind.rawValue.lowercased().contains(query) {
                return true
            }
            if viewModel.ipAddressesByDeviceID[node.id]?.contains(where: { $0.lowercased().contains(query) }) == true {
                return true
            }
            if viewModel.aiStatuses(for: node).contains(where: { status in
                status.name.lowercased().contains(query) ||
                status.loadedModels.contains(where: { $0.id.lowercased().contains(query) })
            }) {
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
        return roots.sorted { ($0.effectiveCategory, $0.name) < ($1.effectiveCategory, $1.name) }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text("Expand any site or device to inspect sub-nodes, AI models, Bonjour services, and open ports.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Expand All") {
                        expandedSites = Set(visibleSites.map(\.id))
                        var allDeviceIDs: Set<String> = []
                        for site in visibleSites {
                            for dev in devices(in: site) {
                                allDeviceIDs.insert(dev.id)
                            }
                        }
                        expandedDevices = allDeviceIDs
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Collapse All") {
                        expandedDevices.removeAll()
                        expandedSites.removeAll()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if visibleSites.isEmpty {
                    GlassCard(cornerRadius: 16, padding: 24) {
                        ContentUnavailableView(
                            "No Sites Configured",
                            systemImage: "building.2",
                            description: Text("Add a site in Settings to see its device topology.")
                        )
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    ForEach(visibleSites) { site in
                        let siteNodes = devices(in: site)
                        let onlineCount = siteNodes.filter { $0.reachability == .online }.count
                        GlassCard(cornerRadius: 16, padding: 14) {
                            DisclosureGroup(isExpanded: binding(for: site.id, in: $expandedSites)) {
                                if siteNodes.isEmpty {
                                    Text("No matching devices in this site.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.top, 8)
                                        .padding(.leading, 8)
                                } else {
                                    VStack(spacing: 8) {
                                        ForEach(siteNodes) { device in
                                            deviceBranch(device)
                                        }
                                    }
                                    .padding(.top, 10)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: site.kind == .tailnet ? "point.3.connected.trianglepath.dotted" : (site.kind == .remoteCloud ? "cloud" : "house.fill"))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(StationhousePalette.siteColor(for: site.connectivity))
                                    Text(site.name)
                                        .font(.system(size: 16, weight: .bold, design: .rounded))
                                    StatusPill(site.connectivity.rawValue.capitalized, color: StationhousePalette.siteColor(for: site.connectivity))
                                    Spacer()
                                    Text("\(onlineCount) / \(siteNodes.count) online")
                                        .font(.system(size: 11, weight: .medium, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .onAppear {
            guard !hasInitializedExpansion else { return }
            hasInitializedExpansion = true
            expandedSites = Set(visibleSites.map(\.id))
            // Pre-expand nodes that already host AI models or gateway sub-devices
            for site in visibleSites {
                for dev in devices(in: site) {
                    if !viewModel.aiStatuses(for: dev).isEmpty || !viewModel.children(of: dev).isEmpty {
                        expandedDevices.insert(dev.id)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func deviceBranch(_ device: DeviceNode) -> some View {
        let children = viewModel.children(of: device)
        let aiList = viewModel.aiStatuses(for: device)
        let mdns = viewModel.mdnsServicesByDeviceID[device.id] ?? []
        let ips = viewModel.ipAddressesByDeviceID[device.id] ?? []
        let ports = viewModel.scannedPortsByDeviceID[device.id]
        let isScanning = viewModel.scanningDeviceIDs.contains(device.id)
        let canScan = ips.contains(where: { !$0.contains(":") && $0 != "127.0.0.1" })

        VStack(alignment: .leading, spacing: 6) {
            DisclosureGroup(isExpanded: binding(for: device.id, in: $expandedDevices)) {
                VStack(alignment: .leading, spacing: 8) {
                    // Network / IPs
                    if !ips.isEmpty {
                        treeLeafSection(title: "Addresses", systemImage: "network") {
                            ForEach(ips, id: \.self) { ip in
                                Text(ip)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Local AI / LLM Services & Models
                    if !aiList.isEmpty {
                        treeLeafSection(title: "AI Services", systemImage: "cpu") {
                            ForEach(aiList) { status in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        StatusDot(color: StationhousePalette.aiHealthColor(for: status.health), size: 6, glow: status.health == .healthy)
                                        Text(status.name)
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        if status.authRequired {
                                            TagBadge("Auth", tint: .orange)
                                        }
                                        TagBadge(status.health.rawValue, tint: StationhousePalette.aiHealthColor(for: status.health))
                                    }
                                    if status.loadedModels.isEmpty {
                                        Text(status.authRequired ? "Online (API key required for model list)" : "No model names reported")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.tertiary)
                                            .padding(.leading, 12)
                                    } else {
                                        ForEach(status.loadedModels) { model in
                                            Text("• \(model.id)")
                                                .font(.system(size: 11, design: .monospaced))
                                                .foregroundStyle(.primary.opacity(0.88))
                                                .padding(.leading, 12)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Bonjour / mDNS Services
                    if !mdns.isEmpty {
                        treeLeafSection(title: "Advertised Services", systemImage: "dot.radiowaves.left.and.right") {
                            HStack(spacing: 6) {
                                ForEach(mdns, id: \.self) { svc in
                                    TagBadge(svc.replacingOccurrences(of: "._tcp", with: "").replacingOccurrences(of: "._udp", with: ""), tint: StationhousePalette.accentBright)
                                }
                            }
                        }
                    }

                    // Sub-Devices (Gateways)
                    if !children.isEmpty {
                        treeLeafSection(title: "Sub-Devices (\(children.count))", systemImage: "point.3.connected.trianglepath.dotted") {
                            ForEach(children) { child in
                                HStack(spacing: 8) {
                                    StatusDot(color: StationhousePalette.statusColor(for: child.reachability), size: 6, glow: child.reachability == .online)
                                    Text(child.name)
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                    Text(child.hardware ?? child.kind.rawValue.capitalized)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    // Scanned Open Ports
                    treeLeafSection(title: "Open Ports", systemImage: "shield.lefthalf.filled") {
                        if let ports {
                            if ports.isEmpty {
                                Text("No common TCP ports open.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.tertiary)
                            } else {
                                ForEach(ports) { sp in
                                    HStack(spacing: 8) {
                                        Text(":\(sp.port)")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(StationhousePalette.accentBright)
                                        Text(sp.serviceName)
                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                        if let banner = sp.banner, !banner.isEmpty {
                                            Text("— \(banner)")
                                                .font(.system(size: 10))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                            }
                        } else if canScan {
                            Text("Not scanned yet — click Scan to check common TCP ports.")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        } else {
                            Text("No scannable IPv4 address reported.")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 36)
                .padding(.top, 6)
                .padding(.bottom, 4)
            } label: {
                HStack(spacing: 10) {
                    DeviceArtworkView(kind: device.kind, name: device.name, hardware: device.hardware, isOnline: device.reachability == .online, size: 28)
                    StatusDot(color: StationhousePalette.statusColor(for: device.reachability), size: 7, glow: device.reachability == .online)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(device.name)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                            if !aiList.isEmpty {
                                TagBadge("\(aiList.count) AI", tint: StationhousePalette.accentBright)
                            }
                            if !children.isEmpty {
                                TagBadge("\(children.count) sub", tint: .secondary)
                            }
                            if let ports, !ports.isEmpty {
                                TagBadge("\(ports.count) ports", tint: StationhousePalette.accent)
                            }
                        }
                        Text(device.hardware ?? device.kind.rawValue.capitalized)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    if canScan {
                        Button {
                            expandedDevices.insert(device.id)
                            Task { await viewModel.scanPorts(for: device) }
                        } label: {
                            if isScanning {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Label(ports == nil ? "Scan" : "Rescan", systemImage: "dot.scope")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(isScanning)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func treeLeafSection<Content: View>(
        title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.5)
                    .foregroundStyle(.tertiary)
            }
            content()
        }
    }

    private func binding(for id: String, in set: Binding<Set<String>>) -> Binding<Bool> {
        Binding(
            get: { set.wrappedValue.contains(id) },
            set: { isOn in
                if isOn {
                    set.wrappedValue.insert(id)
                } else {
                    set.wrappedValue.remove(id)
                }
            }
        )
    }
}
