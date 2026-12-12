import Foundation
import IOKit.ps

struct BatteryReading {
    let fraction: Double?
    let charging: Bool?
    let source: String?
    let minutes: Int?
}

enum BatteryService {
    static func read() -> BatteryReading? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = details[kIOPSCurrentCapacityKey] as? Double
            let maximum = details[kIOPSMaxCapacityKey] as? Double
            let fraction = current.flatMap { value in maximum.flatMap { $0 > 0 && value >= 0 && value <= $0 ? value / $0 : nil } }
            let charging = details[kIOPSIsChargingKey] as? Bool
            let minutes = details[charging == true ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            let state = details[kIOPSPowerSourceStateKey] as? String
            let source: String? = switch state {
            case kIOPSACPowerValue: "Secteur"
            case kIOPSBatteryPowerValue: "Batterie"
            default: nil
            }
            return .init(fraction: fraction, charging: charging, source: source,
                         minutes: minutes.flatMap { $0 >= 0 ? $0 : nil })
        }
        return nil
    }
}
