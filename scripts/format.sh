#!/bin/bash
# Formats all Swift files. The rules are in .swift-format.
set -euo pipefail
cd "$(dirname "$0")/.."

swift format --in-place --recursive Sources Tests brand demo
