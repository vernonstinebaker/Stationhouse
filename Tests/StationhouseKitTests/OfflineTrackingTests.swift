import Foundation
import Testing
@testable import StationhouseKit

@Suite("Offline-tracked sleeping appliances")
struct OfflineTrackingTests {
    static let lastSeen = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func sleepingTrackedApplianceStaysVisibleWithLastSeen() {
        let fridge = DeviceNode(
            id: "appliance-fridge", siteID: "site-primary", name: "Refrigerator",
            kind: .appliance, autoCategory: "home", reachability: .sleeping,
            lastSeen: Self.lastSeen, isTrackWhenOffline: true
        )
        #expect(fridge.isVisible)
        #expect(fridge.showsLastSeenBadge)
        #expect(fridge.lastSeen == Self.lastSeen)
    }

    @Test func offlineTrackedAppliancesStayVisible() {
        for name in ["Microwave Oven", "Air Fryer"] {
            let appliance = DeviceNode(id: name, siteID: "site-primary", name: name, kind: .appliance, reachability: .offline, lastSeen: Self.lastSeen, isTrackWhenOffline: true)
            #expect(appliance.isVisible)
            #expect(appliance.showsLastSeenBadge)
        }
    }

    @Test func untrackedOfflineDeviceIsHidden() {
        let transient = DeviceNode(id: "guest-phone", siteID: "site-primary", name: "Guest Phone", reachability: .offline, isTrackWhenOffline: false)
        #expect(!transient.isVisible)
        let tree = DeviceTree(nodes: [transient, DeviceNode(id: "fryer", siteID: "site-primary", name: "Air Fryer", reachability: .sleeping, isTrackWhenOffline: true)])
        #expect(tree.visibleNodes.map(\.id) == ["fryer"])
    }

    @Test func onlineDeviceHasNoLastSeenBadge() {
        let online = DeviceNode(id: "tv", siteID: "site-primary", name: "Living Room TV", reachability: .online, isTrackWhenOffline: true)
        #expect(online.isVisible)
        #expect(!online.showsLastSeenBadge)
    }

    @Test func olderJSONWithoutNewFieldsDecodesSafely() throws {
        let json = #"{"id":"x","siteID":"site-primary","name":"Legacy"}"#
        let node = try JSONDecoder().decode(DeviceNode.self, from: Data(json.utf8))
        #expect(node.reachability == .unknown)
        #expect(!node.isTrackWhenOffline)
        #expect(node.control == .readOnly)
        #expect(node.effectiveCategory == "computers")
    }
}
