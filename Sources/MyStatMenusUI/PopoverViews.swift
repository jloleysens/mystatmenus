import MyStatMenusCore
import SwiftUI

public enum PopoverMetrics {
    public static let width: CGFloat = 264
    /// Fraction of each dropdown graph's height kept clear above the peak
    /// (peak reaches 90% of the height).
    static let graphHeadroom: CGFloat = 0.10
    /// Network throughput that counts as "a lot" — the minimum full-scale value
    /// so quiet traffic reads proportionally low rather than filling the graph.
    static let networkFullScaleBytesPerSecond: Double = 1024 * 1024
}

private extension Color {
    static let idle = Color.secondary
    static let load1 = Color.blue
    static let load5 = Color.red
    static let load15 = Color.gray
}

// MARK: - CPU load

public struct CPULoadPopover: View {
    let snapshot: StatsSnapshot

    public init(snapshot: StatsSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LoadAverageSection(snapshot: snapshot)
            Divider()
            UptimeSection(snapshot: snapshot)
            MenuFooterView()
        }
        .padding(10)
        .frame(width: PopoverMetrics.width)
    }
}

// MARK: - CPU utilization

public struct CPUUtilizationPopover: View {
    let snapshot: StatsSnapshot

    public init(snapshot: StatsSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("CPU")
            CPUGraphView(
                userHistory: snapshot.cpuUserHistory,
                systemHistory: snapshot.cpuSystemHistory,
                headroomFraction: PopoverMetrics.graphHeadroom
            )
            .frame(height: 56)
            .background(.quaternary.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            StatRow(label: "User", value: StatFormatters.percent(snapshot.cpuUser), swatch: .blue)
            StatRow(label: "System", value: StatFormatters.percent(snapshot.cpuSystem), swatch: .red)
            StatRow(label: "Idle", value: StatFormatters.percent(snapshot.cpuIdle), swatch: .idle)

            Divider()
            SectionHeader("Processes")
            ProcessList(processes: snapshot.topCPUProcesses)

            Divider()
            LoadAverageSection(snapshot: snapshot)
            UptimeSection(snapshot: snapshot)
            MenuFooterView()
        }
        .padding(10)
        .frame(width: PopoverMetrics.width)
    }
}

// MARK: - Network

public struct NetworkActivityPopover: View {
    let snapshot: StatsSnapshot

    public init(snapshot: StatsSnapshot) {
        self.snapshot = snapshot
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Network")
            StatRow(label: "Public IP", value: snapshot.publicIPv4 ?? "—")
            StatRow(label: "Local IPv4", value: snapshot.localIPv4 ?? "—")
            StatRow(label: "Local IPv6", value: snapshot.localIPv6 ?? "—")

            NetworkGraphView(
                rxHistory: snapshot.networkRxHistory,
                txHistory: snapshot.networkTxHistory,
                headroomFraction: PopoverMetrics.graphHeadroom,
                referenceFloor: PopoverMetrics.networkFullScaleBytesPerSecond
            )
            .frame(height: 56)
            .background(.quaternary.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 4))

            StatRow(
                label: "Peak ↑",
                value: StatFormatters.rate(snapshot.networkTxHistory.max() ?? 0, fractionDigits: 0),
                swatch: .red
            )
            StatRow(
                label: "Peak ↓",
                value: StatFormatters.rate(snapshot.networkRxHistory.max() ?? 0, fractionDigits: 0),
                swatch: .blue
            )

            HStack {
                Label(StatFormatters.rate(snapshot.networkTxBytesPerSecond, fractionDigits: 2), systemImage: "arrow.up")
                    .foregroundStyle(.red)
                Spacer()
                Label(StatFormatters.rate(snapshot.networkRxBytesPerSecond, fractionDigits: 2), systemImage: "arrow.down")
                    .foregroundStyle(.blue)
            }
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()

            Divider()
            SectionHeader("Interfaces")
            InterfaceList(interfaces: snapshot.interfaces)

            Divider()
            SectionHeader("Processes")
            NetworkProcessList(processes: snapshot.topNetworkProcesses)

            MenuFooterView()
        }
        .padding(10)
        .frame(width: PopoverMetrics.width)
    }
}

// MARK: - Shared sections

struct LoadAverageSection: View {
    let snapshot: StatsSnapshot

    var body: some View {
        let peak = snapshot.loadHistory.max() ?? 0
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader("Load Average")
            LoadGraphView(
                history: snapshot.loadHistory,
                headroomFraction: PopoverMetrics.graphHeadroom,
                referenceFloor: Double(max(snapshot.coreCount, 1))
            )
            .frame(height: 44)
                .background(.quaternary.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text("Peak Load: \(StatFormatters.load(peak))")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            HStack(spacing: 0) {
                LoadValue(value: snapshot.cpuLoad, color: .blue)
                Spacer()
                LoadValue(value: snapshot.cpuLoad5, color: .red)
                Spacer()
                LoadValue(value: snapshot.cpuLoad15, color: .gray)
            }
        }
    }
}

struct LoadValue: View {
    let value: Double
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 9, height: 9)
            Text(StatFormatters.load(value))
                .font(.system(size: 12))
                .monospacedDigit()
        }
    }
}

struct UptimeSection: View {
    let snapshot: StatsSnapshot

    var body: some View {
        VStack(spacing: 2) {
            SectionHeader("Uptime")
            Text(StatFormatters.uptime(snapshot.uptimeSeconds))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }
}

struct ProcessList: View {
    let processes: [CPUProcess]

    var body: some View {
        if processes.isEmpty {
            PlaceholderRow()
        } else {
            VStack(spacing: 4) {
                ForEach(processes) { process in
                    HStack(spacing: 8) {
                        Text(process.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(StatFormatters.cpuProcessPercent(process.cpuPercent))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 12))
                }
            }
        }
    }
}

struct NetworkProcessList: View {
    let processes: [NetworkProcess]

    var body: some View {
        if processes.isEmpty {
            PlaceholderRow()
        } else {
            VStack(spacing: 4) {
                ForEach(processes) { process in
                    HStack(spacing: 8) {
                        Text(process.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(StatFormatters.rate(process.txBytesPerSecond, fractionDigits: 0))
                            .foregroundStyle(.red)
                        Text(StatFormatters.rate(process.rxBytesPerSecond, fractionDigits: 0))
                            .foregroundStyle(.blue)
                    }
                    .font(.system(size: 11))
                    .monospacedDigit()
                }
            }
        }
    }
}

struct InterfaceList: View {
    let interfaces: [NetworkInterfaceInfo]

    var body: some View {
        if interfaces.isEmpty {
            PlaceholderRow()
        } else {
            VStack(spacing: 4) {
                ForEach(interfaces) { interface in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(interface.isConnected ? Color.green : Color.secondary.opacity(0.4))
                            .frame(width: 8, height: 8)
                        Text(interface.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(interface.isConnected ? "Connected" : "Not connected")
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 12))
                }
            }
        }
    }
}

struct PlaceholderRow: View {
    var body: some View {
        Text("Sampling…")
            .font(.system(size: 12))
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
