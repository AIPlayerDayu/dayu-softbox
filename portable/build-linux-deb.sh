#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 2 ]]; then
  echo "Usage: $0 linux-unpacked output.deb" >&2
  exit 1
fi
input="$(cd "$1" && pwd)"
output="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"
version="$(node -p 'require(process.argv[1]).version' "$(cd "$(dirname "$0")" && pwd)/package.json")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/data/opt/dayu-softbox" "$work/data/usr/bin" \
  "$work/data/usr/share/applications" "$work/data/usr/share/pixmaps" "$work/control"
cp -RP "$input/." "$work/data/opt/dayu-softbox/"
chmod 0755 "$work/data/opt/dayu-softbox/dayu-softbox"
chmod 4755 "$work/data/opt/dayu-softbox/chrome-sandbox"
ln -s /opt/dayu-softbox/dayu-softbox "$work/data/usr/bin/dayu-softbox"
cp "$(dirname "$0")/ui/tray.png" "$work/data/usr/share/pixmaps/dayu-softbox.png"
cat > "$work/data/usr/share/applications/dayu-softbox.desktop" <<'DESKTOP'
[Desktop Entry]
Name=Dayu Softbox
Name[zh_CN]=大羽柔光灯
Comment=Use your displays as studio lights
Exec=dayu-softbox
Icon=dayu-softbox
Type=Application
Terminal=false
Categories=AudioVideo;Video;
DESKTOP
cat > "$work/control/control" <<CONTROL
Package: dayu-softbox
Version: $version
Section: video
Priority: optional
Architecture: amd64
Maintainer: AIPlayerDayu <https://dayuai.online/>
Depends: libgtk-3-0 | libgtk-3-0t64, libnss3, libasound2 | libasound2t64, libgbm1, libxss1, libatk-bridge2.0-0 | libatk-bridge2.0-0t64
Suggests: ddcutil, brightnessctl
Description: Turn displays into independent studio lights
 RGB color, teleprompter and camera preview for desktop recording.
CONTROL
export COPYFILE_DISABLE=1
tar_owner=(--owner=0 --group=0 --numeric-owner)
if tar --version | head -1 | grep -q bsdtar; then tar_owner=(--uid 0 --gid 0 --uname root --gname root); fi
tar "${tar_owner[@]}" -C "$work/control" -czf "$work/control.tar.gz" .
tar "${tar_owner[@]}" -C "$work/data" -czf "$work/data.tar.gz" .
printf '2.0\n' > "$work/debian-binary"
(cd "$work" && ar r "$output" debian-binary control.tar.gz data.tar.gz)
