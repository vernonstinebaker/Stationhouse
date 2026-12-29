import SwiftUI
import StationhouseKit

public struct DashboardRootView: View {
    @Bindable var viewModel: StationhouseViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    public init(viewModel: StationhouseViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            compactLayout
        } else {
            regularLayout
        }
        #else
        regularLayout
            .frame(minWidth: 720, minHeight: 520)
        #endif
    }

    private var regularLayout: some View {
        ZStack {
            DuskAtmosphereBackground()

            HStack(spacing: 14) {
                // Floating translucent pill rail (TailDeck-style)
                floatingIconRail
                    .padding(.leading, 14)

                VStack(alignment: .leading, spacing: 12) {
                    topHeaderBar

                    topPillStrip

                    contentColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.top, 14)
            }
        }
    }

    private var floatingIconRail: some View {
        VStack(spacing: 10) {
            ForEach(StationhouseTab.allCases) { tab in
                let isSelected = viewModel.selectedTab == tab
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                        viewModel.selectedTab = tab
                    }
                } label: {
                    Image(systemName: tab.symbolName)
                        .font(.system(size: 14, weight: isSelected ? .bold : .medium))
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : (colorScheme == .dark ? Color.white.opacity(0.75) : Color.primary.opacity(0.72))
                        )
                        .frame(width: 36, height: 36)
                        .background {
                            if isSelected {
                                Circle().fill(
                                    colorScheme == .dark
                                        ? Color.white.opacity(0.24)
                                        : StationhousePalette.accent
                                )
                            }
                        }
                }
                .buttonStyle(.plain)
                .help(tab.title)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 1))
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
    }

    private var topHeaderBar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(StationhousePalette.accentBright)
                        .frame(width: 8, height: 8)
                    Text("Stationhouse")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                    Text(viewModel.selectedSite?.name ?? "All Sites")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Text(viewModel.selectedTab.title)
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text(headerSubtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Live / Tailscale status pills + filter search + refresh
            VStack(alignment: .trailing, spacing: 8) {
                HStack(spacing: 8) {
                    StatusPill(
                        viewModel.isDemoMode ? "Demo Fixtures" : "Live",
                        color: viewModel.isDemoMode ? .orange : StationhousePalette.statusColor(for: .online)
                    )
                    if !viewModel.tailscalePeers.isEmpty {
                        if viewModel.tailscaleStatusNote != nil {
                            StatusPill("Tailscale (Stale)", color: .orange)
                        } else {
                            StatusPill("Tailscale", color: StationhousePalette.statusColor(for: .online))
                        }
                    }
                    // Site switcher menu pill
                    Menu {
                        Button("All Sites") { viewModel.selectedSiteID = nil }
                        Divider()
                        ForEach(viewModel.siteSwitcherItems) { item in
                            Button("\(item.name) (\(item.badgeText))") {
                                viewModel.selectedSiteID = item.id
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "building.2")
                                .font(.system(size: 10, weight: .semibold))
                            Text(viewModel.selectedSite?.name ?? "All Sites")
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    if viewModel.selectedTab == .devices || viewModel.selectedTab == .tree {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            TextField("Filter devices", text: $viewModel.searchText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .frame(width: 150)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    }

                    Button {
                        Task { await viewModel.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 30, height: 30)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("r", modifiers: .command)
                    .accessibilityLabel("Refresh probes")
                    .help("Refresh probes (⌘R)")
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private var topPillStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // View switcher pill group (always visible so navigation back is 1 click)
                HStack(spacing: 2) {
                    ForEach([StationhouseTab.devices, .tree, .agents, .activity, .localAI]) { tab in
                        let selected = viewModel.selectedTab == tab
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                                viewModel.selectedTab = tab
                            }
                        } label: {
                            Text(tab.title)
                                .font(.system(size: 12, weight: selected ? .semibold : .medium, design: .rounded))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background {
                                    if selected {
                                        Capsule().fill(
                                            colorScheme == .dark
                                                ? Color.white.opacity(0.24)
                                                : StationhousePalette.accent.opacity(0.18)
                                        )
                                    }
                                }
                                .foregroundStyle(
                                    selected
                                        ? (colorScheme == .dark ? Color.white : StationhousePalette.accent)
                                        : Color.primary.opacity(0.78)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(tab.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(3)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))

                if viewModel.selectedTab == .devices || viewModel.selectedTab == .tree {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                            viewModel.hideOfflineDevices.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: viewModel.hideOfflineDevices ? "eye.slash.fill" : "eye")
                                .font(.system(size: 11, weight: .semibold))
                            Text(viewModel.hideOfflineDevices ? "Offline Hidden" : "Hide Offline")
                                .font(.system(size: 12, weight: viewModel.hideOfflineDevices ? .semibold : .medium, design: .rounded))
                        }
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .foregroundStyle(
                            viewModel.hideOfflineDevices
                                ? (colorScheme == .dark ? Color.white : StationhousePalette.accent)
                                : Color.primary.opacity(0.78)
                        )
                        .background(
                            viewModel.hideOfflineDevices
                                ? AnyShapeStyle(colorScheme == .dark ? Color.white.opacity(0.24) : StationhousePalette.accent.opacity(0.18))
                                : AnyShapeStyle(.ultraThinMaterial),
                            in: Capsule()
                        )
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide offline devices")
                    .accessibilityAddTraits(viewModel.hideOfflineDevices ? .isSelected : [])
                }

                if viewModel.selectedTab == .devices {
                    // Category filter pill group
                    HStack(spacing: 2) {
                        categoryChip(id: nil, title: "All")
                        ForEach(viewModel.classifier.sortedCategories) { cat in
                            categoryChip(id: cat.id, title: cat.displayName)
                        }
                    }
                    .padding(3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                } else if viewModel.selectedTab == .settings {
                    Button {
                        withAnimation(.snappy(duration: 0.18)) {
                            viewModel.selectedTab = .devices
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 10, weight: .bold))
                            Text("Back to Devices")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func categoryChip(id: String?, title: String) -> some View {
        let selected = viewModel.selectedCategoryID == id
        return Button {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                viewModel.selectedCategoryID = id
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .medium, design: .rounded))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background {
                    if selected {
                        Capsule().fill(
                            colorScheme == .dark
                                ? Color.white.opacity(0.24)
                                : StationhousePalette.accent.opacity(0.18)
                        )
                    }
                }
                .foregroundStyle(
                    selected
                        ? (colorScheme == .dark ? Color.white : StationhousePalette.accent)
                        : Color.primary.opacity(0.78)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filter by \(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var headerSubtitle: String {
        if viewModel.isDemoMode {
            return "Synthetic golden fixtures — Tailscale, LAN, and Local AI preview"
        }
        return "Tailscale (\(viewModel.tailscalePeers.count)), LAN ARP (\(viewModel.arpEntryCount)), Bonjour (\(viewModel.bonjourRecordCount)), and Local AI"
    }

    private var compactLayout: some View {
        TabView(selection: $viewModel.selectedTab) {
            NavigationStack {
                DevicesView(viewModel: viewModel)
                    .navigationTitle("Stationhouse")
                    .toolbar { compactSiteMenu }
            }
            .tabItem { Label("Devices", systemImage: "square.grid.2x2") }
            .tag(StationhouseTab.devices)

            NavigationStack {
                TopologyTreeView(viewModel: viewModel)
                    .navigationTitle("Tree")
                    .toolbar { compactSiteMenu }
            }
            .tabItem { Label("Tree", systemImage: "list.bullet.indent") }
            .tag(StationhouseTab.tree)

            NavigationStack {
                CompactAgentsActivityView(viewModel: viewModel)
                    .navigationTitle("Agents")
                    .toolbar { compactSiteMenu }
            }
            .tabItem { Label("Agents", systemImage: "point.3.connected.trianglepath.dotted") }
            .tag(StationhouseTab.agents)

            NavigationStack {
                LocalAIView(viewModel: viewModel)
                    .navigationTitle("Local AI")
                    .toolbar { compactSiteMenu }
            }
            .tabItem { Label("Local AI", systemImage: "cpu") }
            .tag(StationhouseTab.localAI)

            NavigationStack {
                SettingsView(viewModel: viewModel)
                    .navigationTitle("Settings")
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(StationhouseTab.settings)
        }
        .tint(StationhousePalette.accentBright)
    }

    private struct CompactAgentsActivityView: View {
        @Bindable var viewModel: StationhouseViewModel
        @State private var mode = 0

        var body: some View {
            VStack(spacing: 8) {
                Picker("View", selection: $mode) {
                    Text("Peers").tag(0)
                    Text("Activity").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                if mode == 0 {
                    AgentsView(viewModel: viewModel)
                } else {
                    ActivityView(viewModel: viewModel)
                }
            }
        }
    }

    private var compactSiteMenu: some ToolbarContent {
        #if os(iOS)
        ToolbarItem(placement: .topBarTrailing) {
            siteMenuContent
        }
        #else
        ToolbarItem(placement: .primaryAction) {
            siteMenuContent
        }
        #endif
    }

    private var siteMenuContent: some View {
        Menu {
            Button("All Sites") { viewModel.selectedSiteID = nil }
            Divider()
            ForEach(viewModel.siteSwitcherItems) { item in
                Button("\(item.name) (\(item.badgeText))") {
                    viewModel.selectedSiteID = item.id
                }
            }
            Divider()
            Button {
                viewModel.hideOfflineDevices.toggle()
            } label: {
                Label(
                    viewModel.hideOfflineDevices ? "Show Offline Devices" : "Hide Offline Devices",
                    systemImage: viewModel.hideOfflineDevices ? "eye" : "eye.slash"
                )
            }
        } label: {
            HStack(spacing: 4) {
                Text(viewModel.selectedSite?.name ?? "All Sites")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
        }
    }

    @ViewBuilder
    private var contentColumn: some View {
        switch viewModel.selectedTab {
        case .devices:
            DevicesView(viewModel: viewModel)
        case .tree:
            TopologyTreeView(viewModel: viewModel)
        case .agents:
            AgentsView(viewModel: viewModel)
        case .activity:
            ActivityView(viewModel: viewModel)
        case .localAI:
            LocalAIView(viewModel: viewModel)
        case .settings:
            SettingsView(viewModel: viewModel)
        }
    }
}
