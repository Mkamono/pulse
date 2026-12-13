#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=dist/Pulse.app
mkdir -p "$app/Contents/"{MacOS,Resources} .build
swiftc -module-cache-path .build/cache -target arm64-apple-macos14 -O -import-objc-header Sources/Stats.h Sources/*.swift -o "$app/Contents/MacOS/Pulse"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
for key in CFBundleShortVersionString CFBundleVersion; do
    plutil -replace "$key" -string "${VERSION:-0.1.0}" "$app/Contents/Info.plist"
done
codesign --force --sign - "$app"
codesign --verify --strict "$app"
