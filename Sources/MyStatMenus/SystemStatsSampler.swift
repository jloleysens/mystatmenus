import Darwin
import Foundation
import MyStatMenusCore
import SystemConfiguration

/// Collects the cheap, once-a-second metrics. Expensive metrics (process
/// lists, public IP) are gathered separately by ``ExpensiveStatsCollector``.
final class SystemStatsSampler {
    private var previousCPU: CPUTicks?
    private var previousNetwork: NetworkCounters?
    private var previousSampleDate = Date()

    func sample() -> StatReading {
        let now = Date()
        let interval = max(now.timeIntervalSince(previousSampleDate), 0.001)
        previousSampleDate = now

        let cpuTicks = Self.cpuTicks()
        let cpuUsage: (user: Double, system: Double, idle: Double)
        if let previousCPU, let cpuTicks {
            cpuUsage = Self.cpuUsage(previous: previousCPU, current: cpuTicks)
        } else {
            cpuUsage = (0, 0, 0)
        }
        previousCPU = cpuTicks

        let networkCounters = Self.networkCounters()
        let networkRates: (rx: Double, tx: Double)
        if let previousNetwork, let networkCounters {
            networkRates = (
                Double(Self.delta(previousNetwork.rxBytes, networkCounters.rxBytes)) / interval,
                Double(Self.delta(previousNetwork.txBytes, networkCounters.txBytes)) / interval
            )
        } else {
            networkRates = (0, 0)
        }
        previousNetwork = networkCounters

        let loads = Self.loadAverages()
        let addresses = Self.addresses()

        return StatReading(
            cpuLoad: loads.one,
            cpuUser: cpuUsage.user,
            cpuSystem: cpuUsage.system,
            networkRxBytesPerSecond: networkRates.rx,
            networkTxBytesPerSecond: networkRates.tx,
            cpuLoad5: loads.five,
            cpuLoad15: loads.fifteen,
            cpuIdle: cpuUsage.idle,
            uptimeSeconds: Self.uptime(),
            localIPv4: addresses.ipv4,
            localIPv6: addresses.ipv6,
            interfaces: Self.interfaces(connectedBSDNames: addresses.connectedBSDNames),
            coreCount: ProcessInfo.processInfo.activeProcessorCount
        )
    }

    private static func loadAverages() -> (one: Double, five: Double, fifteen: Double) {
        var loads = [Double](repeating: 0, count: 3)
        guard getloadavg(&loads, Int32(loads.count)) != -1 else {
            return (0, 0, 0)
        }
        return (loads[0], loads[1], loads[2])
    }

    private static func uptime() -> TimeInterval {
        var bootTime = timeval()
        var size = MemoryLayout<timeval>.stride
        var mib = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &bootTime, &size, nil, 0) == 0, bootTime.tv_sec != 0 else {
            return 0
        }
        return max(Date().timeIntervalSince1970 - Double(bootTime.tv_sec), 0)
    }

    private static func cpuTicks() -> CPUTicks? {
        var processorCount: natural_t = 0
        var processorInfo: processor_info_array_t?
        var processorInfoCount: mach_msg_type_number_t = 0

        let result = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &processorCount,
            &processorInfo,
            &processorInfoCount
        )

        guard result == KERN_SUCCESS, let processorInfo else {
            return nil
        }

        defer {
            let byteCount = vm_size_t(processorInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: processorInfo)), byteCount)
        }

        var ticks = CPUTicks.zero
        let stateCount = Int(CPU_STATE_MAX)

        for processor in 0..<Int(processorCount) {
            let base = processor * stateCount
            ticks.user += UInt64(processorInfo[base + Int(CPU_STATE_USER)])
            ticks.system += UInt64(processorInfo[base + Int(CPU_STATE_SYSTEM)])
            ticks.idle += UInt64(processorInfo[base + Int(CPU_STATE_IDLE)])
            ticks.nice += UInt64(processorInfo[base + Int(CPU_STATE_NICE)])
        }

        return ticks
    }

    private static func cpuUsage(previous: CPUTicks, current: CPUTicks) -> (user: Double, system: Double, idle: Double) {
        let user = delta(previous.user, current.user)
        let system = delta(previous.system, current.system)
        let idle = delta(previous.idle, current.idle)
        let nice = delta(previous.nice, current.nice)
        let total = user + system + idle + nice

        guard total > 0 else {
            return (0, 0, 0)
        }

        return (
            Double(user + nice) / Double(total),
            Double(system) / Double(total),
            Double(idle) / Double(total)
        )
    }

    private static func networkCounters() -> NetworkCounters? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let interfaces else {
            return nil
        }
        defer {
            freeifaddrs(interfaces)
        }

        var counters = NetworkCounters(rxBytes: 0, txBytes: 0)
        var cursor: UnsafeMutablePointer<ifaddrs>? = interfaces

        while let interface = cursor?.pointee {
            defer {
                cursor = interface.ifa_next
            }

            let flags = Int32(interface.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else {
                continue
            }

            guard let address = interface.ifa_addr, Int32(address.pointee.sa_family) == AF_LINK else {
                continue
            }

            guard let data = interface.ifa_data?.assumingMemoryBound(to: if_data.self).pointee else {
                continue
            }

            counters.rxBytes += UInt64(data.ifi_ibytes)
            counters.txBytes += UInt64(data.ifi_obytes)
        }

        return counters
    }

    /// Walks the live interface addresses, returning the primary local IPv4/IPv6
    /// (preferring en0) and the set of BSD interface names that currently carry
    /// an IP address.
    private static func addresses() -> (ipv4: String?, ipv6: String?, connectedBSDNames: Set<String>) {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let interfaces else {
            return (nil, nil, [])
        }
        defer {
            freeifaddrs(interfaces)
        }

        var ipv4ByName: [String: String] = [:]
        var ipv6ByName: [String: String] = [:]
        var connected: Set<String> = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = interfaces

        while let interface = cursor?.pointee {
            defer {
                cursor = interface.ifa_next
            }

            let flags = Int32(interface.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0, (flags & IFF_LOOPBACK) == 0 else {
                continue
            }
            guard let addrPtr = interface.ifa_addr else {
                continue
            }

            let name = String(cString: interface.ifa_name)
            let family = Int32(addrPtr.pointee.sa_family)

            if family == AF_INET, let ip = ipString(addrPtr, family: AF_INET) {
                connected.insert(name)
                if ipv4ByName[name] == nil {
                    ipv4ByName[name] = ip
                }
            } else if family == AF_INET6, let ip = ipString(addrPtr, family: AF_INET6), !ip.hasPrefix("fe80") {
                connected.insert(name)
                if ipv6ByName[name] == nil {
                    ipv6ByName[name] = ip
                }
            }
        }

        func preferred(_ map: [String: String]) -> String? {
            map["en0"] ?? map.sorted { $0.key < $1.key }.first?.value
        }

        return (preferred(ipv4ByName), preferred(ipv6ByName), connected)
    }

    private static func ipString(_ addrPtr: UnsafeMutablePointer<sockaddr>, family: Int32) -> String? {
        if family == AF_INET {
            var addr = addrPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else {
                return nil
            }
            return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }

        if family == AF_INET6 {
            var addr = addrPtr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
            var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            guard inet_ntop(AF_INET6, &addr, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil else {
                return nil
            }
            return buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }

        return nil
    }

    /// Enumerates configured network interfaces with their friendly display
    /// names, marking each connected when it currently carries an IP address.
    private static func interfaces(connectedBSDNames: Set<String>) -> [NetworkInterfaceInfo] {
        guard let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else {
            return []
        }

        let infos = all.compactMap { interface -> NetworkInterfaceInfo? in
            guard let bsdName = SCNetworkInterfaceGetBSDName(interface) as String? else {
                return nil
            }
            let displayName = (SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?) ?? bsdName
            return NetworkInterfaceInfo(
                id: bsdName,
                name: displayName,
                isConnected: connectedBSDNames.contains(bsdName)
            )
        }

        return infos.sorted {
            if $0.isConnected != $1.isConnected {
                return $0.isConnected && !$1.isConnected
            }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func delta(_ previous: UInt64, _ current: UInt64) -> UInt64 {
        current >= previous ? current - previous : 0
    }
}

private struct CPUTicks {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    static let zero = CPUTicks(user: 0, system: 0, idle: 0, nice: 0)
}

private struct NetworkCounters {
    var rxBytes: UInt64
    var txBytes: UInt64
}
