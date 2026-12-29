import Foundation

public struct ControlAuthContext: Sendable, Equatable {
    public var subject: String
    public var authenticatedAt: Date
    public var method: String

    public init(subject: String, authenticatedAt: Date, method: String = "biometric") {
        self.subject = subject
        self.authenticatedAt = authenticatedAt
        self.method = method
    }
}

public struct ControlRequest: Sendable, Equatable {
    public var deviceID: String
    public var action: ControlAction
    public var requestedAt: Date

    public init(deviceID: String, action: ControlAction, requestedAt: Date = Date()) {
        self.deviceID = deviceID
        self.action = action
        self.requestedAt = requestedAt
    }
}

public protocol ControlAuthenticating: Sendable {
    func authenticate(reason: String, at now: Date) async -> ControlAuthContext?
}

/// Explicit dry-run stub authenticator used only by the Phase 8 dry-run seam
/// and tests. Replace with a real LocalAuthentication verifier before enabling
/// live smart-device actuation.
public struct DryRunStubAuthenticator: ControlAuthenticating, Sendable {
    public let subject: String

    public init(subject: String = "local-owner") {
        self.subject = subject
    }

    public func authenticate(reason _: String, at now: Date) async -> ControlAuthContext? {
        ControlAuthContext(subject: subject, authenticatedAt: now, method: "dry-run-stub")
    }
}

public enum ControlRejectionReason: String, Codable, Sendable, Equatable {
    case missingAuthentication
    case expiredAuthentication
    case controlsDisabled
    case missingCapability
    case unsupportedAction
}

public enum ControlOutcome: String, Codable, Sendable, Equatable {
    case dryRunExecuted
    case rejected
}

public struct ControlAuditEntry: Identifiable, Codable, Sendable, Equatable {
    public var id: String
    public var timestamp: Date
    public var deviceID: String
    public var action: ControlAction
    public var subject: String?
    public var outcome: ControlOutcome
    public var rejectionReason: ControlRejectionReason?

    public init(
        id: String = UUID().uuidString,
        timestamp: Date,
        deviceID: String,
        action: ControlAction,
        subject: String?,
        outcome: ControlOutcome,
        rejectionReason: ControlRejectionReason? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.deviceID = deviceID
        self.action = action
        self.subject = subject
        self.outcome = outcome
        self.rejectionReason = rejectionReason
    }
}

public enum ControlError: Error, Equatable, Sendable {
    case rejected(ControlRejectionReason)
}

/// Isolated, authenticated smart-device control seam.
/// Defaults to dry-run execution and audits every single attempt (accepted or rejected).
/// Read-only endpoints (`CollectorAPI`, `LocalAIProbe`, `LANProber`) hold no reference to this type.
public actor AuthenticatedControlExecutor {
    public let maxAuditEntries: Int
    public let maxAuthAge: TimeInterval
    public private(set) var auditLog: [ControlAuditEntry] = []

    public init(maxAuditEntries: Int = 500, maxAuthAge: TimeInterval = 300) {
        self.maxAuditEntries = max(1, maxAuditEntries)
        self.maxAuthAge = max(1, maxAuthAge)
    }

    public func executeDryRun(
        request: ControlRequest,
        on device: DeviceNode,
        auth: ControlAuthContext?
    ) throws -> ControlAuditEntry {
        guard let auth else {
            let entry = record(request: request, subject: nil, outcome: .rejected, reason: .missingAuthentication)
            _ = entry
            throw ControlError.rejected(.missingAuthentication)
        }
        let age = request.requestedAt.timeIntervalSince(auth.authenticatedAt)
        guard age <= maxAuthAge && age >= -5 else {
            _ = record(request: request, subject: auth.subject, outcome: .rejected, reason: .expiredAuthentication)
            throw ControlError.rejected(.expiredAuthentication)
        }
        guard device.capabilities.contains(.controllable) else {
            _ = record(request: request, subject: auth.subject, outcome: .rejected, reason: .missingCapability)
            throw ControlError.rejected(.missingCapability)
        }
        guard device.control.isEnabled else {
            _ = record(request: request, subject: auth.subject, outcome: .rejected, reason: .controlsDisabled)
            throw ControlError.rejected(.controlsDisabled)
        }
        guard device.control.allows(request.action) else {
            _ = record(request: request, subject: auth.subject, outcome: .rejected, reason: .unsupportedAction)
            throw ControlError.rejected(.unsupportedAction)
        }
        return record(request: request, subject: auth.subject, outcome: .dryRunExecuted, reason: nil)
    }

    private func record(
        request: ControlRequest,
        subject: String?,
        outcome: ControlOutcome,
        reason: ControlRejectionReason?
    ) -> ControlAuditEntry {
        let entry = ControlAuditEntry(
            timestamp: request.requestedAt,
            deviceID: request.deviceID,
            action: request.action,
            subject: subject,
            outcome: outcome,
            rejectionReason: reason
        )
        auditLog.append(entry)
        if auditLog.count > maxAuditEntries {
            auditLog.removeFirst(auditLog.count - maxAuditEntries)
        }
        return entry
    }
}
