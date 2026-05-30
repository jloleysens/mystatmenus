import Foundation
import MyStatMenusCore

/// Gathers the costly metrics that must not run on the once-a-second cheap loop:
/// per-process CPU (a short `top` invocation), per-process network (a short
/// `nettop` invocation), and the public IP (a network request). Lives on its own
/// actor so the work happens off the main thread.
actor ExpensiveStatsCollector {

    // MARK: CPU processes

    /// Returns the top CPU consumers (100% == one fully-busy core). Uses `top`
    /// rather than per-process libproc calls so it sees every process — system
    /// ones included — and reports instantaneous usage from its second sample.
    func cpuProcesses(limit: Int) async -> [CPUProcess] {
        guard let result = await Self.runTop(limit: limit) else {
            return []
        }
        // Drop our own `top` process so it never shows in the list.
        return TopParser.processes(from: result.output, limit: limit, excluding: [result.pid])
    }

    private static func runTop(limit: Int) async -> (output: String, pid: Int32)? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/top")
                process.arguments = [
                    "-l", "2",
                    "-o", "cpu",
                    // Request a couple extra rows so excluding `top` still
                    // leaves a full list.
                    "-n", String(limit + 2),
                    "-stats", "pid,cpu,command",
                    "-s", "1"
                ]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = Pipe()

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }

                let pid = process.processIdentifier
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()

                guard let output = String(data: data, encoding: .utf8) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: (output, pid))
            }
        }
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
