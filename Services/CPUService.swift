import Darwin

struct CPUService {
    private var previous: [CPUCounters] = []

    mutating func reset() { previous = [] }

    mutating func read() -> (total: CPUUsage?, cores: [CPUUsage?]) {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var length: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &length) == KERN_SUCCESS,
              let info else { return (nil, []) }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(length) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        guard count > 0, Int(length) >= Int(count) * Int(CPU_STATE_MAX) else { return (nil, []) }
        let current = (0..<Int(count)).map { index in
            let offset = index * Int(CPU_STATE_MAX)
            func counter(_ state: Int32) -> UInt64 {
                UInt64(UInt32(bitPattern: info[offset + Int(state)]))
            }
            return CPUCounters(user: counter(CPU_STATE_USER), system: counter(CPU_STATE_SYSTEM),
                               idle: counter(CPU_STATE_IDLE), nice: counter(CPU_STATE_NICE))
        }
        let last = previous
        previous = current
        guard last.count == current.count else { return (nil, Array(repeating: nil, count: current.count)) }
        let cores = zip(current, last).map { $0.usage(since: $1) }
        guard cores.allSatisfy({ $0 != nil }) else { return (nil, cores) }
        return (current.reduce(.zero, +).usage(since: last.reduce(.zero, +)), cores)
    }
}
