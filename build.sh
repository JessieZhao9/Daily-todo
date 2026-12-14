#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP="Daily.app"
VERSION="1.1"
BUILD=".build"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BUILD"

if [ "${UNIVERSAL:-0}" = "1" ]; then
  # 同时支持 Apple Silicon 与 Intel，最低 macOS 13
  swiftc -O -swift-version 5 -target arm64-apple-macos13.0 native/main.swift \
    -o "$BUILD/Daily-arm64" -framework AppKit -framework WebKit
  swiftc -O -swift-version 5 -target x86_64-apple-macos13.0 native/main.swift \
    -o "$BUILD/Daily-x86_64" -framework AppKit -framework WebKit
  lipo -create "$BUILD/Daily-arm64" "$BUILD/Daily-x86_64" \
    -output "$APP/Contents/MacOS/Daily"
else
  swiftc -O -swift-version 5 native/main.swift \
    -o "$APP/Contents/MacOS/Daily" \
    -framework AppKit -framework WebKit
fi

cp index.html "$APP/Contents/Resources/index.html"

if [ -f assets/AppIcon.icns ]; then
  cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Daily</string>
  <key>CFBundleIdentifier</key><string>local.daily.widget</string>
  <key>CFBundleName</key><string>Daily</string>
  <key>CFBundleDisplayName</key><string>Daily</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "已生成: $PWD/$APP"
