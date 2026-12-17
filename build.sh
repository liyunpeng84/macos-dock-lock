#!/bin/sh
set -eu
cd "$(dirname "$0")"
mode=${1:-test}
case "$mode" in
    test|check|install) ;;
    *) echo "usage: ./build.sh [test|check|install]" >&2; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] || { echo "DockLanes requires macOS." >&2; exit 1; }
arch=$(uname -m)
target="$arch-apple-macos13.0"
identity=${SIGN_IDENTITY:--}
dest="${INSTALL_DIR:-$HOME/Applications}/DockLanes.app"
tmp=$(mktemp -d /tmp/DockLanes.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
plutil -lint Info.plist >/dev/null

if [ "$mode" = test ]; then
    xcrun swiftc -target "$target" -swift-version 5 -warnings-as-errors \
        Sources/Layout.swift Sources/Desktop.swift Sources/Protection.swift Tests/LayoutTests.swift -o "$tmp/tests"
    "$tmp/tests"
fi

# Preserve an existing signed build when neither the source nor signing inputs changed.
stamp=$( { printf '%s\n' "$target" "$identity"; shasum -a 256 Sources/*.swift Info.plist Tools/Icon.swift build.sh; } | shasum -a 256 | cut -d' ' -f1 )
if [ "$mode" = install ]; then
    if [ -L "$dest" ]; then echo "Refusing to replace a symlink." >&2; exit 1; fi
    if [ -e "$dest" ]; then
        test "$(plutil -extract CFBundleIdentifier raw -o - "$dest/Contents/Info.plist")" = io.github.liyunpeng84.DockLanes
        codesign --verify --strict "$dest"
        if [ "$(cat "$dest/Contents/Resources/build-id" 2>/dev/null || true)" = "$stamp" ]; then
            echo "Unchanged. Kept $dest and its signature."
            exit 0
        fi
        if pgrep -x DockLanes >/dev/null; then echo "Quit DockLanes before updating." >&2; exit 1; fi
    fi
fi

xcrun swiftc -target "$target" -swift-version 5 -O -warnings-as-errors Sources/*.swift -o "$tmp/DockLanes"
if [ "$mode" = check ]; then
    "$tmp/DockLanes" --check
    exit 0
fi

app="$tmp/DockLanes.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
mkdir "$tmp/DockLanes.iconset"
xcrun swift Tools/Icon.swift "$tmp/DockLanes.iconset"
iconutil -c icns "$tmp/DockLanes.iconset" -o "$app/Contents/Resources/DockLanes.icns"
printf '%s\n' "$stamp" > "$app/Contents/Resources/build-id"
mv "$tmp/DockLanes" "$app/Contents/MacOS/"
codesign --force --options runtime --sign "$identity" "$app"
codesign --verify --strict "$app"
case "$mode" in
    test) echo "PASS: app build and signature verification" ;;
    install)
        mkdir -p "$(dirname "$dest")"
        if [ -e "$dest" ]; then mv "$dest" "$tmp/previous"; fi
        if ! mv "$app" "$dest"; then
            if [ -d "$tmp/previous" ]; then mv "$tmp/previous" "$dest"; fi
            exit 1
        fi
        echo "Installed $dest"
        if [ "$identity" = - ]; then echo "Local ad hoc signature. A changed build may need fresh Accessibility approval."; fi
        ;;
esac
