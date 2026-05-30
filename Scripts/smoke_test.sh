#!/usr/bin/env bash
#
# Live launch smoke test for MyStatMenus.
#
# Verifies the app builds, launches, and stays alive (no crash-on-launch), then
# captures best-effort screenshot artifacts of the menu bar and a popover for
# manual review. These are NON-PIXEL checks on purpose: the deterministic visual
# regression lives in the offscreen snapshot tests (swift run MyStatMenusUnitTests),
# which are stable regardless of wallpaper, dark mode, or screen size. This
# script only proves the real app comes up and renders something.
#
# Requirements for the screenshot artifacts: an UNLOCKED, awake session and
# peekaboo with Screen Recording + Accessibility granted. The hard pass/fail is
# process liveness; screenshots are skipped with a warning if the screen is
# locked/asleep or peekaboo is unavailable.
#
# Usage:
#   Scripts/smoke_test.sh           # build, launch, assert alive, capture, quit
#   KEEP_RUNNING=1 Scripts/smoke_test.sh   # leave the app running afterwards
#
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1

BIN=".build/arm64-apple-macosx/debug/MyStatMenus"
LOG="/tmp/mystatmenus_smoke.log"
ART_DIR="/tmp/mystatmenus_smoke"
mkdir -p "$ART_DIR"

note() { printf '\033[1;34m• %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m! %s\033[0m\n' "$*"; }
fail() { printf '\033[1;31m✗ %s\033[0m\n' "$*"; exit 1; }

# 1. Ensure no stale instance is running.
if pgrep -f "$BIN" >/dev/null; then
  note "Stopping an already-running instance"
  pkill -f "$BIN"
  sleep 1
fi

# 2. Build.
note "Building"
swift build >/dev/null 2>&1 || fail "build failed (run 'swift build' to see errors)"
ok "Build succeeded"

# 3. Launch.
note "Launching"
"$BIN" >"$LOG" 2>&1 &
APP_PID=$!
sleep 6

# 4. Hard assertion: the process must still be alive.
if ! kill -0 "$APP_PID" 2>/dev/null; then
  warn "App log:"; cat "$LOG"
  fail "App exited within 6s of launch (crash-on-launch)"
fi
ok "App is alive after launch (pid $APP_PID)"

# 5. Best-effort visual artifacts (skipped gracefully if not possible).
if command -v peekaboo >/dev/null 2>&1; then
  caffeinate -u -t 1 2>/dev/null
  peekaboo move 960 540 >/dev/null 2>&1 || true
  sleep 1
  if peekaboo image --mode screen --path "$ART_DIR/screen.png" >/dev/null 2>&1; then
    # A fully-black frame means the display is asleep/locked.
    if command -v sips >/dev/null 2>&1; then
      ok "Saved screen capture artifact: $ART_DIR/screen.png"
      warn "If it is black, the session is locked/asleep — unlock and re-run for popover artifacts."
    fi
  else
    warn "Screen capture failed (locked/asleep or missing permission); skipping artifacts."
  fi
else
  warn "peekaboo not found; skipping screenshot artifacts."
fi

# 6. Teardown.
if [[ "${KEEP_RUNNING:-0}" == "1" ]]; then
  note "Leaving app running (pid $APP_PID) — stop it with: pkill -f $BIN"
else
  pkill -f "$BIN" >/dev/null 2>&1
  ok "Stopped app"
fi

ok "Smoke test passed"
