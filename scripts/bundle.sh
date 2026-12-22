#!/bin/bash
# Builds build/Orbit.app (app + orbit-mcp) from a release build, signed with a stable identity.
# Universal (arm64 + x86_64). `bundle.sh dev` builds build/OrbitDev.app with its own bundle id, so test runs never schedule notifications as the real app.
set -euo pipefail
if [ "${1:-}" = dev ]; then NAME="Orbit Dev"; ID=com.lsingh.orbit.dev; APP=build/OrbitDev.app; else NAME=Orbit; ID=com.lsingh.orbit; APP=build/Orbit.app; fi
cd "$(dirname "$0")/.."

# Ad-hoc signing gives every rebuild a new identity, orphaning its scheduled notifications for good.
IDENTITY="${ORBIT_SIGN_IDENTITY:-Orbit Local Signing}"
if ! security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  echo "error: no '$IDENTITY' code-signing certificate in the keychain; create it or set ORBIT_SIGN_IDENTITY" >&2
  exit 1
fi

BUILD=(swift build -c release --arch arm64 --arch x86_64)
"${BUILD[@]}"
BIN=$("${BUILD[@]}" --show-bin-path)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Orbit" "$BIN/orbit-mcp" "$APP/Contents/MacOS/"

ICONSET=build/AppIcon.iconset
[ build/icon-1024.png -nt scripts/render-icon.swift ] || swift scripts/render-icon.swift build/icon-1024.png
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size build/icon-1024.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) build/icon-1024.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$ID</string>
  <key>CFBundleExecutable</key><string>Orbit</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.4.0</string>
  <key>CFBundleVersion</key><string>6</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign "$IDENTITY" "$APP"
echo "Built $APP"
