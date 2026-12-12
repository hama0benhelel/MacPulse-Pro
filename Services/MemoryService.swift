import Foundation
import Darwin
import os

struct MemoryReading {
    let total: UInt64
    let used: UInt64
    let wired: UInt64
    let compressed: UInt64
    var available: UInt64 { total - used }
    var fraction: Double { Double(used) / Double(total) }
}

enum MemoryService {
    private static let pressureMonitor = PressureMonitor()

    static func read() -> MemoryReading? {
        var info = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        guard result == KERN_SUCCESS, total > 0 else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let wired = UInt64(info.wire_count) * page
        let compressed = UInt64(info.compressor_page_count) * page
        // Account for all physical RAM and exclude free pages and reclaimable caches.
        let used = MemoryAccounting.used(total: total,
                                         free: UInt64(info.free_count) * page,
                                         speculative: UInt64(info.speculative_count) * page,
                                         fileBacked: UInt64(info.external_page_count) * page,
                                         purgeable: UInt64(info.purgeable_count) * page)
        return .init(total: total, used: used, wired: wired, compressed: compressed)
    }

    static func pressure() -> MemoryPressure? { pressureMonitor.current }
}

private final class PressureMonitor {
    private let state = OSAllocatedUnfairLock<MemoryPressure?>(initialState: nil)
    private let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical],
                                                                queue: .global(qos: .utility))

    var current: MemoryPressure? { state.withLock { $0 } }

    init() {
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let event = self.source.data
            let pressure: MemoryPressure?
            if event.contains(.critical) { pressure = .critical }
            else if event.contains(.warning) { pressure = .warning }
            else if event.contains(.normal) { pressure = .normal }
            else { pressure = nil }
            self.state.withLock { $0 = pressure }
        }
        source.activate()
    }
}

enum MemoryPressure: String {
    case normal = "Normale"
    case warning = "Élevée"
    case critical = "Critique"
}

enum SwapService {
    static func read() -> (used: UInt64, total: UInt64)? {
        var usage = xsw_usage()
        var length = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &usage, &length, nil, 0) == 0 else { return nil }
        return (usage.xsu_used, usage.xsu_total)
    }
}
