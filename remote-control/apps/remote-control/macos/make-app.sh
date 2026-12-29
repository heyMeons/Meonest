#!/bin/bash
# Wraps a macOS remote-control binary into "Remote Control.app" (Info.plist,
# icon, code signature). macOS grants Screen Recording and Accessibility to
# the app, so hosting needs the bundle; viewing works from the bare binary too.
#
#   apps/remote-control/macos/make-app.sh [binary] [output dir]
#
# binary:     default target/debug/remote-control (build it first)
# output dir: default target/macos
# RC_BUILD_VERSION   the version to write (default: the workspace version)
# RC_SIGN_IDENTITY   codesign identity. Default: the development identity of
#                    dev-cert.sh when it exists, else ad hoc ("-"). Ad hoc
#                    signatures change with every build, and macOS then asks
#                    for the permissions again; a fixed identity keeps them.
set -euo pipefail

if [ "${1:-}" != "--standalone" ]; then
    echo "ERROR: Standalone 'Remote Control.app' (com.rc.remote-control) is retired inside MeonBar to prevent TCC & Unix socket split-brain." >&2
    echo "Build and package MeonBar (with embedded Contents/Helpers/remote-control) from the MeonBar root instead:" >&2
    echo "  ./Scripts/build_and_run.sh --verify   # or --install" >&2
    echo "(Pass --standalone as the first argument only if intentionally building an isolated test bundle.)" >&2
    exit 2
fi
shift

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
bin=${1:-$root/target/debug/remote-control}
out=${2:-$root/target/macos}
version=${RC_BUILD_VERSION:-$(sed -n 's/^version = "\(.*\)"/\1/p' "$root/Cargo.toml" | head -1)}
identity=${RC_SIGN_IDENTITY:-}
sign_args=()
dev_kc="$HOME/Library/Keychains/rc-dev-signing.keychain-db"
dev_pw="$HOME/Library/Keychains/rc-dev-signing.password"
if [ -z "$identity" ] && [ -f "$dev_kc" ] && [ -f "$dev_pw" ]; then
    security unlock-keychain -p "$(cat "$dev_pw")" "$dev_kc"
    identity="Remote Control Dev"
    sign_args=(--keychain "$dev_kc")
fi
identity=${identity:--}

[ -x "$bin" ] || { echo "no binary at $bin (cargo build -p remote-control first)" >&2; exit 1; }

app="$out/Remote Control.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/remote-control"
sed "s/@VERSION@/$version/g" "$here/Info.plist" > "$app/Contents/Info.plist"
printf 'APPL????' > "$app/Contents/PkgInfo"

# The icon: prefer Retina 1024x1024 master when present, falling back to icon.ico.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [ -f "$root/apps/remote-control/assets/icon-1024.png" ]; then
    cp "$root/apps/remote-control/assets/icon-1024.png" "$tmp/icon.png"
else
    sips -s format png "$root/apps/remote-control/assets/icon.ico" --out "$tmp/icon.png" >/dev/null
fi
mkdir "$tmp/AppIcon.iconset"
for s in 16 32 128 256 512; do
    sips -z $s $s "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
    d=$((s * 2))
    sips -z $d $d "$tmp/icon.png" --out "$tmp/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$tmp/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"

codesign --force --sign "$identity" ${sign_args[@]+"${sign_args[@]}"} --identifier com.rc.remote-control "$app"
codesign --verify "$app"
echo "$app ($version, signed: $identity)"
