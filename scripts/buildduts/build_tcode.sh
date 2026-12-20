#!/usr/bin/env bash
# Сборка DUT tcode как Verilog-2005.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
BUILD="$ROOT/build"
OUT="$BUILD/tcode.vvp"

if ! command -v iverilog >/dev/null 2>&1; then
    echo "ERROR: не найден iverilog" >&2
    exit 1
fi

mkdir -p "$BUILD"
iverilog -g2005 -Wall -s tcode -o "$OUT" "$ROOT/src/tcode.v"
echo "OK: $OUT"
