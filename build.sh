#!/bin/bash
# Builds build/Firn.app. "./build.sh install" also copies it to ~/Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")"

flags=(-swift-version 5 -target arm64-apple-macos14)
app=build/Firn.app
icon="$app/Contents/Resources/AppIcon.icns"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

# The icon is drawn in code: brand/main.swift writes every size and iconutil packs them.
if [ ! -e "$icon" ] || [ brand/main.swift -nt "$icon" ] || [ Sources/Brand.swift -nt "$icon" ]; then
  swiftc "${flags[@]}" Sources/Brand.swift brand/main.swift -o build/brand-render
  build/brand-render build/AppIcon.iconset brand
  iconutil -c icns build/AppIcon.iconset -o "$icon"
fi

swiftc "${flags[@]}" Sources/Config.swift Sources/Bloom.swift Tests/main.swift -o build/config-check
build/config-check

cp Info.plist "$app/Contents/Info.plist"
# The version (CFBundleShortVersionString) is set by hand in Info.plist; the build number counts
# the commits, so About shows which state of the code is running.
plutil -replace CFBundleVersion -string "$(git rev-list --count HEAD 2>/dev/null || echo 1)" "$app/Contents/Info.plist"
swiftc "${flags[@]}" -O Sources/*.swift -o "$app/Contents/MacOS/Firn"
codesign --force --sign - "$app"
echo "built $app"

if [ "${1:-}" = install ]; then
  pkill -x Firn || true
  mkdir -p ~/Applications
  ditto "$app" ~/Applications/Firn.app
  open ~/Applications/Firn.app
  echo "installed ~/Applications/Firn.app"
fi
