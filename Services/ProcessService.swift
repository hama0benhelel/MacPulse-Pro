import Darwin
import Foundation

struct ProcessReading: Identifiable {
    let id: pid_t
    let name: String
    let cpu: Double?
    let memory: UInt64
}

struct ProcessService {
    private static let nanosecondsPerTick: Double? = {
        var timebase = mach_timebase_info_data_t()
        guard mach_timebase_info(&timebase) == KERN_SUCCESS, timebase.denom > 0 else { return nil }
        return Double(timebase.numer) / Double(timebase.denom)
    }()

    private struct Baseline {
        let start: UInt64
        let ticks: UInt64
    }

    private var previous: [pid_t: Baseline] = [:]
    private var previousTime: Double?

    mutating func reset() {
        previous = [:]
        previousTime = nil
    }

    mutating func read(time: Double) -> [ProcessReading] {
        let size = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard size > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(size) / MemoryLayout<pid_t>.stride + 64)
        let count = pids.withUnsafeMutableBytes {
            proc_listpids(UInt32(PROC_ALL_PIDS), 0, $0.baseAddress, Int32($0.count))
        }
        let elapsed = previousTime.map { time - $0 }
        var current: [pid_t: Baseline] = [:]
        var readings: [ProcessReading] = []
        for pid in pids.prefix(max(0, Int(count)) / MemoryLayout<pid_t>.stride) where pid > 0 {
            var info = proc_taskallinfo()
            let length = Int32(MemoryLayout<proc_taskallinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, length) == length else { continue }
            let start = info.pbsd.pbi_start_tvsec * 1_000_000 + info.pbsd.pbi_start_tvusec
            let ticks = info.ptinfo.pti_total_user + info.ptinfo.pti_total_system
            let old = previous[pid]
            let cpu: Double?
            if let old, old.start == start, let elapsed, let nanosecondsPerTick = Self.nanosecondsPerTick {
                cpu = CounterMath.cpuFraction(previousTicks: old.ticks, currentTicks: ticks, seconds: elapsed,
                                              nanosecondsPerTick: nanosecondsPerTick)
            } else {
                cpu = nil
            }
            current[pid] = .init(start: start, ticks: ticks)
            let name = withUnsafeBytes(of: &info.pbsd.pbi_name) {
                String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            readings.append(.init(id: pid, name: name.isEmpty ? "PID \(pid)" : name,
                                  cpu: cpu, memory: info.ptinfo.pti_resident_size))
        }
        previous = current
        previousTime = time
        return readings
    }
}
