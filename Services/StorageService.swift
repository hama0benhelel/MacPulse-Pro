import Foundation
import IOKit

struct StorageReading {
    let total: UInt64
    let available: UInt64
    var used: UInt64 { total - available }
    var fraction: Double { Double(used) / Double(total) }
}

enum StorageService {
    static func read() -> StorageReading? {
        let dataVolume = URL(fileURLWithPath: "/System/Volumes/Data")
        guard let values = try? dataVolume.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacity,
              total > 0, available >= 0, available <= total else { return nil }
        return .init(total: UInt64(total), available: UInt64(available))
    }
}

struct TrafficCounters {
    let incoming: UInt64
    let outgoing: UInt64
}

struct TrafficRateService {
    private var previous: (counters: [String: TrafficCounters], time: Double)?

    mutating func reset() { previous = nil }

    mutating func read(_ counters: [String: TrafficCounters], time: Double) -> (Double?, Double?) {
        defer { previous = (counters, time) }
        guard let previous, !counters.isEmpty, counters.keys == previous.counters.keys else { return (nil, nil) }
        let elapsed = time - previous.time
        var incoming = 0.0
        var outgoing = 0.0
        for (key, current) in counters {
            guard let old = previous.counters[key],
                  let read = CounterMath.rate(previous: old.incoming, current: current.incoming, seconds: elapsed),
                  let write = CounterMath.rate(previous: old.outgoing, current: current.outgoing, seconds: elapsed)
            else { return (nil, nil) }
            incoming += read
            outgoing += write
        }
        return (incoming, outgoing)
    }
}

enum DiskService {
    static func readRates(using rates: inout TrafficRateService) -> (Double?, Double?) {
        let snapshot = counters()
        return rates.read(snapshot, time: ProcessInfo.processInfo.systemUptime)
    }

    private static func counters() -> [String: TrafficCounters] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator)
                == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }
        var result: [String: TrafficCounters] = [:]
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS,
                  let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: NSNumber],
                  let read = stats["Bytes (Read)"], let write = stats["Bytes (Write)"] else { continue }
            result[String(id)] = .init(incoming: read.uint64Value, outgoing: write.uint64Value)
        }
        return result
    }
}
