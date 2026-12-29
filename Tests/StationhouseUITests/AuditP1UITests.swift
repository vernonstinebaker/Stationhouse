import Foundation
import Testing
@testable import StationhouseKit
@testable import StationhouseUI

@MainActor
@Suite("Audit P1 — Search children/IPs, category icon edits & offline badge precedence")
struct AuditP1UITests {
    @Test func searchMatchesGatewayChildrenAndIPAddresses() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.selectedSiteID = "site-primary"

        // Gateway child ("Reading Lamp" is a child of "Hallway Gateway")
        vm.searchText = "Reading Lamp"
        #expect(vm.visibleDevices.map(\.id) == ["gw-hallway"])

        // IP address lookup ("192.0.2.12" belongs to "Compute Node")
        vm.searchText = "192.0.2.12"
        #expect(vm.visibleDevices.map(\.id) == ["dev-spark"])
    }

    @Test func editingCategoryPersistsSymbolName() throws {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let target = try #require(vm.classifier.categories.first(where: { $0.id == DeviceCategory.media.id }))
        var draft = CategoryEditorDraft.forEdit(target)
        draft.name = "AV & Media"
        draft.symbolName = "tv.fill"
        vm.saveCategoryDraft(draft)

        let updated = try #require(vm.classifier.category(id: DeviceCategory.media.id))
        #expect(updated.displayName == "AV & Media")
        #expect(updated.symbolName == "tv.fill")
    }

    @Test func hide_offline_filter_excludes_offline_devices_while_keeping_online_and_sleeping() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.selectedSiteID = "site-primary"
        let withOffline = vm.visibleDevices
        #expect(withOffline.contains(where: { $0.reachability == .online }))
        #expect(withOffline.contains(where: { $0.reachability == .sleeping }))

        // Force one top-level device offline
        if let idx = vm.devices.firstIndex(where: { $0.id == "dev-nas" }) {
            vm.devices[idx].reachability = .offline
        }
        #expect(vm.visibleDevices.contains(where: { $0.id == "dev-nas" }))

        vm.hideOfflineDevices = true
        #expect(!vm.visibleDevices.contains(where: { $0.id == "dev-nas" }))
        #expect(vm.visibleDevices.contains(where: { $0.reachability == .online }))
        #expect(vm.visibleDevices.contains(where: { $0.reachability == .sleeping }))
    }

    @Test func deviceCountReflectsCategoryOfflineAndSiteFilters() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        vm.selectedSiteID = "site-primary"

        #expect(DeviceCategory.home.displayName == "Smart Home")
        let total = vm.deviceCount(forCategoryID: nil)
        let sum = vm.classifier.sortedCategories.reduce(0) { $0 + vm.deviceCount(forCategoryID: $1.id) }
        #expect(total == sum)
        #expect(vm.deviceCount(forCategoryID: DeviceCategory.network.id) == 2)
        #expect(vm.deviceCount(forCategoryID: DeviceCategory.home.id) == 2)
        #expect(vm.deviceCount(forCategoryID: DeviceCategory.media.id) == 2)

        if let idx = vm.devices.firstIndex(where: { $0.id == "dev-router" }) {
            vm.devices[idx].reachability = .offline
        }
        vm.hideOfflineDevices = true
        #expect(vm.deviceCount(forCategoryID: DeviceCategory.network.id) == 1)
        #expect(vm.deviceCount(forCategoryID: nil) == total - 1)
    }

    @Test func resetMemoryPeakClearsTrackedDevicePeak() throws {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let peakBefore = try #require(vm.memoryPeaksByDevice["vps-edge"])
        #expect(peakBefore.pressureLevel == .elevated)

        vm.resetMemoryPeak(for: "vps-edge")
        #expect(vm.memoryPeaksByDevice["vps-edge"] == nil)
        #expect(vm.memoryPeaksByDevice["dev-desk-mini"] != nil)
    }

    @Test func setAppActiveUpdatesPollingCadenceAndFlag() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        #expect(vm.isAppActive == true)
        let activeCadence = vm.activePollingCadence
        #expect(activeCadence.fastPollInterval <= 15)

        vm.setAppActive(false)
        #expect(vm.isAppActive == false)
        #expect(vm.activePollingCadence.fastPollInterval >= 30)
        #expect(vm.activePollingCadence.lanDiscoveryInterval >= 180)

        vm.setAppActive(true)
        #expect(vm.isAppActive == true)
        #expect(vm.activePollingCadence.fastPollInterval <= 15)
        #expect(vm.activePollingCadence.lanDiscoveryInterval == 60)
    }

    @Test func localInterfaceAddressesExcludesLoopbackAndLinkLocal() {
        let addrs = DeepLANProbe.readLocalInterfaceAddresses()
        for ip in addrs.ipAddresses {
            #expect(!ip.hasPrefix("127."))
            #expect(!ip.hasPrefix("169.254."))
            #expect(ip != "0.0.0.0")
        }
        for mac in addrs.macAddresses {
            #expect(mac.count == 12)
            #expect(mac == mac.lowercased())
            #expect(mac.allSatisfy { $0.isHexDigit })
        }
    }
}
