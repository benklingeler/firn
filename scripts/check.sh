#!/bin/bash
# Everything that has to pass before a commit: format, documents, tests, build and a short run of the app.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive Sources Tests brand demo &
format=$!
scripts/check-docs.sh &
documents=$!
# The demo draws the README pictures and is not part of the app, so a change in Sources can break it unseen.
swiftc -typecheck -swift-version 5 -target arm64-apple-macos14 Sources/{Config,Bloom,Snow,Brand,Settings}.swift demo/main.swift &
demo=$!

./build.sh
wait "$format" || { echo "Format: run scripts/format.sh, then fix what is left by hand." >&2; exit 1; }
wait "$documents"
wait "$demo"
scripts/smoke.sh
echo "all checks ok"
