import Darwin
import Foundation
import MyStatMenusCore

/// Gathers the costly metrics that must not run on the once-a-second cheap loop:
/// per-process CPU (libproc rusage deltas), per-process network (a short
/// `nettop` invocation), and the public IP (a network request). Lives on its own
/// actor so the work happens off the main thread.
actor ExpensiveStatsCollector {
    private var previousProcessCPU: [Int32: UInt64] = [:]
    private var previousProcessDate: Date?

    // MARK: CPU processes

    /// Returns the top CPU consumers, where 100% == one fully-busy core. The
    /// first call only establishes a baseline and returns an empty list.
    func cpuProcesses(limit: Int) -> [CPUProcess] {
        let now = Date()
        let elapsed = previousProcessDate.map { max(now.timeIntervalSince($0), 0.001) }
        previousProcessDate = now

        let pids = Self.allPIDs()
        var currentCPU: [Int32: UInt64] = [:]
        currentCPU.reserveCapacity(pids.count)
        var results: [CPUProcess] = []

        for pid in pids where pid > 0 {
            guard let cpuNanoseconds = Self.cpuNanoseconds(pid: pid) else {
                continue
            }
            currentCPU[pid] = cpuNanoseconds

            guard let elapsed,
                  let previous = previousProcessCPU[pid],
                  cpuNanoseconds >= previous else {
                continue
            }

            let deltaNanoseconds = Double(cpuNanoseconds - previous)
            let percent = deltaNanoseconds / (elapsed * 1_000_000_000) * 100
            guard percent >= 0.1 else {
                continue
            }

            results.append(CPUProcess(id: pid, name: Self.processName(pid: pid), cpuPercent: percent))
        }

        previousProcessCPU = currentCPU
        return Array(results.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(limit))
    }

    private static func allPIDs() -> [Int32] {
        let byteCount = proc_listpids(UInt32(PROC_ALL_PIDS), 0, nil, 0)
        guard byteCount > 0 else {
            return []
        }
        let capacity = Int(byteCount) / MemoryLayout<Int32>.stride
        var pids = [Int32](repeating: 0, count: capacity)
        let written = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids, byteCount)
        guard written > 0 else {
            return []
        }
        let count = Int(written) / MemoryLayout<Int32>.stride
        return Array(pids.prefix(count))
    }

    private static func cpuNanoseconds(pid: Int32) -> UInt64? {
        var usage = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard result == 0 else {
            return nil
        }
        return usage.ri_user_time + usage.ri_system_time
    }

    private static func processName(pid: Int32) -> String {
        // proc_pidpath accepts up to 4 * MAXPATHLEN bytes.
        var pathBuffer = [CChar](repeating: 0, count: 4 * 1024)
        if proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count)) > 0 {
            let path = pathBuffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
            if !path.isEmpty {
                return (path as NSString).lastPathComponent
            }
        }

        var nameBuffer = [CChar](repeating: 0, count: 256)
        if proc_name(pid, &nameBuffer, UInt32(nameBuffer.count)) > 0 {
            return nameBuffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        }

        return "pid \(pid)"
    }

    // MARK: Network processes

    func networkProcesses(limit: Int) async -> [NetworkProcess] {
        guard let output = await Self.runNettop() else {
            return []
        }
        let processes = NettopParser.processes(from: output, interval: 1)
        return Array(processes.prefix(limit))
    }

    private static func runNettop() async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
                process.arguments = ["-P", "-x", "-L", "2", "-J", "bytes_in,bytes_out", "-s", "1"]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe()

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: String(data: data, encoding: .utf8))
            }
        }
    }

    // MARK: Public IP

    func publicIP() async -> String? {
        guard let url = URL(string: "https://api.ipify.org") else {
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            let ip = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (ip?.isEmpty ?? true) ? nil : ip
        } catch {
            return nil
        }
    }
}
