#!/bin/bash
set -euo pipefail
source_dir="$(cd "$(dirname "$0")" && pwd)"
destination="${1:-$source_dir/../../output/display-softbox}"
temporary="$(mktemp -d /tmp/dayu-display-softbox.XXXXXX)"
trap 'rm -rf "$temporary"' EXIT
app="$temporary/大羽柔光灯.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$destination"

read -r -a architectures <<< "${SOFTBOX_MAC_ARCHS:-$(uname -m)}"
if [[ " ${architectures[*]} " == *" arm64 "* ]]; then
    revision=9d75fb6c407ac60dc77a9e32c43d60fd0e6d1612
    mkdir "$temporary/m1ddc"
    if [[ -n "${SOFTBOX_DDC_SOURCE:-}" ]]; then
        cp -R "$SOFTBOX_DDC_SOURCE/." "$temporary/m1ddc/"
    else
        curl -fsSL --max-time 40 "https://codeload.github.com/waydabber/m1ddc/tar.gz/$revision" |
            tar xz -C "$temporary/m1ddc" --strip-components=1
    fi
    make -C "$temporary/m1ddc" CC="clang -arch arm64"
    cp "$temporary/m1ddc/m1ddc" "$app/Contents/MacOS/"
    cp "$temporary/m1ddc/LICENSE" "$app/Contents/Resources/m1ddc-LICENSE.txt"
fi

cp "$source_dir/Info.plist" "$app/Contents/"
cp "$source_dir/Softbox.icns" "$source_dir/dayu-contact.png" "$source_dir/portable/ui/"studio-*.jpg "$app/Contents/Resources/"
binaries=()
for architecture in "${architectures[@]}"; do
    xcrun swiftc -swift-version 5 -O -target "$architecture-apple-macosx15.0" \
        "$source_dir/"*.swift -o "$temporary/DisplaySoftbox-$architecture"
    binaries+=("$temporary/DisplaySoftbox-$architecture")
done
if [[ ${#binaries[@]} -eq 1 ]]; then
    cp "${binaries[0]}" "$app/Contents/MacOS/DisplaySoftbox"
else
    xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/DisplaySoftbox"
fi
codesign --force --sign - --entitlements "$source_dir/Camera.entitlements" "$app"
ditto "$app" "$destination/大羽柔光灯.app"
printf '%s\n' "$destination/大羽柔光灯.app"
