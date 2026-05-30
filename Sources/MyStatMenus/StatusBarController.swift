import AppKit
import Combine
import MyStatMenusCore
import MyStatMenusUI
import SwiftUI

@MainActor
final class StatusBarController: NSObject {
    private let monitor: StatsMonitor
    private var cancellable: AnyCancellable?

    private var statusItems: [StatusItemKind: NSStatusItem] = [:]
    private var popovers: [StatusItemKind: NSPopover] = [:]
    private var popoverHosts: [StatusItemKind: NSHostingController<AnyView>] = [:]
    private var graphHosts: [StatusItemKind: PassthroughHostingView<AnyView>] = [:]

    init(monitor: StatsMonitor) {
        self.monitor = monitor
        super.init()

        configureItems()
        update(with: monitor.snapshot)

        cancellable = monitor.$snapshot.sink { [weak self] snapshot in
            self?.update(with: snapshot)
        }
    }

    // MARK: Setup

    private func configureItems() {
        for kind in StatusItemKind.allCases {
            let length = kind.fixedStatusItemLength ?? NSStatusItem.variableLength
            let item = NSStatusBar.system.statusItem(withLength: length)
            statusItems[kind] = item
            configureButton(item.button, for: kind)
            popovers[kind] = makePopover(for: kind)
        }
    }

    private func configureButton(_ button: NSStatusBarButton?, for kind: StatusItemKind) {
        guard let button else {
            return
        }

        button.tag = kind.tag
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.toolTip = kind.tooltip

        switch kind {
        case .cpuLoad:
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .cpuUtilization, .networkActivity:
            button.title = ""
            button.image = nil
            button.isBordered = false
            (button.cell as? NSButtonCell)?.highlightsBy = []

            let host = PassthroughHostingView(rootView: statusItemView(for: kind, snapshot: .empty))
            host.translatesAutoresizingMaskIntoConstraints = false
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            button.addSubview(host)
            NSLayoutConstraint.activate([
                host.leadingAnchor.constraint(equalTo: button.leadingAnchor),
                host.trailingAnchor.constraint(equalTo: button.trailingAnchor),
                host.topAnchor.constraint(equalTo: button.topAnchor, constant: 1),
                host.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -1)
            ])
            graphHosts[kind] = host
        }
    }

    private func makePopover(for kind: StatusItemKind) -> NSPopover {
        let host = NSHostingController(rootView: popoverView(for: kind, snapshot: .empty))
        host.sizingOptions = [.preferredContentSize]

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = host
        popoverHosts[kind] = host
        return popover
    }

    // MARK: Updates

    private func update(with snapshot: StatsSnapshot) {
        if let loadButton = statusItems[.cpuLoad]?.button {
            loadButton.title = StatFormatters.load(snapshot.cpuLoad)
        }

        for (kind, host) in graphHosts {
            host.rootView = statusItemView(for: kind, snapshot: snapshot)
            host.needsDisplay = true
        }

        // Refresh popover contents so any open popover updates live.
        for (kind, host) in popoverHosts {
            host.rootView = popoverView(for: kind, snapshot: snapshot)
        }
    }

    // MARK: Interaction

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard let kind = StatusItemKind(tag: sender.tag),
              let popover = popovers[kind] else {
            return
        }

        if popover.isShown {
            popover.performClose(sender)
            return
        }

        for other in popovers.values where other.isShown {
            other.performClose(sender)
        }

        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    // MARK: View builders

    private func statusItemView(for kind: StatusItemKind, snapshot: StatsSnapshot) -> AnyView {
        switch kind {
        case .cpuLoad:
            AnyView(EmptyView())
        case .cpuUtilization:
            AnyView(CPUGraphStatusItemView(snapshot: snapshot))
        case .networkActivity:
            AnyView(NetworkGraphStatusItemView(snapshot: snapshot))
        }
    }

    private func popoverView(for kind: StatusItemKind, snapshot: StatsSnapshot) -> AnyView {
        switch kind {
        case .cpuLoad:
            AnyView(CPULoadPopover(snapshot: snapshot))
        case .cpuUtilization:
            AnyView(CPUUtilizationPopover(snapshot: snapshot))
        case .networkActivity:
            AnyView(NetworkActivityPopover(snapshot: snapshot))
        }
    }
}

final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

private extension StatusItemKind {
    var tag: Int {
        switch self {
        case .cpuLoad: 0
        case .cpuUtilization: 1
        case .networkActivity: 2
        }
    }

    init?(tag: Int) {
        switch tag {
        case 0: self = .cpuLoad
        case 1: self = .cpuUtilization
        case 2: self = .networkActivity
        default: return nil
        }
    }

    var tooltip: String {
        switch self {
        case .cpuLoad: "CPU load"
        case .cpuUtilization: "CPU utilization"
        case .networkActivity: "Network activity"
        }
    }
}
