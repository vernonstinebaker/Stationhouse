import Foundation
import Testing
@testable import StationhouseKit
@testable import StationhouseUI

private actor MockCollectorHTTP: HTTPFetching {
    var shouldFail: Bool
    var snapshotData: Data

    init(shouldFail: Bool = false, snapshotData: Data) {
        self.shouldFail = shouldFail
        self.snapshotData = snapshotData
    }

    func setShouldFail(_ fail: Bool) {
        self.shouldFail = fail
    }

    func fetch(_ request: URLRequest) async throws -> HTTPResponse {
        if shouldFail { throw URLError(.timedOut) }
        return HTTPResponse(statusCode: 200, body: snapshotData)
    }
}

@MainActor
@Suite("Audit P2 — Multi-site collector polling, IP cache invalidation & reordering")
struct AuditP2UITests {
    @Test func collectorPollingPopulatesRemoteSiteAndPreservesLastKnownOnFailure() async throws {
        let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!
        let remoteDevice = DeviceNode(
            id: "nas-remote",
            siteID: "site-apt-b",
            name: "Cabin NAS",
            kind: .nas,
            autoCategory: DeviceCategory.computers.id,
            reachability: .online,
            lastSeen: t0,
            isTrackWhenOffline: true
        )
        let snap = SiteSnapshot(siteID: "site-apt-b", capturedAt: t0, devices: [remoteDevice])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snap)

        let mock = MockCollectorHTTP(shouldFail: false, snapshotData: data)
        let vm = StationhouseViewModel(collectorHTTP: mock, loadDemoFixtures: false, now: t0)
        vm.sites.append(Site(
            id: "site-apt-b",
            name: "Cabin",
            kind: .home,
            connectivity: .dormant,
            collectorEndpoint: URL(string: "http://collector-b.example:7840"),
            sortOrder: 2
        ))

        await vm.pollConfiguredCollectors(at: t0)
        #expect(vm.devices.contains(where: { $0.id == "site-apt-b::nas-remote" }))
        #expect(vm.sites.first(where: { $0.id == "site-apt-b" })?.connectivity == .online)

        // Simulate failure after backoff window — device must stay visible!
        await mock.setShouldFail(true)
        await vm.pollConfiguredCollectors(at: t0.addingTimeInterval(60))
        #expect(vm.devices.contains(where: { $0.id == "site-apt-b::nas-remote" }))
        #expect(vm.sites.first(where: { $0.id == "site-apt-b" })?.connectivity == .offline)
    }

    @Test func scannedPortsInvalidateWhenPrimaryIPChanges() {
        let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!
        let vm = StationhouseViewModel(loadDemoFixtures: false, now: t0)
        let obs1 = DiscoveryObservation(
            stableID: "arp-aa:bb:cc:dd:ee:11",
            siteID: "site-local",
            name: "lab-box",
            ipAddresses: ["192.0.2.10"],
            macAddresses: ["aa:bb:cc:dd:ee:11"],
            kind: .server,
            reachability: .online,
            lastSeen: t0,
            source: "arp"
        )
        vm.applyDiscoveryCycle(observations: [obs1], at: t0)
        let id = "mac-aabbccddee11"
        vm.scannedPortsByDeviceID[id] = [ScannedPort(port: 22, serviceName: "SSH")]

        var obs2 = obs1
        obs2.ipAddresses = ["192.0.2.99"]
        vm.applyDiscoveryCycle(observations: [obs2], at: t0.addingTimeInterval(10))
        #expect(vm.scannedPortsByDeviceID[id] == nil)
    }

    @Test func siteAndCategoryReorderingWork() {
        let vm = StationhouseViewModel(loadDemoFixtures: true)
        let firstSiteID = vm.sites.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }[0].id
        vm.moveSite(id: firstSiteID, offset: 1)
        let newOrder = vm.sites.sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }.map(\.id)
        #expect(newOrder[1] == firstSiteID)

        let firstCatID = vm.classifier.sortedCategories[0].id
        vm.moveCategory(id: firstCatID, offset: 1)
        #expect(vm.classifier.sortedCategories[1].id == firstCatID)
    }

    @Test func byteCountFormattingScalesCleanly() {
        #expect(DashboardFormatting.formatByteCount(512) == "512 B")
        #expect(DashboardFormatting.formatByteCount(2048) == "2 KB")
        #expect(DashboardFormatting.formatByteCount(5_242_880) == "5.0 MB")
        #expect(DashboardFormatting.formatByteCount(2_147_483_648) == "2.0 GB")
    }
}
