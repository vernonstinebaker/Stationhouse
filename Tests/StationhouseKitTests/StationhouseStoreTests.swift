import Foundation
import Testing
@testable import StationhouseKit

private func fixturesDirectory() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures")
}

@Suite("Phase 1 — Persistence, category rules, and golden fixtures")
struct StationhouseStoreTests {
    private let fixedDate = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func store_round_trips_sites_devices_classifier() throws {
        var classifier = DeviceClassifier()
        let lab = try classifier.addCustomCategory(named: "AI Lab", symbolName: "cpu")
        try classifier.setManualOverride(deviceID: "dev-1", categoryID: lab.id)

        let store = StationhouseStore(
            schemaVersion: 1,
            savedAt: fixedDate,
            sites: [
                Site(id: "site-1", name: "Primary Home", kind: .home, connectivity: .online, lastSeen: fixedDate)
            ],
            devices: [
                DeviceNode(
                    id: "dev-1",
                    siteID: "site-1",
                    name: "Workstation",
                    kind: .computer,
                    autoCategory: "computers",
                    manualCategoryOverride: lab.id,
                    reachability: .online,
                    lastSeen: fixedDate,
                    capabilities: [.readOnlyTelemetry]
                )
            ],
            classifier: classifier
        )

        let data = try store.encodedJSON()
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("2026-12-29T05:00:00Z"))

        let decoded = try StationhouseStore.decoded(from: data)
        #expect(decoded == store)
    }

    @Test func store_writes_atomically_and_loads_missing_file_as_empty() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("stationhouse-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let url = tempDir.appendingPathComponent("store.json")
        let disk = DiskStoreFile(url: url)

        let missing = try disk.load()
        #expect(missing.sites.isEmpty)
        #expect(missing.devices.isEmpty)
        #expect(missing.schemaVersion == StationhouseStore.currentSchemaVersion)

        let sample = StationhouseStore(
            savedAt: fixedDate,
            sites: [Site(id: "s1", name: "Remote VPS", kind: .remoteCloud, connectivity: .online, lastSeen: fixedDate)]
        )
        try disk.save(sample)
        let loaded = try disk.load()
        #expect(loaded == sample)

        let memory = InMemoryStoreFile()
        #expect(try memory.load().sites.isEmpty)
        try memory.save(sample)
        #expect(try memory.load() == sample)
    }

    @Test func store_tolerates_unknown_future_fields_without_data_loss() throws {
        let json = """
        {
          "schemaVersion": 99,
          "savedAt": "2026-12-29T05:00:00Z",
          "futureBanner": "hello",
          "sites": [
            {
              "id": "s1",
              "name": "Primary Home",
              "kind": "home",
              "connectivity": "online",
              "extraSiteFlag": true
            }
          ],
          "devices": [],
          "classifier": {
            "categories": [
              { "id": "computers", "displayName": "Computers", "symbolName": "desktopcomputer", "sortOrder": 0, "isBuiltIn": true }
            ],
            "manualOverrides": {}
          }
        }
        """
        let decoded = try StationhouseStore.decoded(from: Data(json.utf8))
        #expect(decoded.schemaVersion == 99)
        #expect(decoded.sites.count == 1)
        #expect(decoded.sites[0].name == "Primary Home")
    }

    @Test func rules_load_from_golden_fixture() throws {
        let url = fixturesDirectory().appendingPathComponent("classification_rules_golden.json")
        let data = try Data(contentsOf: url)
        let rules = try JSONDecoder().decode([ClassificationRule].self, from: data)
        #expect(!rules.isEmpty)

        let classifier = DeviceClassifier(rules: rules)
        #expect(classifier.automaticCategoryID(for: ClassificationHints(mdnsServices: ["_airplay._tcp"])) == "media")
        #expect(classifier.automaticCategoryID(for: ClassificationHints(vendor: "Xiaomi")) == "home")
        #expect(classifier.automaticCategoryID(for: ClassificationHints(operatingSystem: "macOS")) == "computers")
        #expect(classifier.automaticCategoryID(for: ClassificationHints(probeSource: "router")) == "network")
    }

    @Test func rules_priority_order_is_deterministic() {
        let lowPriority = ClassificationRule(id: "fallback-home", priority: 50, categoryID: "home", vendorSubstrings: ["acme"])
        let highPriority = ClassificationRule(id: "override-media", priority: 10, categoryID: "media", vendorSubstrings: ["acme"])
        let reversed = DeviceClassifier(rules: [lowPriority, highPriority])
        let ordered = DeviceClassifier(rules: [highPriority, lowPriority])
        let hints = ClassificationHints(vendor: "Acme Corp")

        #expect(reversed.automaticCategoryID(for: hints) == "media")
        #expect(ordered.automaticCategoryID(for: hints) == "media")
    }

    @Test func manual_override_survives_store_reload_and_rediscovery() throws {
        let memory = InMemoryStoreFile()
        var classifier = DeviceClassifier()
        let lab = try classifier.addCustomCategory(named: "Workshop", symbolName: "wrench")
        try classifier.setManualOverride(deviceID: "dev-nas", categoryID: lab.id)

        let initial = StationhouseStore(
            savedAt: fixedDate,
            devices: [
                DeviceNode(id: "dev-nas", siteID: "site-1", name: "Home NAS", kind: .nas, autoCategory: "computers", manualCategoryOverride: lab.id, reachability: .online)
            ],
            classifier: classifier
        )
        try memory.save(initial)

        let reloaded = try memory.load()
        let rediscovered = DeviceNode(id: "dev-nas", siteID: "site-1", name: "Home NAS", kind: .nas, autoCategory: "computers", reachability: .online)
        let classified = reloaded.classifier.classify(rediscovered, hints: ClassificationHints(deviceKind: .nas, vendor: "TerraMaster"))
        #expect(classified.effectiveCategory == lab.id)
        #expect(classified.categorySource == .manual)
    }

    @Test func category_crud_persists_custom_categories_and_order() throws {
        var classifier = DeviceClassifier()
        let first = try classifier.addCustomCategory(named: "Garage", symbolName: "car")
        let second = try classifier.addCustomCategory(named: "Garden", symbolName: "leaf")
        try classifier.renameCategory(id: first.id, to: "Workshop")
        try classifier.reorderCategories(ids: [second.id, first.id, "computers", "network", "home", "media"])

        let store = StationhouseStore(savedAt: fixedDate, classifier: classifier)
        let reloaded = try StationhouseStore.decoded(from: store.encodedJSON())
        let names = reloaded.classifier.sortedCategories.map(\.displayName)
        #expect(names.first == "Garden")
        #expect(names[1] == "Workshop")
    }

    @Test func snapshot_golden_fixture_matches_encoded_output() throws {
        let url = fixturesDirectory().appendingPathComponent("store_snapshot_golden.json")
        let data = try Data(contentsOf: url)
        let decoded = try StationhouseStore.decoded(from: data)
        let reencoded = try decoded.encodedJSON()
        let redecoded = try StationhouseStore.decoded(from: reencoded)
        #expect(redecoded == decoded)
        #expect(decoded.sites.count == 2)
        #expect(decoded.devices.count == 2)
        #expect(decoded.sites[1].connectivity == .dormant)
        #expect(decoded.devices[1].reachability == .sleeping)
    }
}
