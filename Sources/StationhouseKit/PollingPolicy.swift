import Foundation

/// Runtime visibility and power state used to choose polling cadence.
public struct PollingContext: Sendable, Equatable {
    public var isAppActive: Bool
    public var isOnBattery: Bool
    public var isLowPowerMode: Bool

    public init(isAppActive: Bool, isOnBattery: Bool, isLowPowerMode: Bool) {
        self.isAppActive = isAppActive
        self.isOnBattery = isOnBattery
        self.isLowPowerMode = isLowPowerMode
    }
}

/// Intervals and pause flag for two-cadence live polling.
public struct PollingCadence: Sendable, Equatable {
    public var fastPollInterval: TimeInterval
    public var lanDiscoveryInterval: TimeInterval
    public var shouldPausePolling: Bool

    public init(
        fastPollInterval: TimeInterval,
        lanDiscoveryInterval: TimeInterval,
        shouldPausePolling: Bool
    ) {
        self.fastPollInterval = fastPollInterval
        self.lanDiscoveryInterval = lanDiscoveryInterval
        self.shouldPausePolling = shouldPausePolling
    }
}

/// Adaptive polling policy balancing responsiveness with battery and LAN churn.
public enum PollingPolicy {
    public static func cadence(for context: PollingContext) -> PollingCadence {
        let powerConstrained = context.isOnBattery || context.isLowPowerMode
        switch (context.isAppActive, powerConstrained) {
        case (true, false):
            return PollingCadence(fastPollInterval: 10, lanDiscoveryInterval: 60, shouldPausePolling: false)
        case (true, true):
            return PollingCadence(fastPollInterval: 15, lanDiscoveryInterval: 60, shouldPausePolling: false)
        case (false, false):
            return PollingCadence(fastPollInterval: 30, lanDiscoveryInterval: 180, shouldPausePolling: false)
        case (false, true):
            return PollingCadence(fastPollInterval: 60, lanDiscoveryInterval: 300, shouldPausePolling: true)
        }
    }

    public static func shouldRunLANDiscovery(
        lastRun: Date?,
        now: Date,
        interval: TimeInterval,
        force: Bool = false
    ) -> Bool {
        if force { return true }
        guard let lastRun else { return true }
        return now.timeIntervalSince(lastRun) >= interval
    }
}
