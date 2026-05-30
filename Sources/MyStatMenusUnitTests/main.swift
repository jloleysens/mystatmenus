import CoreGraphics
import Foundation
import MyStatMenusCore

struct TestFailure {
    let name: String
    let message: String
}

var failures: [TestFailure] = []

@MainActor
func expect(_ condition: @autoclosure () -> Bool, _ message: String, testName: String) {
    if !condition() {
        failures.append(TestFailure(name: testName, message: message))
    }
}

@MainActor
func testSamplesEverySecondAndUpdatesVisualsEveryFiveSeconds() {
    let testName = #function
    expect(StatsConfiguration.sampleIntervalSeconds == 1, "expected metrics to be sampled every second", testName: testName)
    expect(StatsConfiguration.visualUpdateIntervalSeconds == 5, "expected visuals to update every 5 seconds", testName: testName)
    expect(StatsConfiguration.samplesPerVisualUpdate == 5, "expected five samples per visual update", testName: testName)
}

@MainActor
func testThreeSeparateStatusItemsAreConfigured() {
    let testName = #function
    expect(StatusItemKind.allCases == [.cpuLoad, .cpuUtilization, .networkActivity], "expected three separate status items", testName: testName)
}

@MainActor
func testCompactStatusItemIndicatorsAreConfigured() {
    let testName = #function
    expect(StatusItemKind.cpuUtilization.leadingIndicatorLines == ["C", "P", "U"], "expected vertical CPU indicator", testName: testName)
    expect(StatusItemKind.networkActivity.leadingIndicatorLines == ["↑", "↓"], "expected up/down network indicator", testName: testName)
    expect(StatusItemKind.cpuUtilization.fixedStatusItemLength == 56, "expected compact CPU graph width", testName: testName)
    expect(StatusItemKind.networkActivity.fixedStatusItemLength == 54, "expected compact network graph width", testName: testName)
}

@MainActor
func testSnapshotKeepsBoundedHistoryForAllGraphSeries() {
    let testName = #function
    var snapshot = StatsSnapshot.empty

    for index in 0..<40 {
        snapshot = snapshot.appending(
            StatReading(
                cpuLoad: Double(index),
                cpuUser: Double(index) / 100,
                cpuSystem: Double(index) / 200,
                networkRxBytesPerSecond: Double(index * 10),
                networkTxBytesPerSecond: Double(index * 20)
            ),
            maxSamples: StatsConfiguration.maxHistorySamples
        )
    }

    expect(snapshot.cpuUserHistory.count == 36, "expected 36 user CPU samples", testName: testName)
    expect(snapshot.cpuSystemHistory.count == 36, "expected 36 system CPU samples", testName: testName)
    expect(snapshot.networkRxHistory.count == 36, "expected 36 network rx samples", testName: testName)
    expect(snapshot.networkTxHistory.count == 36, "expected 36 network tx samples", testName: testName)
    expect(snapshot.loadHistory.count == 36, "expected 36 load samples", testName: testName)
    expect(snapshot.cpuUserHistory.first == 0.04, "expected old CPU user samples to be trimmed", testName: testName)
    expect(snapshot.cpuUserHistory.last == 0.39, "expected latest CPU user sample to be retained", testName: testName)
    expect(snapshot.loadHistory.last == 39, "expected latest load sample to be retained", testName: testName)
}

@MainActor
func testSnapshotTracksIdleLoadAndUptime() {
    let testName = #function
    let snapshot = StatsSnapshot.empty.appending(
        StatReading(
            cpuLoad: 1.5,
            cpuUser: 0.2,
            cpuSystem: 0.1,
            networkRxBytesPerSecond: 0,
            networkTxBytesPerSecond: 0,
            cpuLoad5: 2.5,
            cpuLoad15: 3.5,
            cpuIdle: 0.7,
            uptimeSeconds: 120,
            localIPv4: "192.168.0.2"
        ),
        maxSamples: StatsConfiguration.maxHistorySamples
    )

    expect(snapshot.cpuLoad == 1.5, "expected load1 carried", testName: testName)
    expect(snapshot.cpuLoad5 == 2.5, "expected load5 carried", testName: testName)
    expect(snapshot.cpuLoad15 == 3.5, "expected load15 carried", testName: testName)
    expect(snapshot.cpuIdle == 0.7, "expected idle carried", testName: testName)
    expect(snapshot.uptimeSeconds == 120, "expected uptime carried", testName: testName)
    expect(snapshot.localIPv4 == "192.168.0.2", "expected local IPv4 carried", testName: testName)
    expect(snapshot.loadHistory.last == 1.5, "expected load history to track load1", testName: testName)
}

@MainActor
func testCPUGraphStacksRedSystemAboveBlueUser() {
    let testName = #function
    let bars = CPUGraphLayout.bars(
        userHistory: [0.25],
        systemHistory: [0.50],
        size: CGSize(width: 10, height: 20)
    )

    expect(bars.count == 2, "expected one user bar and one system bar", testName: testName)
    expect(bars[0].series == .cpuUser, "expected user bar to draw first", testName: testName)
    expect(bars[0].colorName == "blue", "expected user CPU to be blue", testName: testName)
    expect(bars[0].rect == CGRect(x: 0, y: 15, width: 10, height: 5), "expected user CPU at bottom", testName: testName)
    expect(bars[1].series == .cpuSystem, "expected system bar to draw second", testName: testName)
    expect(bars[1].colorName == "red", "expected system CPU to be red", testName: testName)
    expect(bars[1].rect == CGRect(x: 0, y: 5, width: 10, height: 10), "expected system CPU stacked above user", testName: testName)
}

@MainActor
func testCPUGraphClampsCombinedUtilizationToGraphHeight() {
    let testName = #function
    let bars = CPUGraphLayout.bars(
        userHistory: [0.80],
        systemHistory: [0.50],
        size: CGSize(width: 10, height: 20)
    )

    expect(bars[0].rect == CGRect(x: 0, y: 4, width: 10, height: 16), "expected unclamped user bar", testName: testName)
    expect(bars[1].rect == CGRect(x: 0, y: 0, width: 10, height: 4), "expected system bar to fit remaining height", testName: testName)
}

@MainActor
func testNetworkGraphDrawsRedTxUpAndBlueRxDown() {
    let testName = #function
    let bars = NetworkGraphLayout.bars(
        rxHistory: [100],
        txHistory: [50],
        size: CGSize(width: 10, height: 20)
    )

    expect(bars.count == 2, "expected one tx bar and one rx bar", testName: testName)
    expect(bars[0].series == .networkTx, "expected tx bar to draw first", testName: testName)
    expect(bars[0].colorName == "red", "expected tx (upload) to be red", testName: testName)
    expect(bars[0].rect == CGRect(x: 0, y: 5, width: 10, height: 5), "expected tx to draw upward", testName: testName)
    expect(bars[1].series == .networkRx, "expected rx bar to draw second", testName: testName)
    expect(bars[1].colorName == "blue", "expected rx (download) to be blue", testName: testName)
    expect(bars[1].rect == CGRect(x: 0, y: 10, width: 10, height: 10), "expected rx to draw downward", testName: testName)
}

@MainActor
func testLoadGraphLayoutScalesToPeak() {
    let testName = #function
    let layout = LoadGraphLayout.points(history: [1, 2, 4], size: CGSize(width: 100, height: 20))

    expect(layout.peak == 4, "expected peak to be the max sample", testName: testName)
    expect(layout.points.count == 3, "expected one point per sample", testName: testName)
    expect(layout.points[0] == CGPoint(x: 0, y: 15), "expected smallest value near the bottom", testName: testName)
    expect(layout.points[1] == CGPoint(x: 50, y: 10), "expected mid value mid-height", testName: testName)
    expect(layout.points[2] == CGPoint(x: 100, y: 0), "expected peak value at the top", testName: testName)
}

@MainActor
func testUptimeFormatter() {
    let testName = #function
    expect(StatFormatters.uptime(0) == "—", "expected dash for zero uptime", testName: testName)
    expect(StatFormatters.uptime(90_061) == "1 day, 1 hour, 1 minute", "expected singular units", testName: testName)
    expect(StatFormatters.uptime(2 * 86_400 + 3 * 3_600 + 42 * 60) == "2 days, 3 hours, 42 minutes", "expected plural units", testName: testName)
}

@MainActor
func testRateFormatterUsesBinaryUnits() {
    let testName = #function
    expect(StatFormatters.rate(0, fractionDigits: 0) == "0 B/s", "expected zero bytes", testName: testName)
    expect(StatFormatters.rate(1024, fractionDigits: 0) == "1 KB/s", "expected KB scaling", testName: testName)
    expect(StatFormatters.rate(1024 * 1024, fractionDigits: 0) == "1 MB/s", "expected MB scaling", testName: testName)
}

@MainActor
func testNettopParserComputesRatesFromBlockDelta() {
    let testName = #function
    let output = """
    ,bytes_in,bytes_out,
    foo.10,100,200,
    bar.20,0,0,
    ,bytes_in,bytes_out,
    foo.10,1100,700,
    bar.20,50,0,
    baz.30,999,999,
    """

    let processes = NettopParser.processes(from: output, interval: 1)

    // Idle processes are kept (rate 0) so the caller can show a stable top-N;
    // ordering is by current rate, then cumulative bytes, then pid.
    expect(processes.count == 3, "expected all processes retained, including idle ones", testName: testName)
    expect(processes[0].name == "foo", "expected highest-traffic process first", testName: testName)
    expect(processes[0].id == 10, "expected pid parsed from name.pid", testName: testName)
    expect(processes[0].rxBytesPerSecond == 1000, "expected rx delta divided by interval", testName: testName)
    expect(processes[0].txBytesPerSecond == 500, "expected tx delta divided by interval", testName: testName)
    expect(processes[1].name == "bar", "expected second-highest next", testName: testName)
    expect(processes[1].rxBytesPerSecond == 50, "expected bar rx delta", testName: testName)
    expect(processes[2].name == "baz", "expected idle process (latest-only) retained last", testName: testName)
    expect(processes[2].rxBytesPerSecond == 0 && processes[2].txBytesPerSecond == 0, "expected idle process at zero rate", testName: testName)
}

@MainActor
func testTopParserReadsSecondSampleAndKeepsTopN() {
    let testName = #function
    let output = """
    Processes: 700 total
    Load Avg: 2.00
    CPU usage: 10% user
    PID    CPU   COMMAND
    1      99.0  firstsample
    Processes: 700 total
    Load Avg: 2.00
    CPU usage: 10% user
    PID    CPU   COMMAND
    123    150.2 WindowServer
    77     8.0   Google Chrome
    99     12.5  cmux
    1      0.0   launchd
    """

    let processes = TopParser.processes(from: output, limit: 3)

    expect(processes.count == 3, "expected the top 3 from the last sample", testName: testName)
    expect(processes[0].name == "WindowServer", "expected highest-CPU (incl. system) process first", testName: testName)
    expect(processes[0].id == 123, "expected pid parsed", testName: testName)
    expect(processes[0].cpuPercent == 150.2, "expected per-core CPU parsed", testName: testName)
    expect(processes[1].name == "cmux", "expected ordering by CPU", testName: testName)
    expect(processes[2].name == "Google Chrome", "expected command with spaces preserved", testName: testName)
    expect(!processes.contains { $0.name == "firstsample" }, "expected the first (since-boot) sample to be ignored", testName: testName)

    // Excluding our own `top` pid keeps it out of the list.
    let excluded = TopParser.processes(from: output, limit: 3, excluding: [123])
    expect(!excluded.contains { $0.id == 123 }, "expected the excluded pid (our own top) to be filtered out", testName: testName)
    expect(excluded.first?.name == "cmux", "expected the next process to take the top slot", testName: testName)
}

@MainActor
func testMergingUpdatesExpensiveFieldsAndIsCarriedForward() {
    let testName = #function
    let merged = StatsSnapshot.empty.merging(
        topCPUProcesses: [CPUProcess(id: 1, name: "x", cpuPercent: 50)],
        topNetworkProcesses: [NetworkProcess(id: 2, name: "y", rxBytesPerSecond: 10, txBytesPerSecond: 20)],
        publicIPv4: "1.2.3.4"
    )

    expect(merged.topCPUProcesses.count == 1, "expected CPU processes merged", testName: testName)
    expect(merged.topNetworkProcesses.count == 1, "expected network processes merged", testName: testName)
    expect(merged.publicIPv4 == "1.2.3.4", "expected public IP merged", testName: testName)

    let next = merged.appending(
        StatReading(cpuLoad: 1, cpuUser: 0, cpuSystem: 0, networkRxBytesPerSecond: 0, networkTxBytesPerSecond: 0),
        maxSamples: StatsConfiguration.maxHistorySamples
    )

    expect(next.topCPUProcesses.count == 1, "expected CPU processes carried across cheap samples", testName: testName)
    expect(next.topNetworkProcesses.count == 1, "expected network processes carried across cheap samples", testName: testName)
    expect(next.publicIPv4 == "1.2.3.4", "expected public IP carried across cheap samples", testName: testName)
}

@MainActor
func testNetworkReferenceFloorKeepsQuietTrafficLow() {
    let testName = #function
    let floor = 1_048_576.0
    let withFloor = NetworkGraphLayout.bars(
        rxHistory: [100_000],
        txHistory: [0],
        size: CGSize(width: 10, height: 20),
        referenceFloor: floor
    )
    let withoutFloor = NetworkGraphLayout.bars(
        rxHistory: [100_000],
        txHistory: [0],
        size: CGSize(width: 10, height: 20)
    )

    let quietRx = withFloor.first { $0.series == .networkRx }?.rect.height ?? -1
    let amplifiedRx = withoutFloor.first { $0.series == .networkRx }?.rect.height ?? -1

    expect(quietRx > 0 && quietRx < 1.5, "expected sub-floor traffic to render small (was \(quietRx))", testName: testName)
    expect(amplifiedRx > 9, "expected no-floor normalization to fill the half height", testName: testName)
}

@MainActor
func testLoadReferenceFloorKeepsQuietMachineLow() {
    let testName = #function
    let layout = LoadGraphLayout.points(
        history: [1.0],
        size: CGSize(width: 100, height: 20),
        referenceFloor: 10
    )

    expect(layout.peak == 10, "expected the core-count floor to set the scale", testName: testName)
    expect(layout.points.first.map { $0.y > 16 } ?? false, "expected a load of 1 on 10 cores to sit near the bottom", testName: testName)
}

@MainActor
func testGraphHeadroomReservesTopSpace() {
    let testName = #function
    let bars = CPUGraphLayout.bars(
        userHistory: [1.0],
        systemHistory: [0],
        size: CGSize(width: 10, height: 20),
        topInset: 4
    )

    let userBar = bars.first { $0.series == .cpuUser }
    expect(userBar?.rect.minY == 4, "expected a saturated bar to stop at the top inset, not the edge", testName: testName)
}

let logicTests: [@MainActor () -> Void] = [
    testSamplesEverySecondAndUpdatesVisualsEveryFiveSeconds,
    testThreeSeparateStatusItemsAreConfigured,
    testCompactStatusItemIndicatorsAreConfigured,
    testSnapshotKeepsBoundedHistoryForAllGraphSeries,
    testSnapshotTracksIdleLoadAndUptime,
    testCPUGraphStacksRedSystemAboveBlueUser,
    testCPUGraphClampsCombinedUtilizationToGraphHeight,
    testNetworkGraphDrawsRedTxUpAndBlueRxDown,
    testLoadGraphLayoutScalesToPeak,
    testUptimeFormatter,
    testRateFormatterUsesBinaryUnits,
    testNettopParserComputesRatesFromBlockDelta,
    testTopParserReadsSecondSampleAndKeepsTopN,
    testMergingUpdatesExpensiveFieldsAndIsCarriedForward,
    testNetworkReferenceFloorKeepsQuietTrafficLow,
    testLoadReferenceFloorKeepsQuietMachineLow,
    testGraphHeadroomReservesTopSpace
]

@MainActor
func runAllTests() {
    for test in logicTests {
        test()
    }
    runSnapshotTests(record: ProcessInfo.processInfo.environment["RECORD_SNAPSHOTS"] != nil)

    let total = logicTests.count + snapshotTestCount
    if failures.isEmpty {
        print("All \(total) MyStatMenus unit tests passed.")
    } else {
        for failure in failures {
            print("FAILED \(failure.name): \(failure.message)")
        }
        exit(1)
    }
}

runAllTests()
