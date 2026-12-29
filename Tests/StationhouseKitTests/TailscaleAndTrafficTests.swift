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

private struct UnavailableTailscaleProvider: TailscaleStatusProviding {
    func fetchStatusJSON() async throws -> Data {
        throw TailscaleError.binaryUnavailable
    }
}

@Suite("Phase 3 — Tailscale mesh & traffic sparkline collector")
struct TailscaleAndTrafficTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func tailscale_status_parses_golden_fixture() throws {
        let url = fixturesDirectory().appendingPathComponent("tailscale_status_golden.json")
        let data = try Data(contentsOf: url)
        let status = try TailscaleStatus.decode(from: data)

        #expect(status.selfPeer.hostName == "desk-mini")
        #expect(status.peers.count == 3)
        let devices = status.toDeviceNodes(siteID: "site-tailnet", sampledAt: t0)
        #expect(devices.count == 4)
        #expect(devices.allSatisfy { $0.capabilities.contains(.tailscalePeer) })
    }

    @Test func peer_path_direct_vs_relay_vs_offline() throws {
        let url = fixturesDirectory().appendingPathComponent("tailscale_status_golden.json")
        let status = try TailscaleStatus.decode(from: Data(contentsOf: url))

        let direct = try #require(status.peers.first { $0.id == "node-spark" })
        let relay = try #require(status.peers.first { $0.id == "node-vps" })
        let offline = try #require(status.peers.first { $0.id == "node-laptop" })

        #expect(status.selfPeer.path == .thisDevice)
        #expect(status.selfPeer.path.displayLabel == "This device")
        #expect(direct.path == .direct)
        #expect(direct.path.displayLabel == "Direct")
        #expect(relay.path == .derp("sin"))
        #expect(relay.path.displayLabel == "DERP · SIN")
        #expect(offline.path == .offline)
        #expect(offline.path.displayLabel == "Offline")
    }

    @Test func peer_path_classifies_idle_and_peer_relay_hosts() throws {
        let json = """
        {
          "Version": "1.106.0",
          "Self": {
            "ID": "self-1",
            "HostName": "desk-mini",
            "OS": "macOS",
            "Online": true,
            "Active": false,
            "Relay": "nue",
            "TailscaleIPs": ["198.51.100.1"]
          },
          "Peer": {
            "p1": {
              "ID": "node-relay",
              "HostName": "relay-node",
              "OS": "linux",
              "Online": true,
              "Active": true,
              "CurAddr": "198.51.100.12:41641",
              "TailscaleIPs": ["198.51.100.12"]
            },
            "p2": {
              "ID": "node-via-peer",
              "HostName": "mobile-peer",
              "OS": "iOS",
              "Online": true,
              "Active": true,
              "CurAddr": "",
              "Relay": "hkg",
              "PeerRelay": "198.51.100.12:41641:vni:12345",
              "TailscaleIPs": ["198.51.100.20"]
            },
            "p3": {
              "ID": "node-via-unknown",
              "HostName": "remote-peer",
              "OS": "linux",
              "Online": true,
              "Active": true,
              "CurAddr": "",
              "PeerRelay": "[2001:db8::42]:41641:vni:99",
              "TailscaleIPs": ["198.51.100.21"]
            },
            "p4": {
              "ID": "node-idle",
              "HostName": "idle-phone",
              "OS": "iOS",
              "Online": true,
              "Active": false,
              "CurAddr": "",
              "Relay": "hkg",
              "TailscaleIPs": ["198.51.100.22"]
            }
          }
        }
        """
        let status = try TailscaleStatus.decode(from: Data(json.utf8))
        #expect(status.selfPeer.path == .thisDevice)
        #expect(status.selfPeer.path.displayLabel == "This device")

        let viaPeer = try #require(status.peers.first { $0.id == "node-via-peer" })
        #expect(viaPeer.path == .peerRelay("relay-node"))
        #expect(viaPeer.path.displayLabel == "Peer relay · relay-node")

        let viaUnknown = try #require(status.peers.first { $0.id == "node-via-unknown" })
        #expect(viaUnknown.path == .peerRelay("2001:db8::42"))
        #expect(viaUnknown.path.displayLabel == "Peer relay · 2001:db8::42")

        let idle = try #require(status.peers.first { $0.id == "node-idle" })
        #expect(idle.path == .idle)
        #expect(idle.path.displayLabel == "Idle")
    }

    @Test func tailscalePeerCodableRoundTripAndEdgeCases() throws {
        let peer = TailscalePeer(
            id: "rt-1",
            hostName: "relay-box",
            os: "linux",
            isOnline: true,
            isActive: true,
            peerRelay: "198.51.100.8:41641:vni:42",
            peerRelayHost: "hub-node",
            isSelf: false,
            tailscaleIPs: ["198.51.100.8"],
            rxBytes: 100,
            txBytes: 50
        )
        let decoded = try JSONDecoder().decode(TailscalePeer.self, from: JSONEncoder().encode(peer))
        #expect(decoded == peer)
        #expect(decoded.path == .peerRelay("hub-node"))
        #expect(TailscalePeer.extractHost(fromPeerRelay: "   ") == nil)
        #expect(TailscalePeer.extractHost(fromPeerRelay: "[unterminated") == nil)
        #expect(TailscalePeer.extractHost(fromPeerRelay: "198.51.100.9:41641") == "198.51.100.9")
        #expect(TailscalePeer.extractHost(fromPeerRelay: "relay-host.example") == "relay-host.example")
        #expect(TailscalePeerPath.derp(" ").displayLabel == "DERP")
    }

    @Test func exit_node_flag_detected() throws {
        let url = fixturesDirectory().appendingPathComponent("tailscale_status_golden.json")
        let status = try TailscaleStatus.decode(from: Data(contentsOf: url))

        let vps = try #require(status.peers.first { $0.id == "node-vps" })
        let spark = try #require(status.peers.first { $0.id == "node-spark" })
        let laptop = try #require(status.peers.first { $0.id == "node-laptop" })

        #expect(vps.isExitNode == true)
        #expect(vps.isExitNodeOption == true)
        #expect(spark.isExitNode == false)
        #expect(spark.isExitNodeOption == true)
        #expect(laptop.isExitNode == false)
    }

    @Test func traffic_delta_between_samples_computes_rate() {
        var sampler = TrafficSampler()
        let first = sampler.record(peerID: "node-spark", rxBytes: 1_000, txBytes: 500, at: t0)
        #expect(first == nil)

        let second = sampler.record(peerID: "node-spark", rxBytes: 11_000, txBytes: 2_500, at: t0.addingTimeInterval(10))
        #expect(second?.rxBytesPerSecond == 1_000)
        #expect(second?.txBytesPerSecond == 200)
    }

    @Test func traffic_counter_reset_does_not_produce_negative_rate() {
        var sampler = TrafficSampler()
        _ = sampler.record(peerID: "node-spark", rxBytes: 50_000, txBytes: 20_000, at: t0)
        let afterReset = sampler.record(peerID: "node-spark", rxBytes: 1_000, txBytes: 500, at: t0.addingTimeInterval(10))
        #expect(afterReset?.rxBytesPerSecond == 0)
        #expect(afterReset?.txBytesPerSecond == 0)
    }

    @Test func ring_buffer_keeps_rolling_90_minutes_at_10s() {
        let capacity = 540 // 90 min * 60 s / 10 s
        var buffer = RingBuffer<Int>(capacity: capacity)
        for i in 0..<600 {
            buffer.append(i)
        }
        #expect(buffer.count == capacity)
        #expect(buffer.elements.first == 60)
        #expect(buffer.elements.last == 599)
    }

    @Test func missing_tailscale_binary_reports_unavailable() async {
        let service = TailscaleService(provider: UnavailableTailscaleProvider())
        let state = await service.poll()
        if case .unavailable = state {
            #expect(true)
        } else {
            Issue.record("Expected .unavailable, got \(state)")
        }
    }
}
