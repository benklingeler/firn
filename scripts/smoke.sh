#!/bin/bash
# Starts build/Firn.app for a few seconds and checks that it shows snow windows. Needs ./build.sh first.
# It runs a copy with its own bundle ID and home folder, so an installed Firn and its settings stay untouched.
set -euo pipefail
cd "$(dirname "$0")/.."

home=$(mktemp -d)
pid=
cleanup() {
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
  rm -r "$home"
}
trap cleanup EXIT

ditto build/Firn.app "$home/Firn.app"
plutil -replace CFBundleIdentifier -string com.benklingeler.firn.smoke "$home/Firn.app/Contents/Info.plist"
codesign --force --sign - "$home/Firn.app" 2>/dev/null

# A config file that exists keeps the Settings window closed, and the two pauses must not hide the snow.
config="$home/.config/firn/config.json"
mkdir -p "$(dirname "$config")"
echo '{"pauseInLowPowerMode": false, "respectReduceMotion": false}' > "$config"

swiftc Tests/smoke.swift -o build/smoke
CFFIXED_USER_HOME="$home" "$home/Firn.app/Contents/MacOS/Firn" &
pid=$!
build/smoke "$pid" "$config"
