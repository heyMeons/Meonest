#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
ARG2="${2:-}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="MeonBar"
BUNDLE_ID="local.meon.meonbar"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_HELPERS="$APP_CONTENTS/Helpers"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
CONFIG="debug"
if [[ "$MODE" == "--release" || "$MODE" == "--install" ]]; then
  CONFIG="release"
fi

resolve_signing_identity() {
  if [[ -n "${MEONBAR_SIGNING_IDENTITY:-}" ]]; then
    echo "$MEONBAR_SIGNING_IDENTITY"
    return 0
  fi
  echo "-"
}

stop_existing_meonbar() {
  # Only terminate MeonBar itself; never touch Tungsten Edge!
  /usr/bin/swift -e 'import AppKit; NSRunningApplication.runningApplications(withBundleIdentifier: "local.meon.meonbar").forEach { _ = $0.terminate() }' >/dev/null 2>&1 || true
  for _ in {1..30}; do
    if ! pgrep -x "$APP_NAME" >/dev/null 2>&1 && ! pgrep -f "MeonBar\\.app/Contents/Helpers/(display-guard|virtual-display|remote-control)" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done

  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  pkill -f "MeonBar\\.app/Contents/Helpers/(display-guard|virtual-display|sys-monitor|remote-control)" >/dev/null 2>&1 || true
  for _ in {1..20}; do
    if ! pgrep -x "$APP_NAME" >/dev/null 2>&1 && ! pgrep -f "MeonBar\\.app/Contents/Helpers/(display-guard|virtual-display|remote-control)" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done
  pkill -9 -x "$APP_NAME" >/dev/null 2>&1 || true
}

build_bundle() {
  cd "$ROOT_DIR"
  swift build -c "$CONFIG" --product "$APP_NAME"

  local bin_dir
  bin_dir="$(swift build -c "$CONFIG" --show-bin-path)"
  local built_bin="$bin_dir/$APP_NAME"

  rm -rf "$APP_BUNDLE"
  mkdir -p "$APP_MACOS" "$APP_HELPERS" "$APP_RESOURCES"

  cp "$built_bin" "$APP_BINARY"
  chmod +x "$APP_BINARY"

  # Compile 3 native helpers with zero warnings targeting macOS 14.0+
  /usr/bin/clang -target arm64-apple-macos14.0 -fobjc-arc -O2 -Wall -Wextra -Werror \
    -framework Foundation -framework AppKit -framework CoreGraphics -framework IOKit \
    "$ROOT_DIR/Helpers/display-guard.m" -o "$APP_HELPERS/display-guard"

  /usr/bin/clang -target arm64-apple-macos14.0 -fobjc-arc -O2 -Wall -Wextra -Werror \
    -framework Foundation -framework AppKit -framework CoreGraphics -framework ApplicationServices -framework IOKit \
    "$ROOT_DIR/Helpers/virtual-display.m" -o "$APP_HELPERS/virtual-display"

  /usr/bin/clang -target arm64-apple-macos14.0 -fobjc-arc -O2 -Wall -Wextra -Werror \
    -framework Foundation -framework AppKit -framework IOKit \
    "$ROOT_DIR/Helpers/sys-monitor.m" -o "$APP_HELPERS/sys-monitor"

  # Package headless remote-control Rust engine into Contents/Helpers/remote-control
  local rc_repo="${MEONBAR_RC_REPO:-$ROOT_DIR/remote-control}"
  local rc_bin="$rc_repo/target/release/remote-control"
  if [[ "${MEONBAR_SKIP_RC_BUILD:-0}" != "1" || ! -x "$rc_bin" ]]; then
    export PATH="$HOME/.cargo/bin:$PATH"
    (cd "$rc_repo" && CARGO_PROFILE_RELEASE_LTO=off CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 cargo build --release -p remote-control)
    mkdir -p "$rc_repo/target"
    touch "$rc_repo/target/.metadata_never_index"
  fi
  cp "$rc_bin" "$APP_HELPERS/remote-control"
  chmod +x "$APP_HELPERS/remote-control"

  cp "$ROOT_DIR/Resources/Info.plist" "$APP_CONTENTS/Info.plist"
  /usr/bin/python3 "$ROOT_DIR/Scripts/compile_resources.py" "$ROOT_DIR" "$APP_RESOURCES"

  local identity
  identity="$(resolve_signing_identity)"
  for h in "$APP_HELPERS/display-guard" "$APP_HELPERS/virtual-display" "$APP_HELPERS/sys-monitor" "$APP_HELPERS/remote-control"; do
    /usr/bin/codesign --force --sign "$identity" "$h"
  done
  /usr/bin/codesign --force --sign "$identity" --entitlements "$ROOT_DIR/Resources/MeonBar.entitlements" "$APP_BUNDLE"
}

verify_bundle() {
  /usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_CONTENTS/Info.plist")" == "$BUNDLE_ID" ]]
  [[ -s "$APP_RESOURCES/AppIcon.icns" ]]
  /usr/bin/lipo "$APP_BINARY" -verify_arch arm64

  # Verify embedded helpers emit valid JSON on --probe
  for h in display-guard virtual-display sys-monitor remote-control; do
    "$APP_HELPERS/$h" --probe | /usr/bin/python3 -c 'import sys, json; json.loads(sys.stdin.readline())'
  done

  # Run SwiftPM core logic tests
  cd "$ROOT_DIR"
  swift run -c "$CONFIG" MeonBarModulesCoreSelfTests
  if [[ -d "$ROOT_DIR/Tests" ]] && grep -Eq '\.testTarget[[:space:]]*\(' "$ROOT_DIR/Package.swift" 2>/dev/null; then
    swift test -c "$CONFIG"
  fi
  echo "BUNDLE & HELPER & CORE VERIFICATION PASSED"
}

case "$MODE" in
  --build-only|--release)
    build_bundle
    echo "Built: $APP_BUNDLE"
    ;;
  --verify)
    build_bundle
    verify_bundle
    ;;
  --preview)
    build_bundle
    stop_existing_meonbar
    /usr/bin/open -n "$APP_BUNDLE" --args --preview-bar
    ;;
  --install)
    build_bundle
    verify_bundle
    stop_existing_meonbar
    INSTALL_TARGET="/Applications/$APP_NAME.app"
    rm -rf "$INSTALL_TARGET"
    /usr/bin/ditto "$APP_BUNDLE" "$INSTALL_TARGET"
    /usr/bin/codesign --verify --deep --strict "$INSTALL_TARGET"
    /usr/bin/open -a "$INSTALL_TARGET"
    echo "Installed and launched: $INSTALL_TARGET"
    ;;
  --snapshots)
    build_bundle
    local_dir="${ARG2:-$ROOT_DIR/work/snapshots}"
    mkdir -p "$local_dir"
    "$APP_BINARY" --render-snapshots "$local_dir"
    ls -lh "$local_dir"
    ;;
  run)
    stop_existing_meonbar
    build_bundle
    /usr/bin/open -n "$APP_BUNDLE"
    ;;
  *)
    echo "Usage: $0 [run|--build-only|--release|--verify|--preview|--install|--snapshots <dir>]" >&2
    exit 2
    ;;
esac
