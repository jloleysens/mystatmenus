import MyStatMenusCore
import SwiftUI

public extension GraphSeries {
    var color: Color {
        switch self {
        case .cpuUser, .networkRx:
            .blue
        case .cpuSystem, .networkTx:
            .red
        }
    }
}

/// Stacked CPU graph: blue user at the base, red system on top.
public struct CPUGraphView: View {
    let userHistory: [Double]
    let systemHistory: [Double]
    /// Fraction of the height kept clear at the top (0...1); peak reaches 1 - this.
    var headroomFraction: CGFloat = 0

    public init(userHistory: [Double], systemHistory: [Double], headroomFraction: CGFloat = 0) {
        self.userHistory = userHistory
        self.systemHistory = systemHistory
        self.headroomFraction = headroomFraction
    }

    public var body: some View {
        Canvas { context, size in
            let bars = CPUGraphLayout.bars(
                userHistory: userHistory,
                systemHistory: systemHistory,
                size: size,
                capacity: StatsConfiguration.maxHistorySamples,
                topInset: size.height * headroomFraction
            )
            for bar in bars {
                context.fill(Path(bar.rect), with: .color(bar.series.color.opacity(0.9)))
            }
        }
    }
}

/// Bi-directional network graph: red upload above the centre line, blue
/// download below it.
public struct NetworkGraphView: View {
    let rxHistory: [Double]
    let txHistory: [Double]
    /// Fraction of the height kept clear at the top and bottom (0...1).
    var headroomFraction: CGFloat = 0
    /// Minimum full-scale throughput in bytes/sec (quiet traffic reads low).
    var referenceFloor: Double = 0

    public init(rxHistory: [Double], txHistory: [Double], headroomFraction: CGFloat = 0, referenceFloor: Double = 0) {
        self.rxHistory = rxHistory
        self.txHistory = txHistory
        self.headroomFraction = headroomFraction
        self.referenceFloor = referenceFloor
    }

    public var body: some View {
        Canvas { context, size in
            let midY = size.height / 2
            var centerLine = Path()
            centerLine.move(to: CGPoint(x: 0, y: midY))
            centerLine.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(centerLine, with: .color(.primary.opacity(0.18)), lineWidth: 1)

            let bars = NetworkGraphLayout.bars(
                rxHistory: rxHistory,
                txHistory: txHistory,
                size: size,
                capacity: StatsConfiguration.maxHistorySamples,
                inset: size.height * headroomFraction,
                referenceFloor: referenceFloor
            )
            for bar in bars {
                context.fill(Path(bar.rect), with: .color(bar.series.color.opacity(0.9)))
            }
        }
    }
}

/// Peak-scaled filled area line for the load-average panel.
public struct LoadGraphView: View {
    let history: [Double]
    var tint: Color = .blue
    /// Fraction of the height kept clear at the top (0...1); peak reaches 1 - this.
    var headroomFraction: CGFloat = 0
    /// Minimum full-scale load (e.g. logical core count) so a quiet machine reads low.
    var referenceFloor: Double = 0

    public init(history: [Double], tint: Color = .blue, headroomFraction: CGFloat = 0, referenceFloor: Double = 0) {
        self.history = history
        self.tint = tint
        self.headroomFraction = headroomFraction
        self.referenceFloor = referenceFloor
    }

    public var body: some View {
        Canvas { context, size in
            let layout = LoadGraphLayout.points(
                history: history,
                size: size,
                capacity: StatsConfiguration.maxHistorySamples,
                topInset: size.height * headroomFraction,
                bottomInset: 0,
                referenceFloor: referenceFloor
            )
            guard layout.points.count > 1 else {
                return
            }

            var line = Path()
            line.addLines(layout.points)

            var fill = line
            fill.addLine(to: CGPoint(x: layout.points.last!.x, y: size.height))
            fill.addLine(to: CGPoint(x: layout.points.first!.x, y: size.height))
            fill.closeSubpath()

            context.fill(fill, with: .color(tint.opacity(0.25)))
            context.stroke(line, with: .color(tint), lineWidth: 1.5)
        }
    }
}

// MARK: - Shared panel building blocks

/// Centered, uppercase, blue section title like the reference panels.
public struct SectionHeader: View {
    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(.tint)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
    }
}

/// A label on the left and a monospaced value on the right.
public struct StatRow: View {
    let label: String
    let value: String
    var labelColor: Color = .primary
    var swatch: Color?

    public init(label: String, value: String, labelColor: Color = .primary, swatch: Color? = nil) {
        self.label = label
        self.value = value
        self.labelColor = labelColor
        self.swatch = swatch
    }

    public var body: some View {
        HStack(spacing: 6) {
            if let swatch {
                RoundedRectangle(cornerRadius: 2)
                    .fill(swatch)
                    .frame(width: 9, height: 9)
            }
            Text(label)
                .foregroundStyle(labelColor)
            Spacer(minLength: 8)
            Text(value)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 12))
    }
}

public struct MenuFooterView: View {
    public init() {}

    public var body: some View {
        Divider()
        Button("Quit MyStatMenus") {
            NSApp.terminate(nil)
        }
        .buttonStyle(.borderless)
        .keyboardShortcut("q")
        .frame(maxWidth: .infinity)
    }
}
