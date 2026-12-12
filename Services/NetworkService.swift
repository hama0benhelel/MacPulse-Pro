import Foundation
import SystemConfiguration
import Darwin

struct NetworkReading {
    let interface: String?
    let addresses: [String]
    let counters: [String: TrafficCounters]
}

enum NetworkService {
    static func read() -> NetworkReading {
        let interface = ["IPv4", "IPv6"].lazy.compactMap { family in
            let properties = SCDynamicStoreCopyValue(nil, "State:/Network/Global/\(family)" as CFString) as? [String: Any]
            return properties?["PrimaryInterface"] as? String
        }.first
        guard let interface else { return .init(interface: nil, addresses: [], counters: [:]) }

        // Interface MIB counters are 64-bit on macOS, unlike getifaddrs' if_data.
        let index = if_nametoindex(interface)
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
        var size = 0
        var counters: [String: TrafficCounters] = [:]
        if index != 0, sysctl(&mib, u_int(mib.count), nil, &size, nil, 0) == 0, size > 0 {
            var bytes = [UInt8](repeating: 0, count: size)
            let status = bytes.withUnsafeMutableBytes { sysctl(&mib, u_int(mib.count), $0.baseAddress, &size, nil, 0) }
            if status == 0 {
                bytes.withUnsafeBytes { data in
                    var offset = 0
                    while offset + 4 <= size {
                        let length = Int(data.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                        guard length >= 4, offset + length <= size else { break }
                        if data[offset + 3] == UInt8(RTM_IFINFO2), length >= MemoryLayout<if_msghdr2>.size {
                            let info = data.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                            if UInt32(info.ifm_index) == index {
                                counters["\(interface)-\(index)"] = .init(incoming: info.ifm_data.ifi_ibytes,
                                                                           outgoing: info.ifm_data.ifi_obytes)
                            }
                        }
                        offset += length
                    }
                }
            }
        }
        let addresses = ["IPv4", "IPv6"].flatMap { family -> [String] in
            let key = "State:/Network/Interface/\(interface)/\(family)"
            let properties = SCDynamicStoreCopyValue(nil, key as CFString) as? [String: Any]
            return properties?["Addresses"] as? [String] ?? []
        }
        return .init(interface: interface, addresses: addresses, counters: counters)
    }
}
