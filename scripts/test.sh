#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/cache -import-objc-header Sources/Stats.h Sources/Sampler.swift tests/main.swift -o .build/sampling-test
.build/sampling-test
