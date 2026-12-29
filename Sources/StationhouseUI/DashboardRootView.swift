import SwiftUI
import StationhouseKit

public struct DashboardRootView: View {
    @Bindable var viewModel: StationhouseViewModel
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
            .frame(minWidth: 760, minHeight: 520)
        #endif
    }

    private var regularLayout: some View {
        HStack(spacing: 0) {
            mainSidebar
                .frame(width: 224)

            Divider()
                .opacity(0.45)

            contentColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(StationhousePalette.windowBackground)
        .searchable(text: $viewModel.searchText, prompt: "Search devices")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await viewModel.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .help("Refresh snapshots (⌘R)")
            }
        }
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
                AgentsView(viewModel: viewModel)
                    .navigationTitle("Agents")
            }
            .tabItem { Label("Agents", systemImage: "point.3.connected.trianglepath.dotted") }
            .tag(StationhouseTab.agents)

            NavigationStack {
                ActivityView(viewModel: viewModel)
                    .navigationTitle("Activity")
            }
            .tabItem { Label("Activity", systemImage: "waveform.path.ecg") }
            .tag(StationhouseTab.activity)

            NavigationStack {
                LocalAIView(viewModel: viewModel)
                    .navigationTitle("Local AI")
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
        .tint(StationhousePalette.accent)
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
        } label: {
            HStack(spacing: 4) {
                Text(viewModel.selectedSite?.name ?? "All Sites")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
            }
        }
    }

    private var mainSidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(StationhousePalette.accent)
                    .frame(width: 28, height: 28)
                    .overlay {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Stationhouse")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                    Text(viewModel.isDemoMode ? "Demo Fixtures" : "Live · Read-Only")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(viewModel.isDemoMode ? Color.orange : StationhousePalette.accentBright)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)

            VStack(alignment: .leading, spacing: 4) {
                SectionMicroLabel("Views")
                    .padding(.horizontal, 14)
                    .padding(.bottom, 2)

                ForEach([StationhouseTab.devices, .agents, .activity, .localAI]) { tab in
                    sidebarTabButton(tab)
                }
            }

            Divider()
                .opacity(0.4)
                .padding(.horizontal, 14)

            VStack(alignment: .leading, spacing: 4) {
                SectionMicroLabel("Sites")
                    .padding(.horizontal, 14)
                    .padding(.bottom, 2)

                siteButton(id: nil, title: "All Sites", badge: "\(viewModel.sites.count)", color: StationhousePalette.accent)

                ForEach(viewModel.siteSwitcherItems) { item in
                    siteButton(
                        id: item.id,
                        title: item.name,
                        badge: item.badgeText,
                        color: StationhousePalette.siteColor(for: item.connectivity)
                    )
                }
            }

            Spacer()

            VStack(spacing: 8) {
                if !viewModel.trafficSeries.isEmpty {
                    GlassCard(cornerRadius: 12, padding: 10) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                SectionMicroLabel("Mesh Traffic")
                                Spacer()
                                Text(DashboardFormatting.formatByteRate(viewModel.latestRxRate))
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(StationhousePalette.accentBright)
                            }
                            SparklineView(
                                values: viewModel.trafficSeries.map(\.rxBytesPerSecond),
                                strokeColor: StationhousePalette.accentBright,
                                height: 24
                            )
                        }
                    }
                    .padding(.horizontal, 10)
                }

                sidebarTabButton(.settings)
                    .padding(.bottom, 10)
            }
        }
        .background(Color.primary.opacity(0.02))
    }

    private func sidebarTabButton(_ tab: StationhouseTab) -> some View {
        let isSelected = viewModel.selectedTab == tab
        return Button {
            viewModel.selectedTab = tab
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 20)
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular, design: .rounded))
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? StationhousePalette.accent : Color.primary)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(StationhousePalette.accent.opacity(0.12))
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
    }

    private func siteButton(id: String?, title: String, badge: String, color: Color) -> some View {
        let isSelected = viewModel.selectedSiteID == id && viewModel.selectedTab == .devices
        return Button {
            viewModel.selectedSiteID = id
            viewModel.selectedTab = .devices
        } label: {
            HStack(spacing: 8) {
                StatusDot(color: color, size: 7, glow: isSelected)
                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular, design: .rounded))
                    .lineLimit(1)
                Spacer()
                Text(badge)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(color.opacity(0.11), in: Capsule())
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
    }

    @ViewBuilder
    private var contentColumn: some View {
        switch viewModel.selectedTab {
        case .devices:
            DevicesView(viewModel: viewModel)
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
