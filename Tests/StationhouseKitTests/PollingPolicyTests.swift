import Foundation
import Testing
@testable import StationhouseKit

@Suite("PollingPolicy — Adaptive cadence & LAN discovery throttling")
struct PollingPolicyTests {
    private let baseDate = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func cadenceMatchesActiveAndHiddenPowerStates() {
        // Active + AC
        let activeAC = PollingPolicy.cadence(for: PollingContext(isAppActive: true, isOnBattery: false, isLowPowerMode: false))
        #expect(activeAC.shouldPausePolling == false)
        #expect(activeAC.fastPollInterval == 10)
        #expect(activeAC.lanDiscoveryInterval == 60)

        // Active + Battery
        let activeBattery = PollingPolicy.cadence(for: PollingContext(isAppActive: true, isOnBattery: true, isLowPowerMode: false))
        #expect(activeBattery.shouldPausePolling == false)
        #expect(activeBattery.fastPollInterval == 15)
        #expect(activeBattery.lanDiscoveryInterval == 60)

        // Active + Low Power Mode (even on AC)
        let activeLPM = PollingPolicy.cadence(for: PollingContext(isAppActive: true, isOnBattery: false, isLowPowerMode: true))
        #expect(activeLPM.shouldPausePolling == false)
        #expect(activeLPM.fastPollInterval == 15)
        #expect(activeLPM.lanDiscoveryInterval == 60)

        // Hidden + AC
        let hiddenAC = PollingPolicy.cadence(for: PollingContext(isAppActive: false, isOnBattery: false, isLowPowerMode: false))
        #expect(hiddenAC.shouldPausePolling == false)
        #expect(hiddenAC.fastPollInterval == 30)
        #expect(hiddenAC.lanDiscoveryInterval == 180)

        // Hidden + Battery
        let hiddenBattery = PollingPolicy.cadence(for: PollingContext(isAppActive: false, isOnBattery: true, isLowPowerMode: false))
        #expect(hiddenBattery.shouldPausePolling == true)
        #expect(hiddenBattery.fastPollInterval == 60)
        #expect(hiddenBattery.lanDiscoveryInterval == 300)

        // Hidden + Low Power Mode (even on AC)
        let hiddenLPM = PollingPolicy.cadence(for: PollingContext(isAppActive: false, isOnBattery: false, isLowPowerMode: true))
        #expect(hiddenLPM.shouldPausePolling == true)
        #expect(hiddenLPM.fastPollInterval == 60)
        #expect(hiddenLPM.lanDiscoveryInterval == 300)
    }

    @Test func shouldRunLANDiscoveryRespectsElapsedIntervalAndForce() {
        // First run always executes
        #expect(PollingPolicy.shouldRunLANDiscovery(lastRun: nil, now: baseDate, interval: 60, force: false) == true)

        // Elapsed < interval skips unless forced
        let tooSoon = baseDate.addingTimeInterval(30)
        #expect(PollingPolicy.shouldRunLANDiscovery(lastRun: baseDate, now: tooSoon, interval: 60, force: false) == false)
        #expect(PollingPolicy.shouldRunLANDiscovery(lastRun: baseDate, now: tooSoon, interval: 60, force: true) == true)

        // Elapsed >= interval executes
        let exact = baseDate.addingTimeInterval(60)
        let later = baseDate.addingTimeInterval(75)
        #expect(PollingPolicy.shouldRunLANDiscovery(lastRun: baseDate, now: exact, interval: 60, force: false) == true)
        #expect(PollingPolicy.shouldRunLANDiscovery(lastRun: baseDate, now: later, interval: 60, force: false) == true)
    }
}
