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
        #expect(node.id == "mac-a483e7112233")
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
        #expect(merged[0].id == "mac-aabbccddee01")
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

    @Test(arguments: [
        ("1206a2005702@Living Room", "Living Room", "12:06:a2:00:57:02"),
        ("AABBCCDDEEFF@Kitchen HomePod", "Kitchen HomePod", "aa:bb:cc:dd:ee:ff"),
        ("TNAS(SMB)", "TNAS", nil),
        ("Media Box (AFP)", "Media Box", nil),
        ("Office Mac (2)", "Office Mac", nil),
        ("Desk Mini (SMB) (2)", "Desk Mini", nil),
        ("Living Room TV", "Living Room TV", nil)
    ])
    func parseBonjourInstanceNameExtractsMACAndStripsSuffixes(raw: String, expectedName: String, expectedMAC: String?) {
        let parsed = DeviceDeduplicator.parseBonjourInstanceName(raw)
        #expect(parsed.cleanName == expectedName)
        #expect(parsed.embeddedMAC == expectedMAC)
    }

    @Test func macAdvertisingAirPlayAndRAOPStaysComputerAndMacMini() {
        let ts = DiscoveryObservation(
            stableID: "ts-desk-mini",
            siteID: "site-tailnet",
            name: "desk-mini",
            hostnames: ["desk-mini", "desk-mini.example.ts.net"],
            ipAddresses: ["198.51.100.10"],
            hardware: "macOS · Direct",
            operatingSystem: "macOS",
            kind: .computer,
            reachability: .online,
            capabilities: [.tailscalePeer],
            source: "tailscale",
            isSelfHost: true
        )
        let airplay = DiscoveryObservation(
            stableID: "mdns-deskmini",
            siteID: "site-local",
            name: "desk-mini",
            hostnames: ["desk-mini"],
            mdnsServices: ["_airplay._tcp", "_raop._tcp"],
            kind: .mediaPlayer,
            reachability: .online,
            source: "mdns"
        )
        let raop = DiscoveryObservation(
            stableID: "mdns-raop-desk",
            siteID: "site-local",
            name: "aabbccddeeff@desk-mini",
            hostnames: ["desk-mini"],
            macAddresses: ["aa:bb:cc:dd:ee:ff"],
            mdnsServices: ["_raop._tcp"],
            kind: .mediaPlayer,
            reachability: .online,
            source: "mdns"
        )
        let arp = DiscoveryObservation(
            stableID: "arp-aa:bb:cc:dd:ee:ff",
            siteID: "site-local",
            name: "LAN Host .10",
            ipAddresses: ["192.0.2.10"],
            macAddresses: ["aa:bb:cc:dd:ee:ff"],
            kind: .hub,
            reachability: .online,
            source: "arp"
        )

        let merged = DeviceDeduplicator.merge(observations: [airplay, raop, arp, ts])
        #expect(merged.count == 1)
        let node = merged[0]
        #expect(node.kind == .computer)
        #expect(node.effectiveCategory == DeviceCategory.computers.id)
        #expect(node.siteID == "site-local")
        #expect(node.capabilities.contains(.tailscalePeer))
        #expect(DeviceArtworkMatcher.profile(for: node) == .macMini)
    }

    @Test func tnasAndSMBMergeIntoSingleTerraMasterNAS() {
        let ts = DiscoveryObservation(
            stableID: "ts-tnas",
            siteID: "site-tailnet",
            name: "TNAS",
            hostnames: ["TNAS"],
            kind: .nas,
            reachability: .online,
            capabilities: [.tailscalePeer],
            source: "tailscale"
        )
        let smb = DiscoveryObservation(
            stableID: "mdns-tnas",
            siteID: "site-local",
            name: "TNAS(SMB)",
            hostnames: ["TNAS(SMB)"],
            mdnsServices: ["_smb._tcp"],
            kind: .nas,
            reachability: .online,
            source: "mdns"
        )
        let merged = DeviceDeduplicator.merge(observations: [ts, smb])
        #expect(merged.count == 1)
        #expect(DeviceArtworkMatcher.profile(for: merged[0]) == .terraMasterNAS)
    }

    @Test func computerBeatsAirPlayMediaPlayerSpecificity() {
        let computer = DiscoveryObservation(stableID: "c1", siteID: "site-tailnet", name: "work-laptop", kind: .computer, reachability: .online, source: "tailscale")
        let media = DiscoveryObservation(stableID: "m1", siteID: "site-local", name: "work-laptop", mdnsServices: ["_airplay._tcp"], kind: .mediaPlayer, reachability: .online, source: "mdns")
        let merged = DeviceDeduplicator.merge(observations: [media, computer])
        #expect(merged.count == 1)
        #expect(merged[0].kind == .computer)
        #expect(merged[0].effectiveCategory == DeviceCategory.computers.id)
    }

    @Test func miioAndARPMergeByIPIntoSingleXiaomiGateway() {
        let arp = DiscoveryObservation(
            stableID: "arp-50:ec:50:11:22:33",
            siteID: "site-local",
            name: "Xiaomi / Imilab (.42)",
            ipAddresses: ["192.0.2.42"],
            macAddresses: ["50:ec:50:11:22:33"],
            vendor: "Xiaomi / Imilab",
            kind: .bluetoothController,
            reachability: .online,
            source: "arp"
        )
        let miio = DiscoveryObservation(
            stableID: "miio-0a1b2c3d",
            siteID: "site-local",
            name: "Xiaomi Hub (2c3d)",
            ipAddresses: ["192.0.2.42"],
            hardware: "192.0.2.42 · Xiaomi MiIO Hub",
            vendor: "Xiaomi",
            kind: .bluetoothController,
            reachability: .online,
            source: "miio"
        )
        let merged = DeviceDeduplicator.merge(observations: [arp, miio])
        #expect(merged.count == 1)
        let node = merged[0]
        #expect(node.id == "mac-50ec50112233")
        #expect(node.effectiveCategory == DeviceCategory.home.id)
        #expect(node.hardware?.contains("MiIO") == true)
        #expect(node.hardware?.contains("LAN") == true)
        #expect(DeviceArtworkMatcher.profile(for: node) == .xiaomiGateway)
    }

    @Test func homeVendorRulesMatchEcosystemSubstrings() {
        let classifier = DeviceClassifier()
        for vendor in ["Xiaomi / Imilab", "Lumi United", "Mijia", "Lierda IoT", "Espressif"] {
            #expect(classifier.automaticCategoryID(for: ClassificationHints(vendor: vendor)) == DeviceCategory.home.id)
        }
    }

    @Test func dualHomedLocalPrivateWiFiInterfaceMergesIntoSelfHost() {
        let selfPeer = DiscoveryObservation(
            stableID: "ts-self",
            siteID: "site-tailnet",
            name: "desk-mini",
            hostnames: ["desk-mini"],
            ipAddresses: ["198.51.100.10", "192.0.2.10", "192.0.2.36"],
            macAddresses: [],
            hardware: "macOS · This device",
            operatingSystem: "macOS",
            kind: .computer,
            reachability: .online,
            capabilities: [.tailscalePeer],
            source: "tailscale",
            isSelfHost: true
        )
        let arpEthernet = DiscoveryObservation(
            stableID: "arp-a4:83:e7:11:22:33",
            siteID: "site-local",
            name: "Apple (.10)",
            ipAddresses: ["192.0.2.10"],
            macAddresses: ["a4:83:e7:11:22:33"],
            vendor: "Apple",
            kind: .computer,
            reachability: .online,
            source: "arp",
            isSelfHost: true
        )
        let arpPrivateWiFi = DiscoveryObservation(
            stableID: "arp-5e:a7:e7:08:33:75",
            siteID: "site-local",
            name: "Private Wi-Fi (.36)",
            ipAddresses: ["192.0.2.36"],
            macAddresses: ["5e:a7:e7:08:33:75"],
            vendor: "Private Wi-Fi",
            kind: .unknown,
            reachability: .online,
            source: "arp",
            isSelfHost: true
        )
        let result = DeviceDeduplicator.mergeWithMetadata(observations: [selfPeer, arpEthernet, arpPrivateWiFi])
        #expect(result.nodes.count == 1)
        let node = result.nodes[0]
        #expect(node.name == "desk-mini")
        #expect(node.id == "mac-a483e7112233")
        #expect(result.ipAddressesByDeviceID[node.id]?.contains("192.0.2.36") == true)
        #expect(result.ipAddressesByDeviceID[node.id]?.contains("192.0.2.10") == true)
    }
}
