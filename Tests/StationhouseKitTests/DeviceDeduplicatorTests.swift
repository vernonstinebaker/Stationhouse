import Foundation
import Testing
@testable import StationhouseKit

@Suite("Cross-protocol device deduplication")
struct DeviceDeduplicatorTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test(arguments: [
        ("desk-mini.local.", "deskmini"),
        ("Desk Mini", "deskmini"),
        ("desk-mini.example.ts.net.", "deskmini"),
        ("desk-mini.tail1234.ts.net", "deskmini"),
        ("desk-mini.lan", "deskmini"),
        ("desk-mini.home.arpa", "deskmini"),
        ("desk-mini.home", "deskmini"),
        ("Vernon's MacBook Air", "vernonsmacbookair"),
        ("vernons-macbook-air.local", "vernonsmacbookair"),
        ("my-node.example.invalid.", "mynode")
    ])
    func canonicalHostnameNormalizesVariants(input: String, expected: String) {
        #expect(DeviceDeduplicator.canonicalHostname(input) == expected)
    }

    @Test(arguments: ["", " ", "ab", "localhost", "Router", "gateway", "device", "unknown", "LAN Host", "Local AI Server", ".local"])
    func canonicalHostnameRejectsShortOrGeneric(input: String) {
        #expect(DeviceDeduplicator.canonicalHostname(input) == nil)
    }

    @Test(arguments: [
        ("AA:BB:CC:DD:EE:FF", "aabbccddeeff"),
        ("aa-bb-cc-dd-ee-ff", "aabbccddeeff"),
        ("00:11:32:aa:bb:cc", "001132aabbcc")
    ])
    func canonicalMACNormalizesValidAddresses(input: String, expected: String) {
        #expect(DeviceDeduplicator.canonicalMAC(input) == expected)
    }

    @Test(arguments: ["", "ff:ff:ff:ff:ff:ff", "00:00:00:00:00:00", "aa:bb:cc", "zz:bb:cc:dd:ee:ff"])
    func canonicalMACRejectsInvalidAndBroadcast(input: String) {
        #expect(DeviceDeduplicator.canonicalMAC(input) == nil)
    }

    @Test(arguments: [
        ("198.51.100.12:41641", "198.51.100.12"),
        ("[2001:db8::1]:41641", "2001:db8::1"),
        ("192.0.2.5", "192.0.2.5"),
        ("2001:db8::2", "2001:db8::2")
    ])
    func canonicalIPStripsPorts(input: String, expected: String) {
        #expect(DeviceDeduplicator.canonicalIP(input) == expected)
    }

    @Test(arguments: ["", " ", "127.0.0.1", "127.0.0.1:5801", "::1", "0.0.0.0"])
    func canonicalIPRejectsLoopbackAndUnspecified(input: String) {
        #expect(DeviceDeduplicator.canonicalIP(input) == nil)
    }

    @Test func emptyObservationsReturnsEmpty() {
        #expect(DeviceDeduplicator.merge(observations: []).isEmpty)
    }

    @Test func wiredAndWifiObservationsSharingHostnameMerge() {
        let wired = DiscoveryObservation(
            stableID: "arp-11:22:33:44:55:01",
            siteID: "site-local",
            name: "studio-mac.local",
            hostnames: ["studio-mac.local"],
            ipAddresses: ["192.0.2.10"],
            macAddresses: ["11:22:33:44:55:01"],
            kind: .computer,
            reachability: .online,
            lastSeen: t0,
            source: "arp"
        )
        let wifi = DiscoveryObservation(
            stableID: "arp-11:22:33:44:55:02",
            siteID: "site-local",
            name: "Studio Mac",
            hostnames: ["studio-mac.lan"],
            ipAddresses: ["192.0.2.11"],
            macAddresses: ["11:22:33:44:55:02"],
            kind: .computer,
            reachability: .online,
            lastSeen: t0.addingTimeInterval(5),
            source: "arp"
        )
        let merged = DeviceDeduplicator.merge(observations: [wired, wifi])
        #expect(merged.count == 1)
        #expect(merged[0].lastSeen == t0.addingTimeInterval(5))
    }

    @Test func tailscaleARPBonjourLocalAIMergeIntoSingleDevice() {
        let ts = DiscoveryObservation(
            stableID: "ts-node-self",
            siteID: "site-tailnet",
            name: "desk-mini",
            hostnames: ["desk-mini", "desk-mini.example.ts.net."],
            ipAddresses: ["198.51.100.1"],
            hardware: "macOS · Direct",
            operatingSystem: "macOS",
            kind: .computer,
            reachability: .online,
            lastSeen: t0,
            capabilities: [.tailscalePeer],
            source: "tailscale",
            isSelfHost: true
        )
        let arp = DiscoveryObservation(
            stableID: "arp-a4:83:e7:11:22:33",
            siteID: "site-local",
            name: "LAN Host .10",
            hostnames: ["desk-mini.local"],
            ipAddresses: ["192.0.2.10"],
            macAddresses: ["a4:83:e7:11:22:33"],
            vendor: "Apple",
            kind: .hub,
            reachability: .online,
            lastSeen: t0.addingTimeInterval(2),
            source: "arp"
        )
        let mdns = DiscoveryObservation(
            stableID: "mdns-desk mini",
            siteID: "site-local",
            name: "Desk Mini",
            hostnames: ["Desk Mini"],
            mdnsServices: ["_airplay._tcp"],
            kind: .appleTV,
            reachability: .online,
            lastSeen: t0.addingTimeInterval(3),
            source: "mdns"
        )
        let localAI = DiscoveryObservation(
            stableID: "local-ai-host",
            siteID: "site-local",
            name: "Local AI Server",
            kind: .server,
            reachability: .online,
            lastSeen: t0.addingTimeInterval(4),
            capabilities: [.localAI],
            source: "localai",
            isSelfHost: true
        )

        let merged = DeviceDeduplicator.merge(observations: [arp, mdns, localAI, ts])
        #expect(merged.count == 1)
        let node = merged[0]
        #expect(node.id == "ts-node-self")
        #expect(node.capabilities.contains(.tailscalePeer))
        #expect(node.capabilities.contains(.localAI))
        #expect(node.hardware?.contains("Tailscale") == true)
        #expect(node.hardware?.contains("Bonjour") == true)
        #expect(node.hardware?.contains("Local AI") == true)
        #expect(node.hardware?.contains("LAN") == true)
    }

    @Test func transitiveMergeLinksThreeObservations() {
        let a = DiscoveryObservation(stableID: "a", siteID: "s1", name: "LAN Host .20", ipAddresses: ["192.0.2.20"], source: "arp")
        let b = DiscoveryObservation(stableID: "b", siteID: "s1", name: "media-box", hostnames: ["media-box.local"], ipAddresses: ["192.0.2.20"], source: "mdns")
        let c = DiscoveryObservation(stableID: "c", siteID: "s1", name: "Media Box", hostnames: ["media-box.example.ts.net"], source: "tailscale")
        let merged = DeviceDeduplicator.merge(observations: [a, b, c])
        #expect(merged.count == 1)
        #expect(merged[0].id == "c")
        #expect(merged[0].name == "Media Box")
    }

    @Test func distinctGenericNamedDevicesDoNotFalseMerge() {
        let r1 = DiscoveryObservation(stableID: "arp-1", siteID: "s1", name: "Router", ipAddresses: ["192.0.2.1"], macAddresses: ["aa:00:00:00:00:01"], kind: .router, reachability: .online, source: "arp")
        let r2 = DiscoveryObservation(stableID: "arp-2", siteID: "s2", name: "Router", ipAddresses: ["192.0.2.2"], macAddresses: ["aa:00:00:00:00:02"], kind: .router, reachability: .online, source: "arp")
        let merged = DeviceDeduplicator.merge(observations: [r1, r2])
        #expect(merged.count == 2)
    }

    @Test func manualOverrideOnSecondaryIDSsurvivesMergeIntoPrimaryID() throws {
        var classifier = DeviceClassifier()
        try classifier.setManualOverride(deviceID: "arp-aa:bb:cc:dd:ee:01", categoryID: DeviceCategory.media.id)

        let arp = DiscoveryObservation(
            stableID: "arp-aa:bb:cc:dd:ee:01",
            siteID: "site-local",
            name: "living-box",
            hostnames: ["living-box.local"],
            ipAddresses: ["192.0.2.50"],
            macAddresses: ["aa:bb:cc:dd:ee:01"],
            kind: .computer,
            reachability: .online,
            source: "arp"
        )
        let ts = DiscoveryObservation(
            stableID: "ts-living-box",
            siteID: "site-tailnet",
            name: "living-box",
            hostnames: ["living-box.example.ts.net"],
            kind: .computer,
            reachability: .online,
            source: "tailscale"
        )
        let merged = DeviceDeduplicator.merge(observations: [arp, ts], classifier: classifier)
        #expect(merged.count == 1)
        #expect(merged[0].id == "ts-living-box")
        #expect(merged[0].effectiveCategory == DeviceCategory.media.id)
        #expect(merged[0].categorySource == .manual)
    }

    @Test func bestReachabilityAndControlCapabilityWinOnMerge() {
        let offline = DiscoveryObservation(
            stableID: "ts-lamp",
            siteID: "s1",
            name: "smart-lamp",
            hostnames: ["smart-lamp"],
            kind: .unknown,
            reachability: .offline,
            isTrackWhenOffline: false,
            source: "tailscale"
        )
        let online = DiscoveryObservation(
            stableID: "gw-lamp",
            siteID: "s1",
            parentID: "gw-1",
            name: "Smart Lamp",
            hostnames: ["smart-lamp"],
            kind: .light,
            reachability: .online,
            isTrackWhenOffline: true,
            capabilities: [.controllable],
            control: .described(actions: [.toggle]),
            source: "mdns"
        )
        let merged = DeviceDeduplicator.merge(observations: [offline, online])
        #expect(merged.count == 1)
        #expect(merged[0].reachability == .online)
        #expect(merged[0].kind == .light)
        #expect(merged[0].parentID == "gw-1")
        #expect(merged[0].isTrackWhenOffline == true)
        #expect(merged[0].control.supportedActions == [.toggle])
    }

    @Test func selfHostObservationsMergeEvenWithoutSharedHostname() {
        let tsSelf = DiscoveryObservation(stableID: "ts-self", siteID: "site-tailnet", name: "workstation", kind: .computer, reachability: .online, source: "tailscale", isSelfHost: true)
        let localAI = DiscoveryObservation(stableID: "local-ai-host", siteID: "site-local", name: "Local AI Server", kind: .server, reachability: .online, capabilities: [.localAI], source: "localai", isSelfHost: true)
        let merged = DeviceDeduplicator.merge(observations: [tsSelf, localAI])
        #expect(merged.count == 1)
        #expect(merged[0].id == "ts-self")
        #expect(merged[0].capabilities.contains(.localAI))
    }

    @Test func privateMACVendorIsIgnoredInFavorOfRealVendor() {
        let priv = DiscoveryObservation(stableID: "a1", siteID: "s1", name: "phone-one", ipAddresses: ["192.0.2.30"], vendor: "Private MAC", source: "arp")
        let real = DiscoveryObservation(stableID: "a2", siteID: "s1", name: "phone-one", ipAddresses: ["192.0.2.30"], vendor: "Apple", source: "mdns")
        let merged = DeviceDeduplicator.merge(observations: [priv, real])
        #expect(merged.count == 1)
        #expect(merged[0].hardware?.contains("Apple") == true)
        #expect(merged[0].hardware?.contains("Private MAC") == false)
    }

    @Test func tailscaleStatusDecodesTailscaleIPs() throws {
        let json = """
        {
          "Version": "1.106.0",
          "Self": {
            "ID": "self-1",
            "HostName": "desk-mini",
            "OS": "macOS",
            "Online": true,
            "TailscaleIPs": ["198.51.100.1", "2001:db8::1"]
          },
          "Peer": {}
        }
        """
        let status = try TailscaleStatus.decode(from: Data(json.utf8))
        #expect(status.selfPeer.tailscaleIPs == ["198.51.100.1", "2001:db8::1"])
    }
}
