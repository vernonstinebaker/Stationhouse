import Foundation
import Testing
@testable import StationhouseKit

@Suite("Phase 8 — Opt-in authenticated smart-device controls")
struct Phase8ControlSecurityTests {
    private let t0 = ISO8601DateFormatter().date(from: "2026-12-29T05:00:00Z")!

    @Test func controls_disabled_by_default_for_all_devices() {
        let device = DeviceNode(id: "lamp-1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: .described(actions: [.toggle]))
        #expect(device.control.isEnabled == false)
        #expect(device.canOffer(.toggle) == false)
    }

    @Test func control_request_rejected_without_authentication() async {
        let executor = AuthenticatedControlExecutor()
        let device = DeviceNode(id: "lamp-1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: ControlCapability.described(actions: [.toggle]).optedIn())
        await #expect(throws: ControlError.rejected(.missingAuthentication)) {
            _ = try await executor.executeDryRun(request: ControlRequest(deviceID: "lamp-1", action: .toggle, requestedAt: t0), on: device, auth: nil)
        }
    }

    @Test func control_request_rejected_for_device_without_capability() async {
        let executor = AuthenticatedControlExecutor()
        let device = DeviceNode(id: "mac-1", siteID: "s1", name: "Mac mini", kind: .computer, capabilities: [.readOnlyTelemetry])
        let auth = ControlAuthContext(subject: "owner", authenticatedAt: t0)
        await #expect(throws: ControlError.rejected(.missingCapability)) {
            _ = try await executor.executeDryRun(request: ControlRequest(deviceID: "mac-1", action: .powerOff, requestedAt: t0), on: device, auth: auth)
        }
    }

    @Test func control_request_rejected_for_unsupported_action() async {
        let executor = AuthenticatedControlExecutor()
        let device = DeviceNode(id: "lamp-1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: ControlCapability.described(actions: [.toggle]).optedIn())
        let auth = ControlAuthContext(subject: "owner", authenticatedAt: t0)
        await #expect(throws: ControlError.rejected(.unsupportedAction)) {
            _ = try await executor.executeDryRun(request: ControlRequest(deviceID: "lamp-1", action: .powerOn, requestedAt: t0), on: device, auth: auth)
        }
    }

    @Test func every_control_attempt_is_audited() async {
        let executor = AuthenticatedControlExecutor()
        let device = DeviceNode(id: "lamp-1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: ControlCapability.described(actions: [.toggle]).optedIn())
        let auth = ControlAuthContext(subject: "owner", authenticatedAt: t0)
        _ = try? await executor.executeDryRun(request: ControlRequest(deviceID: "lamp-1", action: .toggle, requestedAt: t0), on: device, auth: nil)
        _ = try? await executor.executeDryRun(request: ControlRequest(deviceID: "lamp-1", action: .toggle, requestedAt: t0), on: device, auth: auth)

        let log = await executor.auditLog
        #expect(log.count == 2)
        #expect(log[0].outcome == .rejected)
        #expect(log[1].outcome == .dryRunExecuted)
    }

    @Test func dry_run_executor_records_without_sending() async throws {
        let executor = AuthenticatedControlExecutor()
        let device = DeviceNode(id: "lamp-1", siteID: "s1", name: "Lamp", kind: .light, capabilities: [.controllable], control: ControlCapability.described(actions: [.toggle]).optedIn())
        let auth = ControlAuthContext(subject: "owner", authenticatedAt: t0)
        let entry = try await executor.executeDryRun(request: ControlRequest(deviceID: "lamp-1", action: .toggle, requestedAt: t0), on: device, auth: auth)
        #expect(entry.outcome == .dryRunExecuted)
        #expect(entry.subject == "owner")
    }

    @Test func read_only_endpoints_cannot_reach_control_executor() {
        let api = CollectorAPI(snapshotProvider: { SiteSnapshot(siteID: "s1", capturedAt: t0, devices: []) })
        #expect(api.handle(method: "POST", path: "/control").statusCode == 405)
        #expect(api.handle(method: "GET", path: "/control").statusCode == 404)
    }
}
