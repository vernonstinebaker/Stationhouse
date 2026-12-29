import Foundation

/// Actions a controllable device might support in a future, opt-in phase.
public enum ControlAction: String, Codable, Sendable, CaseIterable {
    case powerOn
    case powerOff
    case toggle
}

/// Read-only-first seam for future smart-device controls.
///
/// Controls are disabled by default and always require authentication when
/// enabled. Nothing in Stationhouse performs a control action until the
/// opt-in controls phase adds an authenticated executor.
public struct ControlCapability: Codable, Sendable, Equatable, Hashable {
    public private(set) var isEnabled: Bool
    public private(set) var requiresAuthentication: Bool
    public private(set) var supportedActions: [ControlAction]

    /// The default: no controls, authentication required.
    public static let readOnly = ControlCapability(isEnabled: false, requiresAuthentication: true, supportedActions: [])

    private init(isEnabled: Bool, requiresAuthentication: Bool, supportedActions: [ControlAction]) {
        self.isEnabled = isEnabled
        self.requiresAuthentication = requiresAuthentication
        self.supportedActions = supportedActions
    }

    /// Describes actions a device could support later without enabling them.
    public static func described(actions: [ControlAction]) -> ControlCapability {
        ControlCapability(isEnabled: false, requiresAuthentication: true, supportedActions: actions)
    }

    /// Explicit user opt-in. Still requires authentication.
    public func optedIn() -> ControlCapability {
        ControlCapability(isEnabled: true, requiresAuthentication: true, supportedActions: supportedActions)
    }

    public func optedOut() -> ControlCapability {
        ControlCapability(isEnabled: false, requiresAuthentication: true, supportedActions: supportedActions)
    }

    /// Whether an action may be offered. False unless opted in and supported.
    public func allows(_ action: ControlAction) -> Bool {
        isEnabled && supportedActions.contains(action)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let enabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        let actions = try container.decodeIfPresent([ControlAction].self, forKey: .supportedActions) ?? []
        // Authentication can never be decoded as not required.
        self.init(isEnabled: enabled, requiresAuthentication: true, supportedActions: actions)
    }
}
