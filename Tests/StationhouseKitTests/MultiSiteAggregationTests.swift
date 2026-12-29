import Foundation
import Testing
@testable import StationhouseKit

@Suite("Phase 5 — Multi-site aggregation & offline-site resilience")
struct MultiSiteAggregationTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func aggregate_merges_sites_without_id_collisions() {
        let s1 = SiteSnapshot(siteID: "site-a", capturedAt: t0, devices: [
            DeviceNode(id: "router", siteID: "site-a", name: "Router A", kind: .router, reachability: .online)
        ])
        let s2 = SiteSnapshot(siteID: "site-b", capturedAt: t0, devices: [
            DeviceNode(id: "router", siteID: "site-b", name: "Router B", kind: .router, reachability: .online)
        ])
        let merged = MultiSiteAggregator.mergeSnapshots([s1, s2])
        #expect(merged.count == 2)
        #expect(Set(merged.map(\.id)).count == 2)
    }

    @Test func unreachable_site_keeps_last_known_snapshot_and_marks_offline() {
        let site = Site(id: "site-a", name: "Primary Home", kind: .home, connectivity: .online, lastSeen: t0)
        var registry = SiteRegistry(sites: [site])
        let known = SiteSnapshot(siteID: "site-a", capturedAt: t0, devices: [
            DeviceNode(id: "dev-mac", siteID: "site-a", name: "Desk Mini", kind: .computer, reachability: .online, isTrackWhenOffline: true)
        ])
        registry.recordSuccess(siteID: "site-a", snapshot: known, at: t0)
        registry.recordFailure(siteID: "site-a", at: t0.addingTimeInterval(60))

        let updatedSite = registry.site(id: "site-a")
        #expect(updatedSite?.connectivity == .offline)
        #expect(registry.lastKnownSnapshot(for: "site-a")?.devices.map(\.id) == ["dev-mac"])
    }

    @Test func dormant_site_stays_dormant_until_successful_contact() {
        let site = Site(id: "site-apt", name: "Apartment A", kind: .home, connectivity: .dormant, lastSeen: t0)
        var registry = SiteRegistry(sites: [site])
        registry.recordFailure(siteID: "site-apt", at: t0.addingTimeInterval(3600))
        #expect(registry.site(id: "site-apt")?.connectivity == .dormant)
    }

    @Test func dormant_site_resumes_automatically_when_online() {
        let site = Site(id: "site-apt", name: "Apartment A", kind: .home, connectivity: .dormant, lastSeen: t0)
        var registry = SiteRegistry(sites: [site])
        let resumeTime = t0.addingTimeInterval(86_400)
        let snap = SiteSnapshot(siteID: "site-apt", capturedAt: resumeTime, devices: [])
        registry.recordSuccess(siteID: "site-apt", snapshot: snap, at: resumeTime)

        #expect(registry.site(id: "site-apt")?.connectivity == .online)
        #expect(registry.site(id: "site-apt")?.lastSeen == resumeTime)
    }

    @Test func site_probe_backoff_limits_traffic_to_offline_sites() {
        var policy = SiteProbeBackoff(baseInterval: 30, maxInterval: 600)
        let d1 = policy.nextInterval(failures: 1)
        let d2 = policy.nextInterval(failures: 2)
        let d3 = policy.nextInterval(failures: 3)
        let dBig = policy.nextInterval(failures: 20)

        #expect(d1 == 30)
        #expect(d2 == 60)
        #expect(d3 == 120)
        #expect(dBig == 600)
        #expect(policy.shouldProbe(siteID: "s1", failures: 2, lastAttempt: t0, now: t0.addingTimeInterval(30)) == false)
        #expect(policy.shouldProbe(siteID: "s1", failures: 2, lastAttempt: t0, now: t0.addingTimeInterval(61)) == true)
    }

    @Test func direct_vps_node_without_collector_appears_under_remote_site() {
        let vpsSite = Site(id: "site-vps", name: "Remote VPS", kind: .remoteCloud, connectivity: .online, collectorEndpoint: nil)
        let vpsDevice = DeviceNode(id: "vps-01", siteID: "site-vps", name: "Cloud Node", kind: .server, reachability: .online, capabilities: [.readOnlyTelemetry, .tailscalePeer])
        let registry = SiteRegistry(sites: [vpsSite], directDevices: [vpsDevice])

        let all = registry.allDevices()
        #expect(all.count == 1)
        #expect(all[0].siteID == "site-vps")
        #expect(all[0].id == "vps-01")
    }

    @Test func manual_overrides_apply_across_sites() throws {
        var classifier = DeviceClassifier()
        let custom = try classifier.addCustomCategory(named: "Servers", symbolName: "server.rack")
        try classifier.setManualOverride(deviceID: "site-a::dev-1", categoryID: custom.id)
        try classifier.setManualOverride(deviceID: "site-b::dev-1", categoryID: custom.id)

        let s1 = SiteSnapshot(siteID: "site-a", capturedAt: t0, devices: [
            DeviceNode(id: "dev-1", siteID: "site-a", name: "Box A", kind: .computer, autoCategory: "computers", reachability: .online)
        ])
        let s2 = SiteSnapshot(siteID: "site-b", capturedAt: t0, devices: [
            DeviceNode(id: "dev-1", siteID: "site-b", name: "Box B", kind: .computer, autoCategory: "computers", reachability: .online)
        ])

        let merged = MultiSiteAggregator.mergeSnapshots([s1, s2], classifier: classifier)
        #expect(merged.allSatisfy { $0.effectiveCategory == custom.id && $0.categorySource == .manual })
    }
}
