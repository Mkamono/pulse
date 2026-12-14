#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

app="dist/Pulse.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

mkdir -p .build
xcrun swiftc -module-cache-path .build/cache -target arm64-apple-macos14 -O \
  -import-objc-header Sources/Stats.h Sources/*.swift -o "$app/Contents/MacOS/Pulse"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"

if [[ -n "${VERSION:-}" ]]; then
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$app/Contents/Info.plist"
  plutil -replace CFBundleVersion -string "$VERSION" "$app/Contents/Info.plist"
fi

codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
