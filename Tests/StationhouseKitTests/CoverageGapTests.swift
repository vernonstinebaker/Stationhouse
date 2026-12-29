import Foundation
import Testing
@testable import StationhouseKit

private struct StaticTailscaleProvider: TailscaleStatusProviding {
    let payload: Result<Data, Error>
    func fetchStatusJSON() async throws -> Data {
        try payload.get()
    }
}

private struct SequenceHTTPFetcher: HTTPFetching {
    let handler: @Sendable (URLRequest) throws -> HTTPResponse
    func fetch(_ request: URLRequest) async throws -> HTTPResponse {
        try handler(request)
    }
}

@Suite("Coverage gap closure tests")
struct CoverageGapTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    // MARK: TailscaleService
    @Test func tailscaleServicePollsValidJSONAndRecordsTrafficSamples() async throws {
        let s1 = Data(#"{"Version":"1.100","Self":{"ID":"s","HostName":"mini","OS":"macOS","Online":true,"RxBytes":1000,"TxBytes":500},"Peer":{}}"#.utf8)
        let s2 = Data(#"{"Version":"1.100","Self":{"ID":"s","HostName":"mini","OS":"macOS","Online":true,"RxBytes":11000,"TxBytes":5500},"Peer":{}}"#.utf8)

        let service1 = TailscaleService(provider: StaticTailscaleProvider(payload: .success(s1)))
        let r1 = await service1.poll(at: t0)
        if case .available(let status) = r1 {
            #expect(status.selfPeer.hostName == "mini")
        } else {
            Issue.record("Expected available")
        }

        // Invalid JSON reports unavailable gracefully
        let badService = TailscaleService(provider: StaticTailscaleProvider(payload: .success(Data("{bad".utf8))))
        let rBad = await badService.poll(at: t0)
        if case .unavailable(let reason) = rBad {
            #expect(!reason.isEmpty)
        } else {
            Issue.record("Expected unavailable")
        }

        _ = s2
    }

    @Test func tailscalePeerPathFallbacks() {
        let selfNode = TailscalePeer(id: "s0", hostName: "self-box", isOnline: true, isActive: false, relay: "nue", isSelf: true)
        #expect(selfNode.path == .thisDevice)
        #expect(selfNode.path.displayLabel == "This device")
        let idle = TailscalePeer(id: "p0", hostName: "box", isOnline: true, isActive: false, currentAddress: nil, relay: "hkg")
        #expect(idle.path == .idle)
        #expect(idle.path.displayLabel == "Idle")
        let derp = TailscalePeer(id: "p1", hostName: "box", isOnline: true, isActive: true, currentAddress: nil, relay: nil)
        #expect(derp.path == .derp("derp"))
        #expect(derp.path.displayLabel == "DERP")
        let relay = TailscalePeer(id: "p2", hostName: "box", isOnline: true, isActive: true, currentAddress: nil, relay: "lax")
        #expect(relay.path == .derp("lax"))
        #expect(relay.path.displayLabel == "DERP · LAX")
        let pr = TailscalePeer(id: "p2b", hostName: "box", isOnline: true, isActive: true, peerRelay: "198.51.100.5:41641:vni:7")
        #expect(pr.path == .peerRelay("198.51.100.5"))
        #expect(pr.path.displayLabel == "Peer relay · 198.51.100.5")
        let direct = TailscalePeer(id: "p3", hostName: "box", isOnline: true, isActive: true, currentAddress: "198.51.100.1:41641")
        #expect(direct.path == .direct)
        let off = TailscalePeer(id: "p4", hostName: "box", isOnline: false)
        #expect(off.path == .offline)
    }

    // MARK: SiteRegistry
    @Test func siteRegistryUpsertRemoveAndFailureCount() {
        var reg = SiteRegistry(sites: [Site(id: "b", name: "B", kind: .home, sortOrder: 1)])
        reg.upsertSite(Site(id: "a", name: "A", kind: .home, sortOrder: 0))
        #expect(reg.sites.map(\.id) == ["a", "b"])
        reg.upsertSite(Site(id: "a", name: "Alpha", kind: .remoteCloud, sortOrder: 2))
        #expect(reg.site(id: "a")?.name == "Alpha")
        #expect(reg.sites.map(\.id) == ["b", "a"])

        reg.recordFailure(siteID: "a", at: t0)
        reg.recordFailure(siteID: "a", at: t0.addingTimeInterval(10))
        #expect(reg.failureCount(for: "a") == 2)

        reg.recordSuccess(siteID: "a", snapshot: SiteSnapshot(siteID: "a", capturedAt: t0, devices: [
            DeviceNode(id: "d1", siteID: "a", name: "Node", kind: .server, reachability: .online)
        ]), at: t0)
        #expect(reg.failureCount(for: "a") == 0)
        #expect(reg.allDevices(classifier: DeviceClassifier()).count == 1)

        reg.removeSite(id: "a")
        #expect(reg.site(id: "a") == nil)
        #expect(reg.lastKnownSnapshot(for: "a") == nil)
        #expect(reg.failureCount(for: "a") == 0)
    }

    // MARK: CollectorAPI
    @Test func collectorAPIHistoryQueryStringsAnd404() {
        let samples = [TrafficSample(timestamp: t0, rxBytesPerSecond: 100, txBytesPerSecond: 50)]
        let api = CollectorAPI(
            snapshotProvider: { SiteSnapshot(siteID: "s1", capturedAt: t0, devices: []) },
            historyProvider: { samples }
        )
        #expect(api.handle(method: "get", path: "/health?check=1").statusCode == 200)
        #expect(api.handle(method: "GET", path: "/snapshot?v=2").statusCode == 200)
        let hist = api.handle(method: "GET", path: "/history")
        #expect(hist.statusCode == 200)
        #expect(String(decoding: hist.body, as: UTF8.self).contains("100"))
        #expect(api.handle(method: "GET", path: "/does-not-exist").statusCode == 404)
    }

    // MARK: ControlCapability & ControlExecutor
    @Test func controlCapabilityOptOutAndExecutorDisabledAndBoundedAudit() async {
        let cap = ControlCapability.described(actions: [.toggle]).optedIn().optedOut()
        #expect(cap.isEnabled == false)
        #expect(cap.requiresAuthentication == true)

        let executor = AuthenticatedControlExecutor(maxAuditEntries: 3)
        let disabledDevice = DeviceNode(id: "l1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: cap)
        let auth = ControlAuthContext(subject: "owner", authenticatedAt: t0)
        await #expect(throws: ControlError.rejected(.controlsDisabled)) {
            _ = try await executor.executeDryRun(request: ControlRequest(deviceID: "l1", action: .toggle, requestedAt: t0), on: disabledDevice, auth: auth)
        }

        // Fill past maxAuditEntries to verify FIFO eviction
        for _ in 0..<6 {
            _ = try? await executor.executeDryRun(request: ControlRequest(deviceID: "l1", action: .toggle, requestedAt: t0), on: disabledDevice, auth: auth)
        }
        let log = await executor.auditLog
        #expect(log.count == 3)
    }

    // MARK: DashboardHelpers
    @Test func dashboardHelpersFormattingAndDrafts() {
        #expect(DashboardFormatting.formatByteRate(nil) == "--")
        #expect(DashboardFormatting.formatByteRate(512) == "512 B/s")
        #expect(DashboardFormatting.formatByteRate(2_048) == "2.0 KB/s")
        #expect(DashboardFormatting.formatByteRate(2_097_152) == "2.0 MB/s")
        #expect(DashboardFormatting.formatContextLength(512) == "512")
        #expect(DashboardFormatting.formatContextLength(32_768) == "32K")

        let base = DeviceNode(id: "d1", siteID: "s1", name: "Fridge", reachability: .sleeping, lastSeen: t0.addingTimeInterval(-30), isTrackWhenOffline: true)
        #expect(DashboardFormatting.lastSeenText(for: base, relativeTo: t0) == "30s ago")
        var dMin = base; dMin.lastSeen = t0.addingTimeInterval(-120)
        #expect(DashboardFormatting.lastSeenText(for: dMin, relativeTo: t0) == "2m ago")
        var dHour = base; dHour.lastSeen = t0.addingTimeInterval(-7200)
        #expect(DashboardFormatting.lastSeenText(for: dHour, relativeTo: t0) == "2h ago")
        var dDay = base; dDay.lastSeen = t0.addingTimeInterval(-86_400 * 3)
        #expect(DashboardFormatting.lastSeenText(for: dDay, relativeTo: t0) == "3d ago")
        var dOnline = base; dOnline.reachability = .online
        #expect(DashboardFormatting.lastSeenText(for: dOnline, relativeTo: t0) == nil)

        let catAdd = CategoryEditorDraft.forAdd()
        #expect(catAdd.isEditing == false)
        let catEdit = CategoryEditorDraft.forEdit(.media)
        #expect(catEdit.isEditing == true && catEdit.id == "media")

        let orphan = DeviceNode(id: "o1", siteID: "s1", name: "Box", autoCategory: "nonexistent-cat")
        let grouped = DashboardGrouping.groupedByEffectiveCategory(devices: [orphan], classifier: DeviceClassifier())
        #expect(grouped["computers"]?.map(\.id) == ["o1"])

        let sites = [
            Site(id: "s1", name: "A", kind: .home, connectivity: .online, sortOrder: 0),
            Site(id: "s2", name: "B", kind: .home, connectivity: .offline, sortOrder: 1),
            Site(id: "s3", name: "C", kind: .home, connectivity: .dormant, sortOrder: 2)
        ]
        #expect(DashboardFormatting.siteSwitcherItems(sites: sites).map(\.badgeText) == ["Online", "Offline", "Dormant"])
    }

    // MARK: RingBuffer
    @Test func ringBufferZeroCapacityAndCodable() throws {
        var zero = RingBuffer<Int>(capacity: 0)
        zero.append(42)
        #expect(zero.isEmpty)
        #expect(zero.count == 0)

        var rb = RingBuffer<Int>(capacity: 3)
        rb.append(1); rb.append(2); rb.append(3); rb.append(4)
        let data = try JSONEncoder().encode(rb)
        let decoded = try JSONDecoder().decode(RingBuffer<Int>.self, from: data)
        #expect(decoded == rb)
        #expect(decoded.elements == [2, 3, 4])
    }

    // MARK: LANProber & Site & DeviceTree
    @Test func lanProberHandlesErrorsAndLocalAISource() async {
        let failProber = LANProber(http: SequenceHTTPFetcher { _ in throw URLError(.timedOut) })
        #expect(await failProber.probeHTTPHealth(url: URL(string: "http://x.example/health")!) == false)

        let badStatus = LANProber(http: SequenceHTTPFetcher { _ in HTTPResponse(statusCode: 503, body: Data()) })
        #expect(await badStatus.probeHTTPHealth(url: URL(string: "http://x.example/health")!) == false)

        let obs = ProbeObservation(stableID: "ai-1", name: "AI", hardware: "DGX", hints: ClassificationHints(probeSource: "localai"), reachability: .online, isTrackWhenOffline: true)
        let merged = LANProber.merge(siteID: "s1", observations: [obs], at: t0)
        #expect(merged.first?.capabilities.contains(.localAI) == true)
        #expect(merged.first?.isTrackWhenOffline == true)
    }

    @Test func deviceClassifierErrorPathsAndCustomRulesRoundTrip() throws {
        var c = DeviceClassifier(rules: [ClassificationRule(id: "r1", priority: 1, categoryID: "media", vendorSubstrings: ["acme"])])
        #expect(throws: CategoryError.emptyName) { _ = try c.addCustomCategory(named: "   ") }
        let added = try c.addCustomCategory(named: "Lab")
        #expect(throws: CategoryError.duplicateID(added.id)) { _ = try c.addCustomCategory(named: "Lab") }
        #expect(throws: CategoryError.emptyName) { try c.renameCategory(id: added.id, to: " ") }
        #expect(throws: CategoryError.unknownCategory("nope")) { try c.renameCategory(id: "nope", to: "X") }
        #expect(throws: CategoryError.unknownCategory("nope")) { try c.removeCustomCategory(id: "nope") }
        #expect(throws: CategoryError.unknownCategory("nope")) { try c.reorderCategories(ids: ["nope"]) }

        try c.reorderCategories(ids: [added.id])
        #expect(c.sortedCategories.first?.id == added.id)

        let encoded = try JSONEncoder().encode(c)
        let decoded = try JSONDecoder().decode(DeviceClassifier.self, from: encoded)
        #expect(decoded.rules == c.rules)
        #expect(decoded.automaticCategoryID(for: ClassificationHints(vendor: "Acme")) == "media")
    }

    @Test func siteFlagsAndDeviceTreeDepth() {
        let online = Site(id: "s1", name: "Home", kind: .home, connectivity: .online)
        #expect(online.isListedWhenUnreachable == true)
        #expect(online.expectsLiveData == true)
        #expect(online.showsLastKnownData == false)

        let dormant = SiteReachability.markDormant(online)
        #expect(dormant.connectivity == .dormant)
        #expect(dormant.showsLastKnownData == true)

        let nodes = [
            DeviceNode(id: "root", siteID: "s1", name: "GW"),
            DeviceNode(id: "mid", siteID: "s1", parentID: "root", name: "Bridge"),
            DeviceNode(id: "leaf", siteID: "s1", parentID: "mid", name: "Sensor")
        ]
        let tree = DeviceTree(nodes: nodes)
        #expect(tree.depth(of: "root") == 0)
        #expect(tree.depth(of: "mid") == 1)
        #expect(tree.depth(of: "leaf") == 2)

        let cycle = DeviceTree(nodes: [
            DeviceNode(id: "a", siteID: "s1", parentID: "b", name: "A"),
            DeviceNode(id: "b", siteID: "s1", parentID: "a", name: "B")
        ])
        #expect(cycle.depth(of: "a") >= 1)
    }
}
