import Foundation
import Testing
@testable import StationhouseKit

@Suite("Hierarchical drill-down")
struct DeviceTreeTests {
    static func tree() -> DeviceTree {
        DeviceTree(nodes: [
            DeviceNode(id: "gw-bt", siteID: "site-primary", name: "Bluetooth Controller", kind: .bluetoothController, autoCategory: "home", reachability: .online),
            DeviceNode(id: "sensor-1", siteID: "site-primary", parentID: "gw-bt", name: "Door Sensor", kind: .sensor, autoCategory: "home", reachability: .online),
            DeviceNode(id: "light-1", siteID: "site-primary", parentID: "gw-bt", name: "Hall Light", kind: .light, autoCategory: "home", reachability: .sleeping, isTrackWhenOffline: true),
            DeviceNode(id: "sensor-1a", siteID: "site-primary", parentID: "sensor-1", name: "Sensor Battery", kind: .sensor, autoCategory: "home", reachability: .online),
            DeviceNode(id: "mac-1", siteID: "site-primary", name: "Desktop Mac", kind: .computer, reachability: .online),
            DeviceNode(id: "orphan-1", siteID: "site-primary", parentID: "missing-parent", name: "Orphan", reachability: .online)
        ])
    }

    @Test func gatewayChildrenAreListedForDrillDown() {
        let tree = Self.tree()
        #expect(Set(tree.children(of: "gw-bt").map(\.id)) == ["sensor-1", "light-1"])
        #expect(Set(tree.roots.map(\.id)) == ["gw-bt", "mac-1", "orphan-1"])
    }

    @Test func descendantsIncludeNestedLevels() {
        let tree = Self.tree()
        #expect(tree.descendants(of: "gw-bt").map(\.id) == ["sensor-1", "light-1", "sensor-1a"])
        #expect(tree.depth(of: "gw-bt") == 0)
        #expect(tree.depth(of: "sensor-1") == 1)
        #expect(tree.depth(of: "sensor-1a") == 2)
    }

    @Test func cyclesDoNotLoopForever() {
        let tree = DeviceTree(nodes: [
            DeviceNode(id: "a", siteID: "s", parentID: "b", name: "A"),
            DeviceNode(id: "b", siteID: "s", parentID: "a", name: "B")
        ])
        #expect(tree.descendants(of: "a").map(\.id) == ["b"])
        #expect(tree.depth(of: "a") <= 2)
    }
}
