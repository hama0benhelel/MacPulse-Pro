import Foundation

struct MonitoringCadence {
    let preferredInterval: Int
    let economyEnabled: Bool

    func interval(isVisible: Bool) -> Int {
        economyEnabled && !isVisible ? max(10, preferredInterval) : preferredInterval
    }

    var capacityInterval: TimeInterval { economyEnabled ? 10 : 0 }
}

enum MemoryAccounting {
    static let bytesPerGibibyte: Double = 1_073_741_824

    static func used(total: UInt64, free: UInt64, speculative: UInt64,
                     fileBacked: UInt64, purgeable: UInt64) -> UInt64 {
        // Mach includes speculative file pages in free_count as well as in the file cache.
        let freeOutsideCache = free - min(free, speculative)
        let occupied = total - min(total, freeOutsideCache)
        let excludingFileCache = occupied - min(occupied, fileBacked)
        return excludingFileCache - min(excludingFileCache, purgeable)
    }
}

struct MetricSample: Codable {
    let date: Date
    var cpu: Double?
    var ram: Double?
    var swap: Double?
    var swapUsed: Double?
    var storage: Double?
    var battery: Double?
    var diskRead: Double?
    var diskWrite: Double?
    var download: Double?
    var upload: Double?

    var swapUsedGiB: Double? { swapUsed.map { $0 / MemoryAccounting.bytesPerGibibyte } }

    var hasMetrics: Bool {
        [cpu, ram, swap, swapUsed, storage, battery, diskRead, diskWrite, download, upload].contains { $0 != nil }
    }
}

struct MetricHistory {
    let capacity: Int
    private(set) var samples: [MetricSample] = []

    mutating func append(_ sample: MetricSample) {
        samples.append(sample)
        if samples.count > capacity {
            samples.removeFirst(samples.count - capacity)
        }
    }

    func recent(seconds: TimeInterval, at date: Date) -> [MetricSample] {
        let start = date.addingTimeInterval(-seconds)
        return samples.filter { $0.date >= start && $0.date <= date }
    }
}

enum CounterMath {
    static func rate(previous: UInt64, current: UInt64, seconds: Double) -> Double? {
        guard current >= previous, seconds.isFinite, seconds > 0 else { return nil }
        return Double(current - previous) / seconds
    }

    static func cpuFraction(previousTicks: UInt64, currentTicks: UInt64, seconds: Double,
                            nanosecondsPerTick: Double) -> Double? {
        guard nanosecondsPerTick.isFinite, nanosecondsPerTick > 0 else { return nil }
        return rate(previous: previousTicks, current: currentTicks, seconds: seconds)
            .map { $0 * nanosecondsPerTick / 1_000_000_000 }
    }
}

struct CPUUsage {
    let user: Double
    let system: Double
    let idle: Double
    var busy: Double { user + system }
}

struct CPUCounters {
    let user: UInt64
    let system: UInt64
    let idle: UInt64
    let nice: UInt64

    func usage(since previous: Self) -> CPUUsage? {
        guard user >= previous.user, system >= previous.system,
              idle >= previous.idle, nice >= previous.nice else { return nil }
        let userDelta = Double(user - previous.user) + Double(nice - previous.nice)
        let systemDelta = Double(system - previous.system)
        let idleDelta = Double(idle - previous.idle)
        let total = userDelta + systemDelta + idleDelta
        guard total > 0 else { return nil }
        return CPUUsage(user: userDelta / total, system: systemDelta / total, idle: idleDelta / total)
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        .init(user: lhs.user + rhs.user, system: lhs.system + rhs.system,
              idle: lhs.idle + rhs.idle, nice: lhs.nice + rhs.nice)
    }

    static let zero = Self(user: 0, system: 0, idle: 0, nice: 0)
}
