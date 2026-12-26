#!/bin/bash
# Draws the pictures of the README into docs/media, or into the folder given. Needs ffmpeg.
# Windows open for about 15 seconds. Use a Retina display, or the pictures get half the pixels.
set -euo pipefail
cd "$(dirname "$0")/.."

out=${1:-docs/media}
mkdir -p build "$out"
swiftc -swift-version 5 -target arm64-apple-macos14 Sources/{Config,Bloom,Snow,Brand,Settings}.swift demo/main.swift -o build/demo

build/demo settings "$out/settings-light.png" light
build/demo settings "$out/settings-dark.png" dark

build/demo still build/blizzard.png blizzard
sips --resampleWidth 1660 -s format jpeg -s formatOptions 80 build/blizzard.png --out "$out/blizzard.jpg" >/dev/null

build/demo video "$out/firn.mp4" 8
# GitHub plays no video from a repo inside a README, so the README shows a GIF.
ffmpeg -y -loglevel error -t 7 -i "$out/firn.mp4" \
  -vf "fps=15,scale=720:-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" "$out/firn.gif"
ls -lh "$out"
