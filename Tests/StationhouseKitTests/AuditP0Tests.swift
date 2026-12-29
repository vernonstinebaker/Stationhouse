import Foundation
import Testing
@testable import StationhouseKit

@Suite("Audit P0 — Retention, canonical identity, persistence & multi-site safety")
struct AuditP0Tests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func tracked_offline_device_survives_empty_discovery_cycle() {
        let trackedOnline = DeviceNode(
            id: "mac-aabbccddeeff",
            siteID: "site-local",
            name: "Kitchen Fridge",
            kind: .appliance,
            autoCategory: DeviceCategory.home.id,
            reachability: .online,
            lastSeen: t0,
            isTrackWhenOffline: true
        )
        let ephemeral = DeviceNode(
            id: "arp-temp",
            siteID: "site-local",
            name: "Guest Phone",
            kind: .phone,
            reachability: .online,
            lastSeen: t0,
            isTrackWhenOffline: false
        )

        // Within sleep grace window (120s <= 300s) -> transitions to .sleeping
        let afterShort = DeviceReconciler.reconcile(
            previous: [trackedOnline, ephemeral],
            incoming: [],
            at: t0.addingTimeInterval(120),
            sleepGraceSeconds: 300
        )
        #expect(afterShort.count == 1)
        #expect(afterShort[0].id == "mac-aabbccddeeff")
        #expect(afterShort[0].reachability == .sleeping)
        #expect(afterShort[0].lastSeen == t0)

        // Past sleep grace window (600s > 300s) -> transitions to .offline, preserves lastSeen
        let afterLong = DeviceReconciler.reconcile(
            previous: afterShort,
            incoming: [],
            at: t0.addingTimeInterval(600),
            sleepGraceSeconds: 300
        )
        #expect(afterLong.count == 1)
        #expect(afterLong[0].reachability == .offline)
        #expect(afterLong[0].lastSeen == t0)
    }

    @Test func manual_override_survives_when_primary_observation_changes() throws {
        var classifier = DeviceClassifier()
        // Initial cycle: only ARP is present
        let arpObs = DiscoveryObservation(
            stableID: "arp-aa:bb:cc:dd:ee:01",
            siteID: "site-local",
            name: "media-box",
            hostnames: ["media-box.local"],
            ipAddresses: ["192.0.2.50"],
            macAddresses: ["aa:bb:cc:dd:ee:01"],
            kind: .computer,
            reachability: .online,
            lastSeen: t0,
            source: "arp"
        )
        let first = DeviceDeduplicator.mergeWithMetadata(observations: [arpObs], classifier: classifier)
        #expect(first.nodes.count == 1)
        let canonicalID = first.nodes[0].id
        #expect(canonicalID == "mac-aabbccddee01")

        try classifier.setManualOverride(deviceID: canonicalID, categoryID: DeviceCategory.media.id)

        // Second cycle: Tailscale joins as higher-priority source + Bonjour joins
        let tsObs = DiscoveryObservation(
            stableID: "ts-media-box",
            siteID: "site-tailnet",
            name: "media-box",
            hostnames: ["media-box.example.ts.net"],
            ipAddresses: ["198.51.100.50"],
            kind: .computer,
            reachability: .online,
            lastSeen: t0.addingTimeInterval(10),
            capabilities: [.tailscalePeer],
            source: "tailscale"
        )
        let second = DeviceDeduplicator.mergeWithMetadata(
            observations: [arpObs, tsObs],
            classifier: classifier,
            existingAliases: first.updatedAliases
        )
        #expect(second.nodes.count == 1)
        #expect(second.nodes[0].id == canonicalID)
        #expect(second.nodes[0].effectiveCategory == DeviceCategory.media.id)
        #expect(second.nodes[0].categorySource == .manual)

        // Third cycle: ARP drops out, only Tailscale remains — alias still pins canonical ID & override!
        let third = DeviceDeduplicator.mergeWithMetadata(
            observations: [tsObs],
            classifier: classifier,
            existingAliases: second.updatedAliases
        )
        #expect(third.nodes.count == 1)
        #expect(third.nodes[0].id == canonicalID)
        #expect(third.nodes[0].effectiveCategory == DeviceCategory.media.id)
        #expect(third.nodes[0].categorySource == .manual)
    }

    @Test func control_opt_in_survives_refresh_merge() {
        let obs = DiscoveryObservation(
            stableID: "mdns-lamp-1",
            siteID: "site-local",
            name: "Reading Lamp",
            macAddresses: ["aa:bb:cc:dd:ee:02"],
            kind: .light,
            reachability: .online,
            source: "mdns"
        )
        let optedIn = ControlCapability.described(actions: [.toggle, .powerOn, .powerOff]).optedIn()
        let result = DeviceDeduplicator.mergeWithMetadata(
            observations: [obs],
            controlOptIns: ["mac-aabbccddee02": optedIn]
        )
        #expect(result.nodes.count == 1)
        #expect(result.nodes[0].control.isEnabled == true)
        #expect(result.nodes[0].capabilities.contains(.controllable))
    }

    @Test func corrupt_store_is_preserved_and_reported_not_overwritten() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sh-corrupt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let storeURL = dir.appendingPathComponent("store.json")
        let corruptPayload = Data("{not valid json!!!".utf8)
        try corruptPayload.write(to: storeURL)

        let disk = DiskStoreFile(url: storeURL)
        do {
            _ = try disk.load()
            Issue.record("Expected StoreLoadError.corruptFile")
        } catch let error as StoreLoadError {
            guard case .corruptFile(let backupURL, _) = error else {
                Issue.record("Unexpected StoreLoadError: \(error)")
                return
            }
            let backup = try #require(backupURL)
            #expect(FileManager.default.fileExists(atPath: backup.path))
            #expect(try Data(contentsOf: backup) == corruptPayload)
            #expect(!FileManager.default.fileExists(atPath: storeURL.path))
        }
    }

    @Test func editing_site_preserves_lastSeen_and_rejects_invalid_url() {
        let site = Site(
            id: "site-1",
            name: "Primary Home",
            kind: .home,
            connectivity: .online,
            lastSeen: t0,
            collectorEndpoint: URL(string: "http://collector.example:7840"),
            sortOrder: 0
        )
        var draft = SiteEditorDraft.forEdit(site)
        draft.name = "Updated Home"
        let updated = draft.makeSite(sortOrder: site.sortOrder, preservingLastSeen: site.lastSeen)
        #expect(updated.lastSeen == t0)
        #expect(updated.name == "Updated Home")

        draft.collectorURLText = "ftp://not-http.example"
        #expect((try? draft.validateCollectorURL().get()) == nil)

        draft.collectorURLText = "not a url ://"
        #expect((try? draft.validateCollectorURL().get()) == nil)

        draft.collectorURLText = "https://collector.example:7840"
        let valid = try? draft.validateCollectorURL().get()
        #expect(valid == URL(string: "https://collector.example:7840"))

        draft.collectorURLText = "   "
        let empty = try? draft.validateCollectorURL().get()
        #expect(empty == .some(nil))
    }

    @Test func statV2TemperatureDoesNotTrapOnHugeValues() {
        let parser = StatV2Parser()
        #expect(throws: StatV2ParseError.outOfRange(field: "temp_c")) {
            _ = try parser.parse("stat 10 20 100 200 3000000000 10 - node - -", sampledAt: t0)
        }
        #expect(throws: StatV2ParseError.outOfRange(field: "temp_c")) {
            _ = try parser.parse("stat 10 20 100 200 -4000000000 10 - node - -", sampledAt: t0)
        }
    }

    @Test func same_ip_in_different_sites_do_not_merge() {
        let homeA = DiscoveryObservation(
            stableID: "arp-a",
            siteID: "site-home-a",
            name: "NAS",
            hostnames: ["nas.local"],
            ipAddresses: ["192.0.2.20"],
            macAddresses: ["aa:bb:cc:00:00:01"],
            kind: .nas,
            reachability: .online,
            source: "arp"
        )
        let homeB = DiscoveryObservation(
            stableID: "arp-b",
            siteID: "site-home-b",
            name: "NAS",
            hostnames: ["nas.local"],
            ipAddresses: ["192.0.2.20"],
            macAddresses: ["aa:bb:cc:00:00:01"],
            kind: .nas,
            reachability: .online,
            source: "arp"
        )
        let merged = DeviceDeduplicator.merge(observations: [homeA, homeB])
        #expect(merged.count == 2)
    }

    @Test func aggregator_preserves_snapshot_auto_category() {
        let dev = DeviceNode(
            id: "dev-1",
            siteID: "site-remote",
            name: "Mystery Hub",
            kind: .unknown,
            autoCategory: DeviceCategory.home.id,
            reachability: .online
        )
        let snap = SiteSnapshot(siteID: "site-remote", capturedAt: t0, devices: [dev])
        let merged = MultiSiteAggregator.mergeSnapshots([snap], classifier: DeviceClassifier())
        #expect(merged.count == 1)
        #expect(merged[0].autoCategory == DeviceCategory.home.id)
        #expect(merged[0].effectiveCategory == DeviceCategory.home.id)
    }

    @Test func collectorAPIBearerAuthProtectsSnapshotAndHistoryButAllowsHealth() {
        let api = CollectorAPI(
            snapshotProvider: { SiteSnapshot(siteID: "s1", capturedAt: t0, devices: []) },
            historyProvider: { [] },
            bearerToken: "synthetic-test-token"
        )
        #expect(api.handle(method: "GET", path: "/health").statusCode == 200)
        #expect(api.handle(method: "GET", path: "/snapshot").statusCode == 401)
        #expect(api.handle(method: "GET", path: "/snapshot", authorizationHeader: "Bearer wrong").statusCode == 401)
        #expect(api.handle(method: "GET", path: "/snapshot", authorizationHeader: "Bearer synthetic-test-token").statusCode == 200)
        #expect(api.handle(method: "GET", path: "/history", authorizationHeader: "Bearer synthetic-test-token").statusCode == 200)
        #expect(api.handle(method: "POST", path: "/snapshot", authorizationHeader: "Bearer synthetic-test-token").statusCode == 405)
    }
}
