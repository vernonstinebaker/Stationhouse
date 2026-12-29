import Foundation
import Testing
@testable import StationhouseKit

@Suite("Automatic classification, custom categories and manual overrides")
struct DeviceClassifierTests {
    @Test func builtInCategoriesAreTheFourDefaults() {
        let classifier = DeviceClassifier()
        #expect(classifier.sortedCategories.map(\.id) == ["computers", "network", "home", "media"])
        #expect(classifier.categories.allSatisfy { $0.isBuiltIn })
    }

    @Test func automaticClassificationByKindServicesAndVendor() {
        let c = DeviceClassifier()
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .computer, operatingSystem: "macOS")) == "computers")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .nas)) == "computers")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .router)) == "network")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .hub)) == "network")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .appleTV)) == "media")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .homePod)) == "media")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .smartSpeaker)) == "media")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .bluetoothController)) == "home")
        #expect(c.automaticCategoryID(for: ClassificationHints(deviceKind: .appliance)) == "home")
        #expect(c.automaticCategoryID(for: ClassificationHints(mdnsServices: ["_airplay._tcp"])) == "media")
        #expect(c.automaticCategoryID(for: ClassificationHints(mdnsServices: ["_hap._tcp"])) == "home")
        #expect(c.automaticCategoryID(for: ClassificationHints(vendor: "Example Xiaomi")) == "home")
        #expect(c.automaticCategoryID(for: ClassificationHints(probeSource: "telemetry")) == "computers")
    }

    @Test func userCanAddCustomCategory() throws {
        var c = DeviceClassifier()
        let created = try c.addCustomCategory(named: "Smart Appliances", symbolName: "refrigerator")
        #expect(created.id == "custom-smart-appliances")
        #expect(!created.isBuiltIn)
        #expect(c.sortedCategories.last?.id == created.id)
        #expect(throws: CategoryError.duplicateID(created.id)) {
            try c.addCustomCategory(named: "smart appliances")
        }
        #expect(throws: CategoryError.emptyName) {
            try c.addCustomCategory(named: "   ")
        }
    }

    @Test func manualOverrideWinsAndSurvivesRediscovery() throws {
        var c = DeviceClassifier()
        let appliances = try c.addCustomCategory(named: "Smart Appliances")
        try c.setManualOverride(deviceID: "dev-fridge", categoryID: appliances.id)

        let hints = ClassificationHints(deviceKind: .computer)
        let node = DeviceNode(id: "dev-fridge", siteID: "site-primary", name: "Kitchen Fridge", kind: .appliance)
        let first = c.classify(node, hints: hints)
        #expect(first.autoCategory == "computers")
        #expect(first.effectiveCategory == appliances.id)
        #expect(first.categorySource == .manual)

        // Rediscovery with different hints updates the automatic category only.
        let rediscovered = c.classify(first, hints: ClassificationHints(deviceKind: .appliance))
        #expect(rediscovered.autoCategory == "home")
        #expect(rediscovered.manualCategoryOverride == appliances.id)
        #expect(rediscovered.effectiveCategory == appliances.id)

        let assignment = c.assignment(deviceID: "dev-fridge", hints: ClassificationHints(deviceKind: .appliance))
        #expect(assignment == CategoryAssignment(deviceID: "dev-fridge", categoryID: appliances.id, source: .manual))
    }

    @Test func overridesPersistThroughCodableRoundTrip() throws {
        var c = DeviceClassifier()
        let lab = try c.addCustomCategory(named: "Lab")
        try c.setManualOverride(deviceID: "dev-sbc-1", categoryID: lab.id)
        let data = try JSONEncoder().encode(c)
        let restored = try JSONDecoder().decode(DeviceClassifier.self, from: data)
        #expect(restored == c)
        #expect(restored.assignment(deviceID: "dev-sbc-1", hints: ClassificationHints(deviceKind: .singleBoardComputer)).categoryID == lab.id)
    }

    @Test func clearingOverrideReturnsToAutomatic() throws {
        var c = DeviceClassifier()
        try c.setManualOverride(deviceID: "dev-1", categoryID: "media")
        c.clearManualOverride(deviceID: "dev-1")
        let a = c.assignment(deviceID: "dev-1", hints: ClassificationHints(deviceKind: .router))
        #expect(a.source == .automatic)
        #expect(a.categoryID == "network")
    }

    @Test func unknownOverrideCategoryIsRejected() {
        var c = DeviceClassifier()
        #expect(throws: CategoryError.unknownCategory("nope")) {
            try c.setManualOverride(deviceID: "dev-1", categoryID: "nope")
        }
    }

    @Test func removingCustomCategoryFallsBackAndBuiltInsAreProtected() throws {
        var c = DeviceClassifier()
        let lab = try c.addCustomCategory(named: "Lab")
        try c.setManualOverride(deviceID: "dev-1", categoryID: lab.id)
        try c.removeCustomCategory(id: lab.id)
        #expect(c.manualOverrides["dev-1"] == nil)
        #expect(c.assignment(deviceID: "dev-1", hints: ClassificationHints(deviceKind: .server)).categoryID == "computers")
        #expect(throws: CategoryError.cannotRemoveBuiltIn("home")) {
            try c.removeCustomCategory(id: "home")
        }
    }
}
