import Foundation
import Testing
@testable import StationhouseKit
@testable import StationhouseUI

@MainActor
@Suite("Audit P0 — ViewModel retention, site edits, stale metrics & Unicode safety")
struct AuditP0UITests {
    @Test func refresh_keeps_selected_empty_dormant_site() async {
        let vm = StationhouseViewModel(loadDemoFixtures: false)
        let dormant = Site(id: "site-dormant", name: "Apartment A", kind: .home, connectivity: .dormant, sortOrder: 2)
        vm.sites.append(dormant)
        vm.selectedSiteID = dormant.id
        #expect(vm.scopedDevices.isEmpty)

        vm.applyDiscoveryCycle(
            observations: [
                DiscoveryObservation(stableID: "ts-1", siteID: "site-tailnet", name: "node-1", kind: .computer, reachability: .online, source: "tailscale")
            ],
            at: Date()
        )
        #expect(vm.selectedSiteID == dormant.id)
    }

    @Test func deleting_site_handles_its_devices() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let aptCount = vm.devices.filter { $0.siteID == "site-apt-a" }.count
        #expect(aptCount > 0)
        vm.deleteSite(id: "site-apt-a")
        #expect(!vm.sites.contains(where: { $0.id == "site-apt-a" }))
        #expect(vm.devices.filter { $0.siteID == "site-apt-a" }.isEmpty)
    }

    @Test func editing_site_via_viewmodel_preserves_lastSeen_and_rejects_invalid_url() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let orig = vm.sites.first { $0.id == "site-primary" }!
        #expect(orig.lastSeen != nil)

        var badDraft = SiteEditorDraft.forEdit(orig)
        badDraft.collectorURLText = "ftp://bad.example"
        vm.saveSiteDraft(badDraft)
        #expect(vm.lastErrorMessage != nil)
        #expect(vm.sites.first { $0.id == "site-primary" }?.collectorEndpoint == orig.collectorEndpoint)

        var goodDraft = SiteEditorDraft.forEdit(orig)
        goodDraft.name = "Primary Renamed"
        vm.saveSiteDraft(goodDraft)
        let updated = vm.sites.first { $0.id == "site-primary" }!
        #expect(updated.name == "Primary Renamed")
        #expect(updated.lastSeen == orig.lastSeen)
    }

    @Test func stale_telemetry_not_shown_for_offline_device() {
        let now = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!
        let offlineNode = DeviceNode(id: "d1", siteID: "s1", name: "Node", kind: .computer, reachability: .offline, lastSeen: now.addingTimeInterval(-120))
        let freshSnap = StatV2Snapshot(version: .v2, cpuPercent: 50, sampledAt: now)
        let staleSnap = StatV2Snapshot(version: .v2, cpuPercent: 50, sampledAt: now.addingTimeInterval(-60))
        let onlineNode = DeviceNode(id: "d1", siteID: "s1", name: "Node", kind: .computer, reachability: .online, lastSeen: now)

        #expect(DeviceCardView.shouldDisplayLiveTelemetry(freshSnap, for: onlineNode, at: now) == true)
        #expect(DeviceCardView.shouldDisplayLiveTelemetry(staleSnap, for: onlineNode, at: now) == false)
        #expect(DeviceCardView.shouldDisplayLiveTelemetry(freshSnap, for: offlineNode, at: now) == false)
    }

    @Test func extractHTMLTitleHandlesUnicodeCaseExpansionSafely() {
        let tricky = "İ<title>Hello World</title>"
        #expect(DeepLANProbe.extractHTMLTitle(from: tricky) == "Hello World")
        #expect(DeepLANProbe.extractHTMLTitle(from: "<TITLE>Opening...</TITLE>") == nil)
        #expect(DeepLANProbe.extractHTMLTitle(from: "no title here") == nil)
    }
}
