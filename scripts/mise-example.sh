#!/bin/bash
set -euo pipefail
version=${1:?version}
hash=$(awk '{print $1}' "dist/Pulse-$version-arm64.zip.sha256")
cat <<TOML
[bootstrap.packages."macos-app:pulse"]
version = "$version"
url = "https://github.com/Mkamono/pulse/releases/download/v{{version}}/Pulse-{{version}}-arm64.zip"
sha256 = "$hash"
artifact = "Pulse.app"
os = "macos/arm64"
TOML
