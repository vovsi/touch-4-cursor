#!/bin/bash
# Builds build/Touch4Cursor.app with swiftc (Command Line Tools are enough, Xcode is not required).
# With --install also copies it to /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")"

BUNDLE_ID="io.github.vovsi.touch4cursor"
MIN_MACOS="14.0"
APP="build/Touch4Cursor.app"
VERSION="$(tr -d '[:space:]' < VERSION)"

rm -rf build/Touch4Cursor.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos$MIN_MACOS" \
    -o "$APP/Contents/MacOS/Touch4Cursor" Sources/*.swift

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Touch4Cursor</string>
    <key>CFBundleExecutable</key><string>Touch4Cursor</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# A stable identity keeps the Accessibility permission across rebuilds; "-" means ad-hoc.
IDENTITY="${T4C_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | sed -nE 's/.*"(.*)".*/\1/p' | head -1)}"
IDENTITY="${IDENTITY:--}"
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
echo "Built $APP ($VERSION, signed: $IDENTITY)"

if [ "${1:-}" = "--install" ]; then
    pkill -x Touch4Cursor 2>/dev/null && sleep 0.5 || true
    rm -rf /Applications/Touch4Cursor.app
    ditto "$APP" /Applications/Touch4Cursor.app
    open /Applications/Touch4Cursor.app
    echo "Installed to /Applications/Touch4Cursor.app"
fi
