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
        ("6C:3B:6B:12:34:56", "TerraMaster"),
        ("A4:83:E7:AA:BB:CC", "Apple"),
        ("02:11:22:33:44:55", "Private MAC"),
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
}
