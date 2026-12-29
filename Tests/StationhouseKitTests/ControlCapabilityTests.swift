import Foundation
import Testing
@testable import StationhouseKit

@Suite("Read-only default capability guards")
struct ControlCapabilityTests {
    @Test func controlsAreDisabledByDefault() {
        let control = ControlCapability.readOnly
        #expect(!control.isEnabled)
        #expect(control.requiresAuthentication)
        for action in ControlAction.allCases {
            #expect(!control.allows(action))
        }
    }

    @Test func describedActionsStayDisabledUntilOptIn() {
        let described = ControlCapability.described(actions: [.powerOn, .powerOff])
        #expect(!described.allows(.powerOn))
        let enabled = described.optedIn()
        #expect(enabled.allows(.powerOn))
        #expect(enabled.allows(.powerOff))
        #expect(!enabled.allows(.toggle))
        #expect(enabled.requiresAuthentication)
        #expect(!enabled.optedOut().allows(.powerOn))
    }

    @Test func deviceWithoutControllableCapabilityNeverOffersActions() {
        let light = DeviceNode(id: "light-1", siteID: "site-primary", name: "Hall Light", kind: .light, control: ControlCapability.described(actions: [.powerOn]).optedIn())
        #expect(!light.canOffer(.powerOn))
        let controllable = DeviceNode(id: "light-2", siteID: "site-primary", name: "Desk Light", kind: .light, capabilities: [.controllable], control: ControlCapability.described(actions: [.powerOn]).optedIn())
        #expect(controllable.canOffer(.powerOn))
        let defaultDevice = DeviceNode(id: "mac", siteID: "site-primary", name: "Desktop Mac")
        #expect(!defaultDevice.canOffer(.powerOn))
    }

    @Test func decodedControlsAlwaysRequireAuthentication() throws {
        let json = #"{"isEnabled":true,"requiresAuthentication":false,"supportedActions":["powerOn"]}"#
        let decoded = try JSONDecoder().decode(ControlCapability.self, from: Data(json.utf8))
        #expect(decoded.requiresAuthentication)
        #expect(decoded.allows(.powerOn))
    }
}
