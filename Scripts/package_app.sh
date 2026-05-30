#!/usr/bin/env bash
#
# Builds MyStatMenus in release configuration and assembles a real, double-
# clickable macOS .app bundle at build/MyStatMenus.app.
#
# The SwiftPM library targets link statically into the executable, so the
# bundle is self-contained (just the binary + Info.plist). The app is ad-hoc
# code-signed so it launches without dylib/Gatekeeper complaints on the machine
# that built it.
#
# Usage:
#   Scripts/package_app.sh                 # build + assemble + ad-hoc sign
#   Scripts/package_app.sh --install       # also copy to /Applications
#   Scripts/package_app.sh --open          # also launch it
#
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="MyStatMenus"
BUNDLE_ID="com.jloleysens.mystatmenus"
OUT_DIR="build"
APP="$OUT_DIR/$APP_NAME.app"
CONTENTS="$APP/Contents"

note() { printf '\033[1;34m• %s\033[0m\n' "$*"; }
ok()   { printf '\033[1;32m✓ %s\033[0m\n' "$*"; }

note "Building release binary"
swift build -c release --product "$APP_NAME"
BIN_PATH="$(swift build -c release --product "$APP_NAME" --show-bin-path)/$APP_NAME"

note "Assembling $APP"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN_PATH" "$CONTENTS/MacOS/$APP_NAME"
cp Packaging/Info.plist "$CONTENTS/Info.plist"
printf 'APPL????' > "$CONTENTS/PkgInfo"

# Fail loudly if the binary unexpectedly depends on non-system dylibs.
if otool -L "$CONTENTS/MacOS/$APP_NAME" | grep -qE '\.build/|@rpath/lib'; then
  echo "warning: binary references non-system dylibs; bundle may not be self-contained" >&2
  otool -L "$CONTENTS/MacOS/$APP_NAME" >&2
fi

note "Ad-hoc code signing"
codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
codesign --verify --verbose "$APP" >/dev/null 2>&1 && ok "Signature valid"

ok "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  note "Installing to /Applications"
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" "/Applications/$APP_NAME.app"
  ok "Installed /Applications/$APP_NAME.app"
fi

if [[ "${1:-}" == "--open" ]]; then
  open "$APP"
  ok "Launched $APP_NAME"
fi

echo
echo "Run it:           open \"$APP\""
echo "Install it:       Scripts/package_app.sh --install   (copies to /Applications)"
echo "It runs in the menu bar (no Dock icon). Quit from any dropdown's “Quit MyStatMenus”."
