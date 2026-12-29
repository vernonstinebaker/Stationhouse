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
}
