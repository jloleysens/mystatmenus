import CoreGraphics
import Foundation

public enum StatsConfiguration {
    public static let sampleIntervalSeconds: TimeInterval = 1
    public static let visualUpdateIntervalSeconds: TimeInterval = 5
    public static let maxHistorySamples = 36

    /// Expensive collectors (process lists, public IP) run on their own slower
    /// cadence so they never block the once-a-second cheap sampling loop.
    public static let processSampleIntervalSeconds: TimeInterval = 15
    public static let publicIPRefreshIntervalSeconds: TimeInterval = 300
    public static let maxProcessRows = 10

    public static var samplesPerVisualUpdate: Int {
        max(1, Int(visualUpdateIntervalSeconds / sampleIntervalSeconds))
    }
}

public enum StatusItemKind: CaseIterable, Equatable, Hashable, Sendable {
    case cpuLoad
    case cpuUtilization
    case networkActivity

    public var leadingIndicatorLines: [String] {
        switch self {
        case .cpuLoad:
            []
        case .cpuUtilization:
            ["C", "P", "U"]
        case .networkActivity:
            ["↑", "↓"]
        }
    }

    public var fixedStatusItemLength: CGFloat? {
        switch self {
        case .cpuLoad:
            nil
        case .cpuUtilization:
            56
        case .networkActivity:
            54
        }
    }
}

// MARK: - Process & interface models

public struct CPUProcess: Equatable, Sendable, Identifiable {
    public let id: Int32
    public let name: String
    /// CPU usage where 100 == one fully-busy core (can exceed 100 across cores).
    public let cpuPercent: Double

    public init(id: Int32, name: String, cpuPercent: Double) {
        self.id = id
        self.name = name
        self.cpuPercent = cpuPercent
    }
}

public struct NetworkProcess: Equatable, Sendable, Identifiable {
    public let id: Int32
    public let name: String
    public let rxBytesPerSecond: Double
    public let txBytesPerSecond: Double

    public init(id: Int32, name: String, rxBytesPerSecond: Double, txBytesPerSecond: Double) {
        self.id = id
        self.name = name
        self.rxBytesPerSecond = rxBytesPerSecond
        self.txBytesPerSecond = txBytesPerSecond
    }
}

public struct NetworkInterfaceInfo: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let isConnected: Bool

    public init(id: String, name: String, isConnected: Bool) {
        self.id = id
        self.name = name
        self.isConnected = isConnected
    }
}

// MARK: - Readings & snapshots

public struct StatReading: Sendable {
    public let cpuLoad: Double
    public let cpuLoad5: Double
    public let cpuLoad15: Double
    public let cpuUser: Double
    public let cpuSystem: Double
    public let cpuIdle: Double
    public let uptimeSeconds: TimeInterval
    public let networkRxBytesPerSecond: Double
    public let networkTxBytesPerSecond: Double
    public let publicIPv4: String?
    public let localIPv4: String?
    public let localIPv6: String?
    public let interfaces: [NetworkInterfaceInfo]
    public let coreCount: Int

    public init(
        cpuLoad: Double,
        cpuUser: Double,
        cpuSystem: Double,
        networkRxBytesPerSecond: Double,
        networkTxBytesPerSecond: Double,
        cpuLoad5: Double = 0,
        cpuLoad15: Double = 0,
        cpuIdle: Double = 0,
        uptimeSeconds: TimeInterval = 0,
        publicIPv4: String? = nil,
        localIPv4: String? = nil,
        localIPv6: String? = nil,
        interfaces: [NetworkInterfaceInfo] = [],
        coreCount: Int = 0
    ) {
        self.cpuLoad = cpuLoad
        self.cpuLoad5 = cpuLoad5
        self.cpuLoad15 = cpuLoad15
        self.cpuUser = cpuUser
        self.cpuSystem = cpuSystem
        self.cpuIdle = cpuIdle
        self.uptimeSeconds = uptimeSeconds
        self.networkRxBytesPerSecond = networkRxBytesPerSecond
        self.networkTxBytesPerSecond = networkTxBytesPerSecond
        self.publicIPv4 = publicIPv4
        self.localIPv4 = localIPv4
        self.localIPv6 = localIPv6
        self.interfaces = interfaces
        self.coreCount = coreCount
    }
}

public struct StatsSnapshot: Sendable {
    public let cpuLoad: Double
    public let cpuLoad5: Double
    public let cpuLoad15: Double
    public let cpuUser: Double
    public let cpuSystem: Double
    public let cpuIdle: Double
    public let uptimeSeconds: TimeInterval
    public let networkRxBytesPerSecond: Double
    public let networkTxBytesPerSecond: Double
    public let publicIPv4: String?
    public let localIPv4: String?
    public let localIPv6: String?
    public let interfaces: [NetworkInterfaceInfo]
    public let cpuUserHistory: [Double]
    public let cpuSystemHistory: [Double]
    public let networkRxHistory: [Double]
    public let networkTxHistory: [Double]
    public let loadHistory: [Double]
    public let topCPUProcesses: [CPUProcess]
    public let topNetworkProcesses: [NetworkProcess]
    public let coreCount: Int

    public static let empty = StatsSnapshot(
        cpuLoad: 0,
        cpuUser: 0,
        cpuSystem: 0,
        networkRxBytesPerSecond: 0,
        networkTxBytesPerSecond: 0,
        cpuUserHistory: [],
        cpuSystemHistory: [],
        networkRxHistory: [],
        networkTxHistory: []
    )

    public init(
        cpuLoad: Double,
        cpuUser: Double,
        cpuSystem: Double,
        networkRxBytesPerSecond: Double,
        networkTxBytesPerSecond: Double,
        cpuUserHistory: [Double],
        cpuSystemHistory: [Double],
        networkRxHistory: [Double],
        networkTxHistory: [Double],
        cpuLoad5: Double = 0,
        cpuLoad15: Double = 0,
        cpuIdle: Double = 0,
        uptimeSeconds: TimeInterval = 0,
        publicIPv4: String? = nil,
        localIPv4: String? = nil,
        localIPv6: String? = nil,
        interfaces: [NetworkInterfaceInfo] = [],
        loadHistory: [Double] = [],
        topCPUProcesses: [CPUProcess] = [],
        topNetworkProcesses: [NetworkProcess] = [],
        coreCount: Int = 0
    ) {
        self.cpuLoad = cpuLoad
        self.cpuLoad5 = cpuLoad5
        self.cpuLoad15 = cpuLoad15
        self.cpuUser = cpuUser
        self.cpuSystem = cpuSystem
        self.cpuIdle = cpuIdle
        self.uptimeSeconds = uptimeSeconds
        self.networkRxBytesPerSecond = networkRxBytesPerSecond
        self.networkTxBytesPerSecond = networkTxBytesPerSecond
        self.publicIPv4 = publicIPv4
        self.localIPv4 = localIPv4
        self.localIPv6 = localIPv6
        self.interfaces = interfaces
        self.cpuUserHistory = cpuUserHistory
        self.cpuSystemHistory = cpuSystemHistory
        self.networkRxHistory = networkRxHistory
        self.networkTxHistory = networkTxHistory
        self.loadHistory = loadHistory
        self.topCPUProcesses = topCPUProcesses
        self.topNetworkProcesses = topNetworkProcesses
        self.coreCount = coreCount
    }

    /// Folds a cheap per-second reading in, carrying forward the expensive
    /// fields (process lists) that are refreshed on a slower cadence.
    public func appending(_ reading: StatReading, maxSamples: Int) -> StatsSnapshot {
        StatsSnapshot(
            cpuLoad: reading.cpuLoad,
            cpuUser: reading.cpuUser,
            cpuSystem: reading.cpuSystem,
            networkRxBytesPerSecond: reading.networkRxBytesPerSecond,
            networkTxBytesPerSecond: reading.networkTxBytesPerSecond,
            cpuUserHistory: (cpuUserHistory + [reading.cpuUser]).suffixArray(maxSamples),
            cpuSystemHistory: (cpuSystemHistory + [reading.cpuSystem]).suffixArray(maxSamples),
            networkRxHistory: (networkRxHistory + [reading.networkRxBytesPerSecond]).suffixArray(maxSamples),
            networkTxHistory: (networkTxHistory + [reading.networkTxBytesPerSecond]).suffixArray(maxSamples),
            cpuLoad5: reading.cpuLoad5,
            cpuLoad15: reading.cpuLoad15,
            cpuIdle: reading.cpuIdle,
            uptimeSeconds: reading.uptimeSeconds,
            publicIPv4: reading.publicIPv4 ?? publicIPv4,
            localIPv4: reading.localIPv4,
            localIPv6: reading.localIPv6,
            interfaces: reading.interfaces,
            loadHistory: (loadHistory + [reading.cpuLoad]).suffixArray(maxSamples),
            topCPUProcesses: topCPUProcesses,
            topNetworkProcesses: topNetworkProcesses,
            coreCount: reading.coreCount
        )
    }

    /// Returns a copy with the expensive collectors' latest results merged in.
    public func merging(
        topCPUProcesses: [CPUProcess]? = nil,
        topNetworkProcesses: [NetworkProcess]? = nil,
        publicIPv4: String?? = nil
    ) -> StatsSnapshot {
        StatsSnapshot(
            cpuLoad: cpuLoad,
            cpuUser: cpuUser,
            cpuSystem: cpuSystem,
            networkRxBytesPerSecond: networkRxBytesPerSecond,
            networkTxBytesPerSecond: networkTxBytesPerSecond,
            cpuUserHistory: cpuUserHistory,
            cpuSystemHistory: cpuSystemHistory,
            networkRxHistory: networkRxHistory,
            networkTxHistory: networkTxHistory,
            cpuLoad5: cpuLoad5,
            cpuLoad15: cpuLoad15,
            cpuIdle: cpuIdle,
            uptimeSeconds: uptimeSeconds,
            publicIPv4: publicIPv4 ?? self.publicIPv4,
            localIPv4: localIPv4,
            localIPv6: localIPv6,
            interfaces: interfaces,
            loadHistory: loadHistory,
            topCPUProcesses: topCPUProcesses ?? self.topCPUProcesses,
            topNetworkProcesses: topNetworkProcesses ?? self.topNetworkProcesses,
            coreCount: coreCount
        )
    }
}

// MARK: - Graph layouts

public enum CPUGraphLayout {
    /// `capacity` fixes the number of bar slots so the graph renders at full
    /// resolution from the first sample, filling in from the right edge instead
    /// of widening as history accumulates. Defaults to the live sample count.
    /// `topInset` reserves headroom at the top so a fully-saturated bar never
    /// reaches the very edge.
    public static func bars(userHistory: [Double], systemHistory: [Double], size: CGSize, capacity: Int? = nil, topInset: CGFloat = 0) -> [GraphBar] {
        let count = max(userHistory.count, systemHistory.count)
        guard count > 0 else {
            return []
        }

        let slots = max(capacity ?? count, count)
        let barWidth = max(size.width / CGFloat(slots), 1)
        let offset = slots - count
        let usableHeight = max(size.height - topInset, 0)

        // User (blue) forms the base; system (red) stacks on top, with the
        // combined height clamped to the usable area — matching the reference.
        return (0..<count).flatMap { index in
            let user = userHistory.value(at: index).clamped(to: 0...1)
            let system = systemHistory.value(at: index).clamped(to: 0...1)
            let x = CGFloat(offset + index) * barWidth
            let userHeight = usableHeight * user
            let systemHeight = usableHeight * system
            let availableSystemHeight = max(usableHeight - userHeight, 0)

            return [
                GraphBar(
                    series: .cpuUser,
                    rect: CGRect(
                        x: x,
                        y: size.height - userHeight,
                        width: barWidth,
                        height: userHeight
                    )
                ),
                GraphBar(
                    series: .cpuSystem,
                    rect: CGRect(
                        x: x,
                        y: max(topInset, size.height - userHeight - systemHeight),
                        width: barWidth,
                        height: min(systemHeight, availableSystemHeight)
                    )
                )
            ]
        }
    }
}

public enum NetworkGraphLayout {
    /// `capacity` fixes the number of bar slots so the graph renders at full
    /// resolution from the first sample (see ``CPUGraphLayout/bars``). `inset`
    /// reserves symmetric headroom at the top and bottom so a peak bar never
    /// reaches the edge. `referenceFloor` is the minimum full-scale value (in
    /// bytes/sec): the scale never drops below it, so quiet periods read as
    /// quiet instead of being amplified to fill the graph.
    public static func bars(rxHistory: [Double], txHistory: [Double], size: CGSize, capacity: Int? = nil, inset: CGFloat = 0, referenceFloor: Double = 0) -> [GraphBar] {
        let count = max(rxHistory.count, txHistory.count)
        guard count > 0 else {
            return []
        }

        let peak = max(max(rxHistory.max() ?? 0, txHistory.max() ?? 0), max(referenceFloor, 1))
        let midY = size.height / 2
        let usableHalf = max(size.height / 2 - inset, 0)
        let slots = max(capacity ?? count, count)
        let barWidth = max(size.width / CGFloat(slots), 1)
        let offset = slots - count

        // Upload (tx, red) draws upward from the centre line; download (rx, blue)
        // draws downward — matching the ↑ red / ↓ blue legend in the reference.
        return (0..<count).flatMap { index in
            let x = CGFloat(offset + index) * barWidth
            let txHeight = usableHalf * (max(txHistory.value(at: index), 0) / peak)
            let rxHeight = usableHalf * (max(rxHistory.value(at: index), 0) / peak)

            return [
                GraphBar(
                    series: .networkTx,
                    rect: CGRect(x: x, y: midY - txHeight, width: barWidth, height: txHeight)
                ),
                GraphBar(
                    series: .networkRx,
                    rect: CGRect(x: x, y: midY, width: barWidth, height: rxHeight)
                )
            ]
        }
    }
}

/// Peak-scaled area graph for the load-average panel (the line that fills the
/// panel like the LOAD AVERAGE chart in the reference screenshots).
public enum LoadGraphLayout {
    /// Returns one point per sample, scaled so `peak` maps near the top of the
    /// graph and 0 near the bottom. `capacity` fixes the horizontal resolution
    /// so the line fills in from the right edge instead of stretching as history
    /// accumulates. `topInset`/`bottomInset` reserve vertical headroom so the
    /// stroked line is never clipped at the peak or the trough. `referenceFloor`
    /// is the minimum full-scale value (e.g. logical core count for load) so a
    /// quiet machine reads as lightly loaded instead of scaling its small peak
    /// to the top.
    public static func points(history: [Double], size: CGSize, capacity: Int? = nil, topInset: CGFloat = 0, bottomInset: CGFloat = 0, referenceFloor: Double = 0) -> (points: [CGPoint], peak: Double) {
        guard !history.isEmpty else {
            return ([], 0)
        }

        let peak = max(max(history.max() ?? 0, referenceFloor), 0.01)
        let slots = max(capacity ?? history.count, history.count)
        let stepX = slots > 1 ? size.width / CGFloat(slots - 1) : 0
        let offset = slots - history.count
        let usableHeight = max(size.height - topInset - bottomInset, 0)

        let points = history.enumerated().map { index, value -> CGPoint in
            let normalized = max(value, 0) / peak
            return CGPoint(
                x: CGFloat(offset + index) * stepX,
                y: size.height - bottomInset - CGFloat(normalized) * usableHeight
            )
        }

        return (points, peak)
    }
}

public struct GraphBar: Equatable, Sendable {
    public let series: GraphSeries
    public let rect: CGRect

    public var colorName: String {
        series.colorName
    }
}

public enum GraphSeries: Equatable, Sendable {
    case cpuUser
    case cpuSystem
    case networkRx
    case networkTx

    public var colorName: String {
        switch self {
        case .cpuUser, .networkRx:
            "blue"
        case .cpuSystem, .networkTx:
            "red"
        }
    }
}

// MARK: - nettop parsing

public enum NettopParser {
    private struct Row {
        let name: String
        let rxBytes: Double
        let txBytes: Double
    }

    /// Parses the CSV produced by `nettop -P -x -L 2 -J bytes_in,bytes_out -s 1`.
    ///
    /// nettop emits one block per sample, each preceded by a header line
    /// containing "bytes_in"/"bytes_out". The byte counts are cumulative, so the
    /// per-second rate is the difference between the last two sample blocks
    /// divided by `interval`. Rows are `name.pid,bytes_in,bytes_out,`.
    public static func processes(from output: String, interval: TimeInterval) -> [NetworkProcess] {
        let safeInterval = max(interval, 0.001)
        let blocks = blocks(in: output)

        guard blocks.count >= 2 else {
            return []
        }

        let previous = blocks[blocks.count - 2]
        let latest = blocks[blocks.count - 1]

        // Keep every process (including idle ones) so the caller can show a
        // stable top-N list. Order by current rate, then by cumulative bytes,
        // then pid — deterministic, so idle rows don't shuffle between samples.
        let ranked = latest.map { pid, row -> (process: NetworkProcess, cumulative: Double) in
            let before = previous[pid]
            let rxDelta = max(row.rxBytes - (before?.rxBytes ?? row.rxBytes), 0)
            let txDelta = max(row.txBytes - (before?.txBytes ?? row.txBytes), 0)
            let process = NetworkProcess(
                id: pid,
                name: row.name,
                rxBytesPerSecond: rxDelta / safeInterval,
                txBytesPerSecond: txDelta / safeInterval
            )
            return (process, row.rxBytes + row.txBytes)
        }

        return ranked.sorted { lhs, rhs in
            let lhsRate = lhs.process.rxBytesPerSecond + lhs.process.txBytesPerSecond
            let rhsRate = rhs.process.rxBytesPerSecond + rhs.process.txBytesPerSecond
            if lhsRate != rhsRate { return lhsRate > rhsRate }
            if lhs.cumulative != rhs.cumulative { return lhs.cumulative > rhs.cumulative }
            return lhs.process.id < rhs.process.id
        }.map(\.process)
    }

    private static func blocks(in output: String) -> [[Int32: Row]] {
        var blocks: [[Int32: Row]] = []
        var current: [Int32: Row] = [:]
        var started = false

        func close() {
            if started {
                blocks.append(current)
                current = [:]
            }
        }

        for line in output.split(separator: "\n", omittingEmptySubsequences: true).map(String.init) {
            if line.contains("bytes_in") || line.contains("bytes_out") {
                close()
                started = true
                continue
            }
            guard started else {
                continue
            }

            let columns = line.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard columns.count >= 3 else {
                continue
            }

            let identifier = columns[0]
            guard let dotIndex = identifier.lastIndex(of: "."),
                  let pid = Int32(identifier[identifier.index(after: dotIndex)...]) else {
                continue
            }

            current[pid] = Row(
                name: String(identifier[..<dotIndex]),
                rxBytes: Double(columns[1]) ?? 0,
                txBytes: Double(columns[2]) ?? 0
            )
        }
        close()

        return blocks
    }
}

// MARK: - top parsing

public enum TopParser {
    /// Parses the output of `top -l 2 -o cpu -stats pid,cpu,command`. The second
    /// sample reports CPU usage over the sample interval (instantaneous, where
    /// 100% == one core), so we keep rows from the LAST header onward. Unlike
    /// per-process libproc calls, `top` sees every process (including system
    /// ones owned by other users). `excluding` drops specific pids — used to
    /// hide our own `top` invocation, which would otherwise rank in every sample.
    public static func processes(from output: String, limit: Int, excluding excludedPIDs: Set<Int32> = []) -> [CPUProcess] {
        let lines = output.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)

        guard let headerIndex = lines.lastIndex(where: { line in
            let upper = line.uppercased()
            return upper.contains("PID") && upper.contains("COMMAND")
        }) else {
            return []
        }

        var processes: [CPUProcess] = []
        for line in lines[(headerIndex + 1)...] {
            let columns = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard columns.count >= 3, let pid = Int32(columns[0]), let cpu = Double(columns[1]) else {
                continue
            }
            guard !excludedPIDs.contains(pid) else {
                continue
            }
            let name = columns[2...].joined(separator: " ")
            processes.append(CPUProcess(id: pid, name: name, cpuPercent: cpu))
        }

        return Array(processes.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(limit))
    }
}

// MARK: - Formatting

public enum StatFormatters {
    /// Locale-aware so the menu-bar load value renders with the user's decimal
    /// separator (e.g. "22,76" rather than "22.76").
    private static let loadFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.usesGroupingSeparator = false
        return formatter
    }()

    public static func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }

    public static func load(_ value: Double) -> String {
        loadFormatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    public static func cpuProcessPercent(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }

    public static func bytes(_ value: Double) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(max(value, 0)), countStyle: .binary)
    }

    public static func bytesPerSecond(_ value: Double) -> String {
        bytes(value) + "/s"
    }

    /// Locale-aware transfer rate such as "125,06 KB/s" (2 fraction digits) or
    /// "109 KB/s" (0 fraction digits) to match the reference panels.
    public static func rate(_ bytesPerSecond: Double, fractionDigits: Int) -> String {
        let scaled = scaledBytes(bytesPerSecond)
        let formatter = rateFormatter(fractionDigits: fractionDigits)
        let number = formatter.string(from: NSNumber(value: scaled.value)) ?? "0"
        return "\(number) \(scaled.unit)/s"
    }

    private static func scaledBytes(_ bytes: Double) -> (value: Double, unit: String) {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = max(bytes, 0)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return (value, units[index])
    }

    private static func rateFormatter(fractionDigits: Int) -> NumberFormatter {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.usesGroupingSeparator = false
        return formatter
    }

    public static func uptime(_ seconds: TimeInterval) -> String {
        guard seconds > 0 else {
            return "—"
        }

        let total = Int(seconds)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60

        func unit(_ value: Int, _ singular: String) -> String {
            "\(value) \(singular)\(value == 1 ? "" : "s")"
        }

        return [unit(days, "day"), unit(hours, "hour"), unit(minutes, "minute")].joined(separator: ", ")
    }
}

// MARK: - Array helpers

private extension Array {
    func suffixArray(_ maxLength: Int) -> [Element] {
        Array(suffix(maxLength))
    }
}

private extension Array where Element == Double {
    func value(at index: Int) -> Double {
        indices.contains(index) ? self[index] : 0
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
