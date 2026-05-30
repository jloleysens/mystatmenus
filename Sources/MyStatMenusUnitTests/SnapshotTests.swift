import AppKit
import CoreGraphics
import Foundation
import MyStatMenusCore
import MyStatMenusUI
import SwiftUI

@MainActor
var snapshotTestCount = 0

/// A deterministic view rendered offscreen and compared against a committed
/// reference PNG. Independent of the live menu bar, wallpaper, or system
/// appearance because the data, size, and colour scheme are all fixed.
@MainActor
private struct SnapshotCase {
    let name: String
    let colorScheme: ColorScheme
    let view: AnyView
}

/// Fixed sample data shaped so every section of every panel renders something.
@MainActor
private func fixtureSnapshot() -> StatsSnapshot {
    let cpuUser = (0..<36).map { 0.15 + 0.25 * abs(sin(Double($0) / 4)) }
    let cpuSystem = (0..<36).map { 0.05 + 0.1 * abs(cos(Double($0) / 5)) }
    let rx = (0..<36).map { 200_000 + 1_500_000 * abs(sin(Double($0) / 3)) }
    let tx = (0..<36).map { 50_000 + 300_000 * abs(cos(Double($0) / 6)) }
    let load = (0..<36).map { 4.0 + 8.0 * abs(sin(Double($0) / 7)) }

    return StatsSnapshot(
        cpuLoad: 2.31,
        cpuUser: 0.25,
        cpuSystem: 0.10,
        networkRxBytesPerSecond: 128_062,
        networkTxBytesPerSecond: 9_500,
        cpuUserHistory: cpuUser,
        cpuSystemHistory: cpuSystem,
        networkRxHistory: rx,
        networkTxHistory: tx,
        cpuLoad5: 1.98,
        cpuLoad15: 1.74,
        cpuIdle: 0.65,
        uptimeSeconds: 2 * 86_400 + 3 * 3_600 + 42 * 60,
        publicIPv4: "95.99.76.196",
        localIPv4: "192.168.240.63",
        localIPv6: "fdbe:ccbb:27fb:4d63::757f",
        interfaces: [
            NetworkInterfaceInfo(id: "en0", name: "Wi-Fi", isConnected: true),
            NetworkInterfaceInfo(id: "en6", name: "USB 10/100/1000 LAN", isConnected: false),
            NetworkInterfaceInfo(id: "bridge0", name: "Thunderbolt Bridge", isConnected: false)
        ],
        loadHistory: load,
        topCPUProcesses: [
            CPUProcess(id: 1, name: "elastic-endpoint", cpuPercent: 113.4),
            CPUProcess(id: 2, name: "cmux", cpuPercent: 61.5),
            CPUProcess(id: 3, name: "WindowServer", cpuPercent: 59.4),
            CPUProcess(id: 4, name: "kernel_task", cpuPercent: 25.2),
            CPUProcess(id: 5, name: "Arc", cpuPercent: 20.5)
        ],
        topNetworkProcesses: [
            NetworkProcess(id: 1, name: "elastic-endpoint", rxBytesPerSecond: 549_000, txBytesPerSecond: 109_000),
            NetworkProcess(id: 2, name: "Slack", rxBytesPerSecond: 76_000, txBytesPerSecond: 9_000),
            NetworkProcess(id: 3, name: "Spotify", rxBytesPerSecond: 0, txBytesPerSecond: 0)
        ],
        coreCount: 10
    )
}

@MainActor
private func snapshotCases() -> [SnapshotCase] {
    let snapshot = fixtureSnapshot()
    var cases: [SnapshotCase] = []

    for scheme in [ColorScheme.light, .dark] {
        let suffix = scheme == .light ? "light" : "dark"
        cases.append(SnapshotCase(name: "cpu-graph-item-\(suffix)", colorScheme: scheme, view: AnyView(CPUGraphStatusItemView(snapshot: snapshot))))
        cases.append(SnapshotCase(name: "network-graph-item-\(suffix)", colorScheme: scheme, view: AnyView(NetworkGraphStatusItemView(snapshot: snapshot))))
        cases.append(SnapshotCase(name: "cpu-load-popover-\(suffix)", colorScheme: scheme, view: AnyView(CPULoadPopover(snapshot: snapshot))))
        cases.append(SnapshotCase(name: "cpu-utilization-popover-\(suffix)", colorScheme: scheme, view: AnyView(CPUUtilizationPopover(snapshot: snapshot))))
        cases.append(SnapshotCase(name: "network-popover-\(suffix)", colorScheme: scheme, view: AnyView(NetworkActivityPopover(snapshot: snapshot))))
    }

    // Selected (popover-open) state: the light highlight behind the item.
    cases.append(SnapshotCase(name: "cpu-graph-item-selected-dark", colorScheme: .dark, view: AnyView(CPUGraphStatusItemView(snapshot: snapshot, isSelected: true))))
    cases.append(SnapshotCase(name: "network-graph-item-selected-dark", colorScheme: .dark, view: AnyView(NetworkGraphStatusItemView(snapshot: snapshot, isSelected: true))))

    return cases
}

private var snapshotDirectory: URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // MyStatMenusUnitTests
        .deletingLastPathComponent() // Sources
        .deletingLastPathComponent() // package root
        .appendingPathComponent("Snapshots", isDirectory: true)
}

@MainActor
func runSnapshotTests(record: Bool) {
    let cases = snapshotCases()
    snapshotTestCount = cases.count

    try? FileManager.default.createDirectory(at: snapshotDirectory, withIntermediateDirectories: true)

    for snapshotCase in cases {
        let testName = "snapshot:\(snapshotCase.name)"
        guard let rendered = renderImage(snapshotCase) else {
            failures.append(TestFailure(name: testName, message: "failed to render view"))
            continue
        }

        let referenceURL = snapshotDirectory.appendingPathComponent("\(snapshotCase.name).png")

        guard !record, let reference = loadImage(at: referenceURL) else {
            writeImage(rendered, to: referenceURL)
            print("recorded baseline \(snapshotCase.name)")
            continue
        }

        let difference = meanPixelDifference(rendered, reference)
        let tolerance = 0.02
        expect(
            difference >= 0,
            "rendered/reference sizes differ for \(snapshotCase.name) (\(rendered.width)x\(rendered.height) vs \(reference.width)x\(reference.height))",
            testName: testName
        )
        expect(
            difference >= 0 && difference <= tolerance,
            "visual difference \(String(format: "%.4f", difference)) exceeds tolerance \(tolerance) for \(snapshotCase.name)",
            testName: testName
        )
    }
}

// MARK: - Rendering & image utilities

@MainActor
private func renderImage(_ snapshotCase: SnapshotCase) -> CGImage? {
    let content = snapshotCase.view
        .environment(\.colorScheme, snapshotCase.colorScheme)
        .background(snapshotCase.colorScheme == .dark ? Color.black : Color.white)

    let renderer = ImageRenderer(content: content)
    renderer.scale = 2
    renderer.colorMode = .nonLinear
    return renderer.cgImage
}

private func loadImage(at url: URL) -> CGImage? {
    guard let data = try? Data(contentsOf: url),
          let rep = NSBitmapImageRep(data: data) else {
        return nil
    }
    return rep.cgImage
}

private func writeImage(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: image.width, height: image.height)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        return
    }
    try? data.write(to: url)
}

/// Mean absolute per-channel difference (0...1). Returns -1 when sizes differ.
private func meanPixelDifference(_ lhs: CGImage, _ rhs: CGImage) -> Double {
    guard lhs.width == rhs.width, lhs.height == rhs.height else {
        return -1
    }
    guard let lhsBytes = rgbaBytes(lhs), let rhsBytes = rgbaBytes(rhs), lhsBytes.count == rhsBytes.count else {
        return -1
    }

    var total = 0.0
    for index in lhsBytes.indices {
        total += abs(Double(lhsBytes[index]) - Double(rhsBytes[index]))
    }
    return total / Double(lhsBytes.count) / 255.0
}

private func rgbaBytes(_ image: CGImage) -> [UInt8]? {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    guard let context = CGContext(
        data: &bytes,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        return nil
    }

    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return bytes
}
