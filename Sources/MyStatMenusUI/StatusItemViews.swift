import MyStatMenusCore
import SwiftUI

/// The numeric CPU-load value shown directly in the menu bar (e.g. "22,76").
public struct CPULoadStatusItemView: View {
    let snapshot: StatsSnapshot
    var isSelected: Bool = false

    public init(snapshot: StatsSnapshot, isSelected: Bool = false) {
        self.snapshot = snapshot
        self.isSelected = isSelected
    }

    public var body: some View {
        Text(StatFormatters.load(snapshot.cpuLoad))
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .padding(.horizontal, 5)
            .frame(height: 18)
            .modifier(StatusItemSelection(isSelected: isSelected))
            .contentShape(Rectangle())
    }
}

/// Light rounded highlight drawn behind a status item while its popover is
/// open — matching the selection other menu-bar items show (instead of the
/// button's dark default press fill).
struct StatusItemSelection: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content.background {
            if isSelected {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white.opacity(0.28))
            }
        }
    }
}

/// Vertical "CPU" label + the stacked user/system mini graph.
public struct CPUGraphStatusItemView: View {
    let snapshot: StatsSnapshot
    var isSelected: Bool = false

    public init(snapshot: StatsSnapshot, isSelected: Bool = false) {
        self.snapshot = snapshot
        self.isSelected = isSelected
    }

    public var body: some View {
        HStack(spacing: 3) {
            CPUIndicatorView()
            CPUGraphView(
                userHistory: snapshot.cpuUserHistory,
                systemHistory: snapshot.cpuSystemHistory
            )
            .frame(width: 42, height: 18)
        }
        .frame(width: StatusItemKind.cpuUtilization.fixedStatusItemLength, height: 18)
        .modifier(StatusItemSelection(isSelected: isSelected))
        .contentShape(Rectangle())
    }
}

/// Diagonal up/down network arrows + the bi-directional activity mini graph.
public struct NetworkGraphStatusItemView: View {
    let snapshot: StatsSnapshot
    var isSelected: Bool = false

    public init(snapshot: StatsSnapshot, isSelected: Bool = false) {
        self.snapshot = snapshot
        self.isSelected = isSelected
    }

    public var body: some View {
        HStack(spacing: 3) {
            NetworkIndicatorView()
            NetworkGraphView(
                rxHistory: snapshot.networkRxHistory,
                txHistory: snapshot.networkTxHistory
            )
            .frame(width: 42, height: 18)
        }
        .frame(width: StatusItemKind.networkActivity.fixedStatusItemLength, height: 18)
        .modifier(StatusItemSelection(isSelected: isSelected))
        .contentShape(Rectangle())
    }
}

struct CPUIndicatorView: View {
    var body: some View {
        VStack(spacing: -2) {
            ForEach(StatusItemKind.cpuUtilization.leadingIndicatorLines, id: \.self) { letter in
                Text(letter)
            }
        }
        .font(.system(size: 5.5, weight: .semibold, design: .monospaced))
        // Use the primary label colour so it adapts to the menu-bar appearance
        // (light text on a dark menu bar) instead of the dim secondary grey.
        .foregroundStyle(.primary)
        .frame(width: 8, height: 18)
    }
}

/// Two parallel diagonal arrows — red up (upload) and blue down (download), to
/// match the ↑ red / ↓ blue legend.
struct NetworkIndicatorView: View {
    var body: some View {
        Image(systemName: "arrow.up.arrow.down")
            .font(.system(size: 11, weight: .bold))
            .symbolRenderingMode(.palette)
            .foregroundStyle(.red, .blue)
            .rotationEffect(.degrees(45))
            .frame(width: 12, height: 18)
    }
}
