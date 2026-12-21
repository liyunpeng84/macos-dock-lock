#!/bin/sh
set -eu
cd "$(dirname "$0")"
mode=${1:-test}
case "$mode" in
    test|check|preflight|install|package) ;;
    notarize)
        : "${SIGN_IDENTITY:?Set a Developer ID Application identity}"
        : "${NOTARY_PROFILE:?Set a notarytool keychain profile}"
        [ "$SIGN_IDENTITY" != "-" ] || { echo "Developer ID required" >&2; exit 1; }
        ;;
    *) echo "usage: ./build.sh [test|check|preflight APP|install|package|notarize]" >&2; exit 2 ;;
esac
[ "$(uname -s)" = Darwin ] || { echo "DockLanes requires macOS." >&2; exit 1; }
arch=$(uname -m)
target="$arch-apple-macos13.0"
identity=${SIGN_IDENTITY:--}
if [ "$mode" = package ]; then identity=-; fi
dest="${INSTALL_DIR:-$HOME/Applications}/DockLanes.app"
# Compare against the installed app before stopping it or replacing any files.
check_update() {
    for bundle in "$dest" "$1"; do
        test "$(plutil -extract CFBundleIdentifier raw -o - "$bundle/Contents/Info.plist")" = io.github.liyunpeng84.DockLanes || return 1
        codesign --verify --strict "$bundle" || return 1
    done
    requirement=$(codesign -d -r- "$dest" 2>&1 | sed -nE 's/^(# )?designated => (.+)$/\2/p')
    if [ -z "$requirement" ] || ! codesign --verify --strict -R="$requirement" "$1"; then
        echo "Signing continuity not confirmed. Kept the installed app. Updating may require fresh Accessibility approval." >&2
        return 1
    fi
    echo "Matches the installed signing requirement. macOS decides whether permissions carry over."
}
if [ "$mode" = preflight ]; then
    check_update "${2:?Pass the candidate DockLanes.app path}"
    exit 0
fi

tmp=$(mktemp -d /tmp/DockLanes.XXXXXXXX)
trap 'rm -rf "$tmp"' EXIT
plutil -lint Info.plist >/dev/null

if [ "$mode" != check ] && [ "$mode" != install ]; then
    xcrun swiftc -target "$target" -swift-version 5 -warnings-as-errors \
        Sources/Layout.swift Sources/Desktop.swift Sources/Protection.swift Tests/*.swift -o "$tmp/tests"
    if [ "$mode" = test ] && [ "$#" -gt 1 ]; then
        shift
        "$tmp/tests" "$@"
        exit 0
    fi
    "$tmp/tests"
fi

# Preserve an existing signed build when neither the source nor signing inputs changed.
stamp=$( { printf '%s\n' "$target" "$identity" "$mode"; shasum -a 256 Sources/*.swift Info.plist Tools/Icon.swift build.sh LICENSE; } | shasum -a 256 | cut -d' ' -f1 )
if [ "$mode" = install ]; then
    if [ -L "$dest" ]; then echo "Refusing to replace a symlink." >&2; exit 1; fi
    if [ -e "$dest" ]; then
        test "$(plutil -extract CFBundleIdentifier raw -o - "$dest/Contents/Info.plist")" = io.github.liyunpeng84.DockLanes
        codesign --verify --strict "$dest"
        if [ "$(cat "$dest/Contents/Resources/build-id" 2>/dev/null || true)" = "$stamp" ]; then
            echo "Unchanged. Kept $dest and its signature."
            exit 0
        fi
    fi
fi

compile() {
    xcrun swiftc -target "$1-apple-macos13.0" -swift-version 5 -Osize -whole-module-optimization -warnings-as-errors Sources/*.swift -o "$2"
}
if [ "$mode" = check ]; then
    compile "$arch" "$tmp/DockLanes"
    "$tmp/DockLanes" --check
    exit 0
fi

mkdir "$tmp/DockLanes.iconset"
xcrun swift Tools/Icon.swift "$tmp/DockLanes.iconset"
iconutil -c icns "$tmp/DockLanes.iconset" -o "$tmp/DockLanes.icns"

build_app() {
    cpu=$1
    compile "$cpu" "$tmp/DockLanes"
    test "$(xcrun lipo -archs "$tmp/DockLanes")" = "$cpu"
    app="$tmp/DockLanes.app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp Info.plist "$app/Contents/"
    cp LICENSE "$app/Contents/Resources/"
    cp "$tmp/DockLanes.icns" "$app/Contents/Resources/"
    printf '%s\n' "$stamp" > "$app/Contents/Resources/build-id"
    mv "$tmp/DockLanes" "$app/Contents/MacOS/"
    if [ "$mode" = notarize ]; then
        codesign --force --options runtime --timestamp --sign "$identity" "$app"
        codesign --verify --strict --all-architectures -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$app"
    else
        codesign --force --options runtime --sign "$identity" "$app"
    fi
    codesign --verify --strict --all-architectures "$app"
    case "$mode" in
        test) echo "PASS: app build and signature verification" ;;
        package|notarize)
            version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
            name="DockLanes-$version-$cpu"
            if [ "$mode" = package ]; then name="$name-unnotarized"; fi
            disk="$tmp/disk-$cpu"
            mkdir "$disk"
            mv "$app" "$disk/"
            ln -s /Applications "$disk/Applications"
            image="$tmp/$name.dmg"
            hdiutil create -quiet -volname DockLanes -fs HFS+ -srcfolder "$disk" -format UDZO "$image"
            if [ "$mode" = notarize ]; then
                codesign --sign "$identity" --timestamp --identifier io.github.liyunpeng84.DockLanes.dmg "$image"
                xcrun notarytool submit "$image" --keychain-profile "$NOTARY_PROFILE" --wait
                xcrun stapler staple "$image"
                xcrun stapler validate "$image"
                spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
            fi
            hdiutil verify -quiet "$image"
            mkdir -p dist
            mv "$image" dist/
            (cd dist && shasum -a 256 "$name.dmg" > "$name.dmg.sha256" && shasum -a 256 -c "$name.dmg.sha256")
            if [ "$mode" = package ]; then
                ditto -c -k --keepParent "$disk/DockLanes.app" "dist/$name.zip"
            fi
            echo "Built dist/$name.dmg"
            ;;
        install)
            mkdir -p "$(dirname "$dest")"
            if [ -e "$dest" ]; then
                if [ "${ALLOW_SIGNING_CHANGE:-0}" != 1 ]; then check_update "$app"; fi
                if pgrep -x DockLanes >/dev/null; then echo "Quit DockLanes before updating." >&2; exit 1; fi
                mv "$dest" "$tmp/previous"
            fi
            if ! mv "$app" "$dest"; then
                if [ -d "$tmp/previous" ]; then mv "$tmp/previous" "$dest"; fi
                exit 1
            fi
            echo "Installed $dest"
            if [ "$identity" = - ]; then echo "Local ad hoc signature. A changed build may need fresh Accessibility approval."; fi
            ;;
    esac
}

case "$mode" in
    package|notarize)
        build_app arm64
        build_app x86_64
        suffix=""
        if [ "$mode" = package ]; then suffix="-unnotarized"; fi
        (
            cd dist
            set -- "DockLanes-$version-arm64$suffix.dmg" "DockLanes-$version-x86_64$suffix.dmg"
            if [ "$mode" = package ]; then
                set -- "$@" "DockLanes-$version-arm64$suffix.zip" "DockLanes-$version-x86_64$suffix.zip"
            fi
            shasum -a 256 "$@" > SHA256SUMS.txt
            shasum -a 256 -c SHA256SUMS.txt
        )
        ;;
    *) build_app "$arch" ;;
esac
