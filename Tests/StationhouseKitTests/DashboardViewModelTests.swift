import Foundation
import Testing
@testable import StationhouseKit

@Suite("Phase 6 — Dashboard & Settings view-model logic")
struct DashboardViewModelTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func dashboard_view_model_groups_devices_by_effective_category() {
        var classifier = DeviceClassifier()
        try? classifier.setManualOverride(deviceID: "dev-nas", categoryID: DeviceCategory.network.id)
        let devices = [
            DeviceNode(id: "dev-mac", siteID: "s1", name: "Desk Mini", kind: .computer, autoCategory: "computers", reachability: .online),
            DeviceNode(id: "dev-nas", siteID: "s1", name: "Home NAS", kind: .nas, autoCategory: "computers", manualCategoryOverride: "network", reachability: .online),
            DeviceNode(id: "dev-atv", siteID: "s1", name: "Living Room TV", kind: .appleTV, autoCategory: "media", reachability: .online)
        ]

        let grouped = DashboardGrouping.groupedByEffectiveCategory(devices: devices, classifier: classifier)
        #expect(grouped["computers"]?.map(\.id) == ["dev-mac"])
        #expect(grouped["network"]?.map(\.id) == ["dev-nas"])
        #expect(grouped["media"]?.map(\.id) == ["dev-atv"])
    }

    @Test func category_tabs_include_custom_categories_in_sort_order() throws {
        var classifier = DeviceClassifier()
        let lab = try classifier.addCustomCategory(named: "AI Lab", symbolName: "cpu")
        try classifier.reorderCategories(ids: [lab.id, "computers", "network", "home", "media"])
        let tabs = classifier.sortedCategories
        #expect(tabs.first?.id == lab.id)
        #expect(tabs.count == 5)
    }

    @Test func site_switcher_lists_dormant_sites_with_badge() {
        let sites = [
            Site(id: "s1", name: "Primary Home", kind: .home, connectivity: .online, lastSeen: t0, sortOrder: 0),
            Site(id: "s2", name: "Apartment A", kind: .home, connectivity: .dormant, lastSeen: t0.addingTimeInterval(-86_400 * 14), sortOrder: 1)
        ]
        let items = DashboardFormatting.siteSwitcherItems(sites: sites)
        #expect(items.count == 2)
        #expect(items[1].badgeText == "Dormant")
        #expect(items[0].badgeText == "Online")
    }

    @Test func device_card_shows_last_seen_for_tracked_offline_device() {
        let fridge = DeviceNode(
            id: "dev-fridge",
            siteID: "s1",
            name: "Kitchen Fridge",
            kind: .appliance,
            autoCategory: "home",
            reachability: .sleeping,
            lastSeen: t0.addingTimeInterval(-600),
            isTrackWhenOffline: true
        )
        let badge = DashboardFormatting.lastSeenText(for: fridge, relativeTo: t0)
        #expect(badge != nil)
        #expect(badge?.contains("10m") == true)
    }

    @Test func gateway_detail_lists_children() {
        let nodes = [
            DeviceNode(id: "gw", siteID: "s1", name: "Hallway Gateway", kind: .bluetoothController, autoCategory: "home", reachability: .online),
            DeviceNode(id: "c1", siteID: "s1", parentID: "gw", name: "Temp Sensor", kind: .sensor, autoCategory: "home", reachability: .online),
            DeviceNode(id: "c2", siteID: "s1", parentID: "gw", name: "Desk Lamp", kind: .light, autoCategory: "home", reachability: .online)
        ]
        let tree = DeviceTree(nodes: nodes)
        #expect(tree.children(of: "gw").count == 2)
    }

    @Test func settings_add_edit_site_uses_same_dialog_model() {
        let addDraft = SiteEditorDraft.forAdd()
        #expect(addDraft.isEditing == false)
        #expect(addDraft.name.isEmpty)

        let existing = Site(id: "s1", name: "Primary Home", kind: .home, connectivity: .online, sortOrder: 0)
        let editDraft = SiteEditorDraft.forEdit(existing)
        #expect(editDraft.isEditing == true)
        #expect(editDraft.id == "s1")
        #expect(editDraft.name == "Primary Home")
        let built = editDraft.makeSite(sortOrder: 0)
        #expect(built.id == "s1")
    }

    @Test func settings_recategorize_sets_manual_override() throws {
        var classifier = DeviceClassifier()
        try classifier.setManualOverride(deviceID: "dev-1", categoryID: DeviceCategory.media.id)
        let node = DeviceNode(id: "dev-1", siteID: "s1", name: "Box", kind: .computer, autoCategory: "computers", reachability: .online)
        let updated = classifier.classify(node, hints: ClassificationHints(deviceKind: .computer))
        #expect(updated.effectiveCategory == DeviceCategory.media.id)
        #expect(updated.categorySource == .manual)
    }

    @Test func local_ai_panel_formats_missing_values_as_dash() {
        #expect(DashboardFormatting.formatPercent(nil) == "--")
        #expect(DashboardFormatting.formatPercent(42) == "42%")
        #expect(DashboardFormatting.formatContextLength(nil) == "--")
        #expect(DashboardFormatting.formatContextLength(32_768) == "32K")
        #expect(DashboardFormatting.formatByteRate(nil) == "--")
        #expect(DashboardFormatting.formatByteRate(2_048) == "2.0 KB/s")
    }
}
