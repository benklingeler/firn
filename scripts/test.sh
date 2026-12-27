#!/bin/bash
# Compiles and runs Tests/main.swift: config, presets, layers, the glow and the icon. build.sh calls it before each build.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
swiftc -swift-version 5 -target arm64-apple-macos14 Sources/Config.swift Sources/Bloom.swift Sources/Brand.swift Tests/main.swift -o build/config-check
build/config-check
