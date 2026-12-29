import Foundation
import Testing
@testable import StationhouseKit
@testable import StationhouseUI

@MainActor
@Suite("StationhouseUI ViewModel & DeepLANProbe tests")
struct StationhouseUIViewModelTests {
    @Test func demoModePopulatesSitesDevicesAndMetrics() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        #expect(vm.isDemoMode == true)
        #expect(vm.sites.count == 3)
        #expect(!vm.groupedDevices.isEmpty)
        #expect(vm.onlineDeviceCount > 0)
        #expect(vm.healthyAICount == 2)
        #expect(vm.latestRxRate != nil)
    }

    @Test func searchAndCategoryFiltersNarrowVisibleDevices() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.selectedSiteID = "site-primary"
        vm.searchText = "Desk Mini"
        #expect(vm.visibleDevices.map(\.name) == ["Desk Mini"])

        vm.searchText = ""
        vm.selectedCategoryID = DeviceCategory.media.id
        #expect(!vm.visibleDevices.isEmpty)
        #expect(vm.visibleDevices.allSatisfy { $0.effectiveCategory == DeviceCategory.media.id })
    }

    @Test func emptyStateForcedHidesDevices() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.isEmptyStateForced = true
        #expect(vm.visibleDevices.isEmpty)
        #expect(vm.groupedDevices.isEmpty)
    }

    @Test func siteAddEditDeletePersistsToStore() throws {
        let store = InMemoryStoreFile()
        let vm = StationhouseViewModel(storeFile: store, loadDemoFixtures: false)
        var draft = SiteEditorDraft.forAdd()
        draft.name = "Cabin"
        draft.kind = .home
        draft.connectivity = .dormant
        vm.saveSiteDraft(draft)

        let saved = try store.load()
        #expect(saved.sites.contains(where: { $0.name == "Cabin" }))

        let added = try #require(vm.sites.first(where: { $0.name == "Cabin" }))
        var edit = SiteEditorDraft.forEdit(added)
        edit.name = "Mountain Cabin"
        vm.saveSiteDraft(edit)
        #expect(vm.sites.contains(where: { $0.name == "Mountain Cabin" }))

        vm.selectedSiteID = added.id
        vm.deleteSite(id: added.id)
        #expect(!vm.sites.contains(where: { $0.id == added.id }))
        #expect(vm.selectedSiteID != added.id)
    }

    @Test func categoryAddRenameDeleteAndBuiltInProtection() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        var add = CategoryEditorDraft.forAdd()
        add.name = "Lab Gear"
        add.symbolName = "cpu"
        vm.saveCategoryDraft(add)

        let created = vm.classifier.categories.first(where: { $0.displayName == "Lab Gear" })
        #expect(created != nil)
        if let created {
            vm.setManualOverride(deviceID: "dev-nas", categoryID: created.id)
            vm.selectedCategoryID = created.id
            vm.deleteCustomCategory(id: created.id)
            #expect(vm.selectedCategoryID == nil)
            #expect(vm.devices.first(where: { $0.id == "dev-nas" })?.manualCategoryOverride == nil)
        }

        vm.deleteCustomCategory(id: DeviceCategory.computers.id)
        #expect(vm.lastErrorMessage != nil)
    }

    @Test func manualOverrideSetAndClear() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.setManualOverride(deviceID: "dev-nas", categoryID: DeviceCategory.network.id)
        #expect(vm.devices.first(where: { $0.id == "dev-nas" })?.effectiveCategory == DeviceCategory.network.id)

        vm.setManualOverride(deviceID: "dev-nas", categoryID: nil)
        #expect(vm.devices.first(where: { $0.id == "dev-nas" })?.manualCategoryOverride == nil)
    }

    @Test func dryRunControlsOptInAndAudit() async {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        await vm.runDryRunControl(deviceID: "sub-lamp", action: .toggle)
        #expect(vm.controlAuditLog.last?.outcome == .rejected)

        vm.toggleControlOptIn(deviceID: "sub-lamp")
        await vm.runDryRunControl(deviceID: "sub-lamp", action: .toggle)
        #expect(vm.controlAuditLog.last?.outcome == .dryRunExecuted)
    }

    @Test func gatewayChildrenLookup() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let gw = vm.devices.first(where: { $0.id == "gw-hallway" })
        #expect(gw != nil)
        if let gw {
            #expect(vm.children(of: gw).count == 3)
        }
    }

    @Test func artworkViewResolvesSpecificProfile() {
        let view = DeviceArtworkView(kind: .computer, name: "Desk Mini", hardware: "Mac mini · M4", isOnline: true)
        #expect(view.resolvedProfile == .macMini)
    }

    @Test(arguments: [
        ("FC:EC:DA:11:22:33", "Ubiquiti"),
        ("fc-ec-da-11-22-33", "Ubiquiti"),
        ("DC:A6:32:01:02:03", "Raspberry Pi"),
        ("64:09:80:AA:BB:CC", "Xiaomi"),
        ("54:EF:44:00:11:22", "Aqara"),
        ("00:11:32:12:34:56", "Synology"),
        ("6C:3B:6B:12:34:56", "Routerboard.com"),
        ("A4:83:E7:AA:BB:CC", "Apple"),
        ("02:11:22:33:44:55", "Private Wi-Fi"),
        ("00:AA:BB:CC:DD:EE", nil as String?)
    ])
    func deepLANProbeVendorHint(mac: String, expected: String?) {
        #expect(DeepLANProbe.vendorHint(forMAC: mac) == expected)
    }

    @Test(arguments: [
        (["_sparkesp32._tcp"], "", DeviceKind.server),
        (["_airplay._tcp"], "", DeviceKind.mediaPlayer),
        (["_raop._tcp"], "", DeviceKind.mediaPlayer),
        (["_raop._tcp"], "Kitchen HomePod", DeviceKind.homePod),
        (["_airplay._tcp"], "Master Bedroom Apple TV", DeviceKind.appleTV),
        (["_airplay._tcp"], "Office Mini", DeviceKind.computer),
        (["_hap._tcp"], "HomePodSensor 1234", DeviceKind.sensor),
        (["_hap._tcp"], "", DeviceKind.smartHome),
        (["_matter._tcp"], "", DeviceKind.smartHome),
        (["_miio._udp"], "", DeviceKind.bluetoothController),
        (["_smb._tcp"], "", DeviceKind.nas),
        (["_ipp._tcp"], "", DeviceKind.hub),
        (["_http._tcp"], "", DeviceKind.unknown)
    ])
    func deepLANProbeKindFromServices(services: [String], name: String, expected: DeviceKind) {
        #expect(DeepLANProbe.kindFromServices(services, instanceName: name) == expected)
    }

    @Test func mergedLocalAndTailscaleDeviceVisibleUnderBothSites() {
        let vm = StationhouseViewModel(loadDemoFixtures: false)
        vm.devices = [
            DeviceNode(
                id: "ts-local-mac",
                siteID: "site-local",
                name: "home-mini",
                hardware: "macOS · Direct · Tailscale + LAN + Bonjour",
                kind: .computer,
                autoCategory: DeviceCategory.computers.id,
                reachability: .online,
                isTrackWhenOffline: true,
                capabilities: [.tailscalePeer]
            )
        ]

        vm.selectedSiteID = "site-local"
        #expect(vm.scopedDevices.count == 1)

        vm.selectedSiteID = "site-tailnet"
        #expect(vm.scopedDevices.count == 1)

        vm.selectedSiteID = nil
        #expect(vm.scopedDevices.count == 1)
    }

    @Test func ouiDatabaseParsesQuotedCSVAndShortensVendors() {
        let csv = """
        Registry,Assignment,Organization Name,Organization Address
        MA-L,50EC50,"Shanghai Imilab Technology Co.,Ltd.","Shanghai CN"
        MA-L,0200AB,"SHENZHEN XUNLONG SOFTWARE CO.,LIMITED","Shenzhen CN"
        MA-L,24CF24,"Lierda Science & Technology Group Co., Ltd","Hangzhou CN"
        MA-L,50C7BF,TP-LINK TECHNOLOGIES CO.,LTD.,Shenzhen CN
        """
        let db = OUIDatabase(csvText: csv)
        #expect(db.count == 4)
        #expect(db.vendor(forMAC: "50:ec:50:11:22:33") == "Xiaomi / Imilab")
        #expect(db.vendor(forMAC: "02:00:ab:00:00:01") == "OrangePi (Xunlong)")
        #expect(db.vendor(forMAC: "24:cf:24:aa:bb:cc") == "Lierda IoT")
        #expect(db.vendor(forMAC: "50:c7:bf:11:22:33") == "TP-Link")
        #expect(db.vendor(forMAC: "FF:EE:DD:00:11:22") == nil)
    }

    @Test func bundledOUIDatabaseLoadsOverThirtyThousandEntries() {
        #expect(OUIDatabase.shared.count > 30_000)
        #expect(OUIDatabase.shared.vendor(forMAC: "50:c7:bf:11:22:33") == "TP-Link")
        #expect(OUIDatabase.shared.vendor(forMAC: "dc:a6:32:11:22:33") == "Raspberry Pi")
    }

    @Test func demoModePopulatesPerPeerTrafficSeries() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let onlinePeers = vm.tailscalePeers.filter(\.isOnline)
        #expect(!onlinePeers.isEmpty)
        for peer in onlinePeers {
            let series = vm.trafficSeriesByPeer[peer.id]
            #expect((series?.count ?? 0) >= 2)
        }
    }

    @Test func unknownARPHostStaysUnknownAndGenericNode() {
        let node = DeviceNode(
            id: "arp-00:aa:bb:cc:dd:ee",
            siteID: "site-local",
            name: "LAN Host .99",
            hardware: "192.0.2.99",
            kind: .unknown,
            reachability: .online
        )
        #expect(DeviceArtworkMatcher.profile(for: node) == .genericNode)
        let router = DeviceNode(
            id: "arp-00:aa:bb:cc:dd:01",
            siteID: "site-local",
            name: "LAN Host .1",
            hardware: "192.0.2.1",
            kind: .router,
            reachability: .online
        )
        #expect(DeviceArtworkMatcher.profile(for: router) == .wifiRouter)
    }

    @Test func treeTabAndDemoMetadataAndAIStatusesWork() {
        #expect(StationhouseTab.allCases.contains(.tree))
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        #expect(!(vm.ipAddressesByDeviceID["dev-desk-mini"]?.isEmpty ?? true))
        #expect(!(vm.mdnsServicesByDeviceID["dev-desk-mini"]?.isEmpty ?? true))
        #expect(!(vm.scannedPortsByDeviceID["dev-desk-mini"]?.isEmpty ?? true))
        if let mini = vm.devices.first(where: { $0.id == "dev-desk-mini" }) {
            #expect(!vm.aiStatuses(for: mini).isEmpty)
        }
        #expect(vm.showOfflineTailscalePeers == false)
        vm.showOfflineTailscalePeers = true
        #expect(vm.showOfflineTailscalePeers == true)
    }

    @Test func virtualBridgeAndLocallyAdministeredMACHelpers() {
        #expect(DeepLANProbe.isLocallyAdministeredMAC("d2:11:e5:d1:f7:65") == true)
        #expect(DeepLANProbe.isLocallyAdministeredMAC("9c:47:82:44:bb:35") == false)
        #expect(DeepLANProbe.isVirtualBridgeIP("192.168.64.1") == true)
        #expect(DeepLANProbe.isVirtualBridgeIP("192.168.139.3") == true)
        #expect(DeepLANProbe.isVirtualBridgeIP("192.0.2.10") == false)
    }
}
