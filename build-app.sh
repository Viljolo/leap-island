#!/usr/bin/env bash
# Build the release binary and wrap it in LeapIsland.app.
# Usage: ./build-app.sh && open LeapIsland.app
# Universal binary: UNIVERSAL=1 ./build-app.sh
set -euo pipefail

cd "$(dirname "$0")"

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift puuttuu. Asenna Xcode Command Line Tools: xcode-select --install"
  echo "Swift is missing. Install Xcode Command Line Tools: xcode-select --install"
  exit 1
fi

echo "Käännetään julkaisuversio..."
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
  swift build -c release
  BIN_DIR="$(swift build -c release --show-bin-path)"
fi

APP="LeapIsland.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/AgentIsland" "$APP/Contents/MacOS/LeapIsland"
chmod +x "$APP/Contents/MacOS/LeapIsland"
cp packaging/Info.plist "$APP/Contents/Info.plist"

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
if [[ -f packaging/AppIcon.png ]] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
  SRC_ICON="packaging/AppIcon.png"
  sips -z 16 16 "$SRC_ICON" --out "$ICONSET/icon_16x16.png" >/dev/null
  sips -z 32 32 "$SRC_ICON" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
  sips -z 32 32 "$SRC_ICON" --out "$ICONSET/icon_32x32.png" >/dev/null
  sips -z 64 64 "$SRC_ICON" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
  sips -z 128 128 "$SRC_ICON" --out "$ICONSET/icon_128x128.png" >/dev/null
  sips -z 256 256 "$SRC_ICON" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
  sips -z 256 256 "$SRC_ICON" --out "$ICONSET/icon_256x256.png" >/dev/null
  sips -z 512 512 "$SRC_ICON" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
  sips -z 512 512 "$SRC_ICON" --out "$ICONSET/icon_512x512.png" >/dev/null
  sips -z 1024 1024 "$SRC_ICON" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
elif command -v python3 >/dev/null 2>&1; then
  python3 packaging/make_icon.py "$ICONSET"
  if command -v iconutil >/dev/null 2>&1; then
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
  else
    echo "iconutil puuttuu, kuvaketta ei tehty."
  fi
else
  echo "Kuvaketta ei tehty (sips, iconutil tai python3 puuttuu)."
fi

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP"
fi

echo "Valmis: $APP"
echo "Avaa: open LeapIsland.app"
