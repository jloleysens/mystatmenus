import AppKit
import Combine
import MyStatMenusCore
import MyStatMenusUI
import ObjectiveC.runtime
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let monitor: StatsMonitor
    private var cancellable: AnyCancellable?

    private var statusItems: [StatusItemKind: NSStatusItem] = [:]
    private var popovers: [StatusItemKind: NSPopover] = [:]
    private var popoverHosts: [StatusItemKind: NSHostingController<AnyView>] = [:]
    private var itemHosts: [StatusItemKind: PassthroughHostingView<AnyView>] = [:]
    private var selectedKind: StatusItemKind?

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
            // The load item has no fixed width; size it to its content in update().
            let length = kind.fixedStatusItemLength ?? 44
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

        // Swap in a button that draws nothing itself — no AppKit dark press
        // highlight. All content and the light selection are rendered by the
        // hosted SwiftUI view below.
        object_setClass(button, NonHighlightingStatusBarButton.self)

        button.tag = kind.tag
        button.target = self
        button.action = #selector(togglePopover(_:))
        button.toolTip = kind.tooltip
        button.title = ""
        button.image = nil
        button.isBordered = false

        let host = PassthroughHostingView(rootView: statusItemView(for: kind, snapshot: .empty))
        host.translatesAutoresizingMaskIntoConstraints = false
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        button.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            host.topAnchor.constraint(equalTo: button.topAnchor),
            host.bottomAnchor.constraint(equalTo: button.bottomAnchor)
        ])
        itemHosts[kind] = host
    }

    private func makePopover(for kind: StatusItemKind) -> NSPopover {
        let host = NSHostingController(rootView: popoverView(for: kind, snapshot: .empty))
        host.sizingOptions = [.preferredContentSize]

        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = host
        popoverHosts[kind] = host
        return popover
    }

    // MARK: Updates

    private func update(with snapshot: StatsSnapshot) {
        for (kind, host) in itemHosts {
            host.rootView = statusItemView(for: kind, snapshot: snapshot)
            host.needsDisplay = true
        }

        // Size the variable-width load item to fit its number.
        if let host = itemHosts[.cpuLoad] {
            statusItems[.cpuLoad]?.length = max(host.fittingSize.width, 32)
        }

        // Refresh popover contents so any open popover updates live.
        for (kind, host) in popoverHosts {
            guard popovers[kind]?.isShown == true else {
                continue
            }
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
        // Light "selected" highlight (like other menu items) while open.
        selectedKind = kind
        updateProcessSampling()
        update(with: monitor.snapshot)
    }

    // Drop the selection highlight when a popover closes (including transient
    // dismissal by clicking elsewhere).
    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover else {
            return
        }
        for (kind, popover) in popovers where popover === closed && selectedKind == kind {
            selectedKind = nil
        }
        updateProcessSampling()
        update(with: monitor.snapshot)
    }

    private func updateProcessSampling() {
        let needsProcesses = popovers[.cpuUtilization]?.isShown == true || popovers[.networkActivity]?.isShown == true
        monitor.setProcessSamplingEnabled(needsProcesses)
    }

    // MARK: View builders

    private func statusItemView(for kind: StatusItemKind, snapshot: StatsSnapshot) -> AnyView {
        switch kind {
        case .cpuLoad:
            AnyView(CPULoadStatusItemView(snapshot: snapshot, isSelected: selectedKind == .cpuLoad))
        case .cpuUtilization:
            AnyView(CPUGraphStatusItemView(snapshot: snapshot, isSelected: selectedKind == .cpuUtilization))
        case .networkActivity:
            AnyView(NetworkGraphStatusItemView(snapshot: snapshot, isSelected: selectedKind == .networkActivity))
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

/// A status-bar button that never reports itself highlighted, so AppKit never
/// draws the default dark rounded press background. We draw our own light
/// selection while a popover is open instead.
final class NonHighlightingStatusBarButton: NSStatusBarButton {
    override var isHighlighted: Bool {
        get { false }
        set {}
    }

    override func highlight(_ flag: Bool) {
        super.highlight(false)
    }

    // Draw nothing: AppKit's default press fill is what produced the dark
    // rounded background. Content + selection come from the hosted SwiftUI view.
    override func draw(_ dirtyRect: NSRect) {}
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
