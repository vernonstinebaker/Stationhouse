import Foundation
import StationhouseKit

#if os(macOS)
import IOKit.ps
#endif

/// Reads host power source and Low Power Mode state without side effects.
public enum PowerStateReader {
    public static func currentContext(isAppActive: Bool) -> PollingContext {
        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        return PollingContext(
            isAppActive: isAppActive,
            isOnBattery: isRunningOnBattery(),
            isLowPowerMode: isLowPower
        )
    }

    private static func isRunningOnBattery() -> Bool {
        #if os(macOS)
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return false
        }
        guard let typeRef = IOPSGetProvidingPowerSourceType(snapshot)?.takeRetainedValue() else {
            return false
        }
        let type = typeRef as String
        return type == kIOPSBatteryPowerValue
        #else
        return false
        #endif
    }
}
