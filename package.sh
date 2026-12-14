#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

VERSION="1.1"
DMG="dist/Daily-${VERSION}.dmg"

mkdir -p .build
swiftc -O tools/make-icon.swift -o .build/make-icon -framework AppKit
./.build/make-icon

UNIVERSAL=1 ./build.sh

rm -rf dist/stage
mkdir -p dist/stage
cp -R "Daily.app" dist/stage/
ln -s /Applications dist/stage/Applications

rm -f "$DMG"
hdiutil create -volname "Daily" -srcfolder dist/stage -ov -format UDZO "$DMG" >/dev/null

echo "发布包: $PWD/$DMG"
