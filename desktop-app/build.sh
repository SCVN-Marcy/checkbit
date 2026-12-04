#!/bin/bash
# Build Checkbit.app (macOS) into ~/Applications from main.swift + the current index.html.
# Run again after changing index.html so the app gets the newest version.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WEB="$(dirname "$HERE")"
OUT="${1:-$HOME/Applications}"
APP="$OUT/Checkbit.app"
TMP="$(mktemp -d)"
# version + GitHub repo come from index.html (CHECKBIT_VERSION / CHECKBIT_REPO)
VER="$(grep -o "CHECKBIT_VERSION = '[0-9.]*'" "$WEB/index.html" | head -1 | grep -o "[0-9][0-9.]*" || true)"
REPO="$(grep -o "CHECKBIT_REPO = '[^']*'" "$WEB/index.html" | head -1 | sed "s/.*= '//; s/'$//" || true)"
VER="${VER:-1.0}"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# use the SDK that matches this Swift compiler (Command Line Tools can ship a newer default SDK)
SDK="${CHECKBIT_SDK:-}"
for c in "$SDK" /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk "$(xcrun --show-sdk-path 2>/dev/null)"; do
  [ -n "$c" ] && [ -d "$c" ] && swiftc -O -sdk "$c" -o "$TMP/Checkbit" "$HERE/main.swift" -framework Cocoa -framework WebKit -framework Carbon -framework Security && { SDK="$c"; break; }
done
[ -f "$TMP/Checkbit" ] || { echo "Build failed"; exit 1; }
cp "$TMP/Checkbit" "$APP/Contents/MacOS/Checkbit"
cp "$WEB/index.html" "$APP/Contents/Resources/index.html"

# app icon from the Checkbit logo (desktop-app/AppIcon.png)
ICON_SRC="$HERE/AppIcon.png"; [ -f "$ICON_SRC" ] || ICON_SRC="$WEB/brand/checkbit-logo.png"
if [ -f "$ICON_SRC" ]; then
  IS="$TMP/AppIcon.iconset"; mkdir -p "$IS"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ICON_SRC" --out "$IS/icon_${s}x${s}.png" >/dev/null
    d=$((s*2)); sips -z $d $d "$ICON_SRC" --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$IS" -o "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>vn.checkbit.app</string>
  <key>CFBundleName</key><string>Checkbit</string>
  <key>CFBundleDisplayName</key><string>Checkbit</string>
  <key>CFBundleExecutable</key><string>Checkbit</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VER</string>
  <key>CheckbitRepo</key><string>$REPO</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>vn.checkbit.app</string><key>CFBundleURLSchemes</key><array><string>checkbit</string></array></dict></array>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
rm -rf "$TMP"
echo "Built $APP (Checkbit $VER)"
