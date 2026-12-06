#!/bin/bash
# Builds build/Snowfall.app. "./build.sh install" also copies it to ~/Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")"

flags=(-swift-version 5 -target arm64-apple-macos14)
app=build/Snowfall.app
mkdir -p "$app/Contents/MacOS"

swiftc "${flags[@]}" Sources/Config.swift Sources/Bloom.swift Tests/main.swift -o build/config-check
build/config-check

cp Info.plist "$app/Contents/Info.plist"
# The version (CFBundleShortVersionString) is set by hand in Info.plist; the build number counts
# the commits, so About shows which state of the code is running.
plutil -replace CFBundleVersion -string "$(git rev-list --count HEAD)" "$app/Contents/Info.plist"
swiftc "${flags[@]}" -O Sources/*.swift -o "$app/Contents/MacOS/Snowfall"
codesign --force --sign - "$app"
echo "built $app"

if [ "${1:-}" = install ]; then
  pkill -x Snowfall || true
  mkdir -p ~/Applications
  ditto "$app" ~/Applications/Snowfall.app
  open ~/Applications/Snowfall.app
  echo "installed ~/Applications/Snowfall.app"
fi
