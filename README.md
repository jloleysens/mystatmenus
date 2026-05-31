# MyStatMenus

A lightweight macOS menu-bar app that shows live system stats — CPU, network
throughput, and load average — as compact graphs, each with a dropdown showing
a larger graph and the top processes driving it.

Built with Swift 6 and SwiftUI, packaged with Swift Package Manager. Runs as a
background menu-bar app (no Dock icon).

## Requirements

- macOS 14+
- Swift 6 toolchain (Xcode 16 or the matching command-line tools)

## Build & run

```bash
swift build            # build
swift run MyStatMenus  # build and launch
```

## Test

```bash
swift run MyStatMenusUnitTests
```

This runs the logic tests plus offscreen snapshot tests, which render each view
against fixed fixtures and diff them against the PNGs in `Snapshots/`. Re-record
after an intentional visual change with `RECORD_SNAPSHOTS=1 swift run MyStatMenusUnitTests`.

## Package an app bundle

```bash
Scripts/package_app.sh             # build/MyStatMenus.app (ad-hoc signed)
Scripts/package_app.sh --install   # copy to /Applications
Scripts/package_app.sh --open      # launch after building
```

## Project layout

- **`MyStatMenusCore`** — pure, deterministic logic: data model, graph layouts,
  formatters, and parsers. No AppKit/SwiftUI.
- **`MyStatMenusUI`** — SwiftUI views, each a pure function of a `StatsSnapshot`.
- **`MyStatMenus`** — the app: samplers, the stats monitor, and the status-bar
  controller driving the three menu-bar items.
- **`MyStatMenusUnitTests`** — logic and offscreen snapshot tests.

See [`AGENTS.md`](AGENTS.md) for the detailed architecture and conventions.
