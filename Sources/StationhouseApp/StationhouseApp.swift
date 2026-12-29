import SwiftUI
import StationhouseKit
import StationhouseUI

@main
struct StationhouseApp: App {
    @State private var viewModel: StationhouseViewModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let args = CommandLine.arguments
        let useDemo = args.contains("--demo") || args.contains("--snapshot-dir")
        let vm = StationhouseViewModel(
            storeFile: useDemo ? InMemoryStoreFile() : StationhouseViewModel.defaultDiskStore(),
            loadDemoFixtures: useDemo
        )
        _viewModel = State(initialValue: vm)

        #if os(macOS)
        if let idx = args.firstIndex(of: "--snapshot-dir"), idx + 1 < args.count {
            let outDir = args[idx + 1]
            Task { @MainActor in
                SnapshotHarness.renderAll(to: outDir)
                NSApplication.shared.terminate(nil)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            DashboardRootView(viewModel: viewModel)
                .tint(StationhousePalette.accent)
                .task {
                    viewModel.startLivePolling()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    viewModel.setAppActive(newPhase == .active)
                }
        }
        #if os(macOS)
        .defaultSize(width: 1180, height: 760)
        #endif
        #if os(macOS) || os(iOS)
        .commands {
            CommandMenu("Navigate") {
                Button("Devices") { viewModel.selectedTab = .devices }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Tree") { viewModel.selectedTab = .tree }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Agents") { viewModel.selectedTab = .agents }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Activity") { viewModel.selectedTab = .activity }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Local AI") { viewModel.selectedTab = .localAI }
                    .keyboardShortcut("5", modifiers: .command)
                Divider()
                Button("Settings") { viewModel.selectedTab = .settings }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }
        #endif
    }
}

#if os(macOS)
import AppKit

@MainActor
enum SnapshotHarness {
    static func renderAll(to directory: String) {
        let fm = FileManager.default
        let dirURL = URL(fileURLWithPath: directory)
        try? fm.createDirectory(at: dirURL, withIntermediateDirectories: true)

        func capture(name: String, width: CGFloat = 1200, height: CGFloat = 780, scheme: ColorScheme, configure: (StationhouseViewModel) -> Void) {
            let vm = StationhouseViewModel(loadDemoFixtures: true)
            configure(vm)
            let root = DashboardRootView(viewModel: vm)
                .environment(\.colorScheme, scheme)
                .frame(width: width, height: height)
                .background(scheme == .dark ? Color(red: 0.08, green: 0.10, blue: 0.12) : Color(red: 0.95, green: 0.96, blue: 0.97))

            let hosting = NSHostingView(rootView: root)
            hosting.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            hosting.frame = CGRect(x: 0, y: 0, width: width, height: height)
            hosting.layoutSubtreeIfNeeded()

            guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
                fputs("SnapshotHarness: failed bitmap rep for \(name)\n", stderr)
                return
            }
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                let url = dirURL.appendingPathComponent("\(name).png")
                try? png.write(to: url)
                fputs("SnapshotHarness: wrote \(url.lastPathComponent)\n", stderr)
            }
        }

        capture(name: "devices-dark", scheme: .dark) { $0.selectedTab = .devices; $0.selectedSiteID = "site-primary" }
        capture(name: "devices-light", scheme: .light) { $0.selectedTab = .devices; $0.selectedSiteID = "site-primary" }
        capture(name: "tree-dark", scheme: .dark) { $0.selectedTab = .tree; $0.selectedSiteID = nil }
        capture(name: "devices-dormant-dark", scheme: .dark) { $0.selectedTab = .devices; $0.selectedSiteID = "site-apt-a" }
        capture(name: "agents-dark", scheme: .dark) { $0.selectedTab = .agents }
        capture(name: "local-ai-dark", scheme: .dark) { $0.selectedTab = .localAI }
        capture(name: "activity-dark", scheme: .dark) { $0.selectedTab = .activity }
        capture(name: "settings-sites-dark", scheme: .dark) { $0.selectedTab = .settings; $0.selectedSettingsSection = .sites }
        capture(name: "settings-categories-light", scheme: .light) { $0.selectedTab = .settings; $0.selectedSettingsSection = .categories }
        capture(name: "settings-controls-dark", scheme: .dark) { $0.selectedTab = .settings; $0.selectedSettingsSection = .controls }
        capture(name: "settings-about-dark", scheme: .dark) { $0.selectedTab = .settings; $0.selectedSettingsSection = .about }
        capture(name: "devices-empty-dark", scheme: .dark) { $0.selectedTab = .devices; $0.isEmptyStateForced = true }
        capture(name: "devices-error-dark", scheme: .dark) { $0.selectedTab = .devices; $0.lastErrorMessage = "Collector collector-primary.example:7840 timed out; showing last-known snapshot." }
        capture(name: "devices-tiny-dark", width: 800, height: 540, scheme: .dark) { $0.selectedTab = .devices; $0.selectedSiteID = "site-primary" }
        // Standalone gateway drill-down capture
        let gwVM = StationhouseViewModel(loadDemoFixtures: true)
        if let gw = gwVM.devices.first(where: { $0.id == "gw-hallway" }) {
            let sheet = GatewayDetailSheet(gateway: gw, children: gwVM.children(of: gw), now: gwVM.now, onClose: {})
                .environment(\.colorScheme, .dark)
                .frame(width: 500, height: 390)
                .background(Color(red: 0.10, green: 0.12, blue: 0.14))
            let hosting = NSHostingView(rootView: sheet)
            hosting.appearance = NSAppearance(named: .darkAqua)
            hosting.frame = CGRect(x: 0, y: 0, width: 500, height: 390)
            hosting.layoutSubtreeIfNeeded()
            if let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) {
                hosting.cacheDisplay(in: hosting.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: dirURL.appendingPathComponent("gateway-drilldown-dark.png"))
                    fputs("SnapshotHarness: wrote gateway-drilldown-dark.png\n", stderr)
                }
            }
        }
    }
}
#endif
