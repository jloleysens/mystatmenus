# Agent Instructions

- After making code changes, run `swift run MyStatMenusUnitTests` and `swift build` before responding.
- If either command cannot be run, say why in the final response.

## Project layout

- **`MyStatMenusCore`** — pure logic: data model (`StatReading`/`StatsSnapshot`),
  graph layouts (`CPUGraphLayout`, `NetworkGraphLayout`, `LoadGraphLayout`),
  formatters (`StatFormatters`), and the `nettop` parser. No AppKit/SwiftUI.
  Everything here should be deterministic and unit-tested.
- **`MyStatMenusUI`** — SwiftUI views. Keep every view a **pure function of
  `StatsSnapshot`** (no dependency on `StatsMonitor`/AppKit state). This is what
  makes the offscreen snapshot tests possible; the app drives live updates by
  swapping the hosting controller's `rootView` when the monitor publishes.
- **`MyStatMenus`** — the app: `SystemStatsSampler` (cheap 1s metrics),
  `ExpensiveStatsCollector` (off-main actor: per-process CPU via libproc,
  per-process network via `nettop`, public IP via URLSession), `StatsMonitor`
  (cadence + merge), `StatusBarController` (3 status items → live `NSPopover`s).
- **`MyStatMenusUnitTests`** — logic tests + offscreen snapshot tests.

## Conventions worth preserving

- **Concurrency (Swift 6 strict):** keep the cheap sampler on the main actor;
  do anything slow/blocking (spawning `nettop`, libproc sweeps, network) on the
  `ExpensiveStatsCollector` actor and merge results back via
  `StatsSnapshot.merging(...)`. `appending(_:maxSamples:)` carries the expensive
  fields forward across cheap samples.
- **Colours/semantics:** CPU user = blue (base), system = red (stacked on top);
  network upload (tx) = red drawn upward, download (rx) = blue drawn downward
  (matches the ↑ red / ↓ blue reference legend). Status-item text uses
  `.primary` so it adapts to the menu-bar appearance — don't use `.secondary`.
- **Graphs render at full resolution from the first sample:** the layout
  functions take a `capacity:` (pass `StatsConfiguration.maxHistorySamples`) so
  bars/points fill in from the right edge instead of widening as history grows.

## Verifying appearance

- **Offscreen snapshot tests are the source of truth** for appearance
  (`Sources/MyStatMenusUnitTests/SnapshotTests.swift`). They render each view
  with a fixed fixture + forced light/dark and tolerantly diff against PNGs in
  `/Snapshots`. After an intentional visual change, re-record with
  `RECORD_SNAPSHOTS=1 swift run MyStatMenusUnitTests`, then **eyeball the new
  PNGs** before trusting them. Do NOT use `.drawingGroup()` on views you snapshot
  — it renders blank under `ImageRenderer` (Metal).
- **Live check:** `Scripts/smoke_test.sh` builds, launches, and asserts the app
  stays alive (catches crash-on-launch), saving a screenshot artifact.

## peekaboo gotchas (driving the live menu bar)

- The display **sleeps/locks during long runs**. A black full-screen capture =
  asleep (`caffeinate -u -t 2` + `peekaboo move 960 540` to wake); waking may
  reveal the **lock screen**, which blocks live verification until the user
  unlocks. Region capture also fails ("not within any display bounds") while
  the display is asleep.
- `peekaboo menubar list` does **not** enumerate this app's custom
  `NSStatusItem`s — drive them with **coordinate clicks**. The three items sit
  just left of the leftmost Control Center item (whose x `menubar list` shows);
  on the test display they were ~network 1400 / CPU 1490 / load 1545 at y≈12.
  Clicking an already-open item's coordinates toggles its popover closed.
- Capture the menu bar with `peekaboo image --mode area --region "x,0,w,26"
  --retina` (works only when awake). Popovers open below the menu bar and are
  always region-capturable. `screencapture -R` is blocked here; there's no PIL.
