#!/usr/bin/env bash
# Проверка стандартов проекта:
#   src/   - Verilog-2005 (IEEE 1364-2005), компиляция через iverilog -g2005
#   tests/ - SystemVerilog-2012 (IEEE 1800-2012), iverilog -g2012
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

need() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "ERROR: не найден $1" >&2
        exit 1
    }
}
need iverilog

shopt -s nullglob
DUT=( "$ROOT"/src/*.v )
TB=( "$ROOT"/tests/*.sv )

if [ ${#DUT[@]} -eq 0 ]; then
    echo "ERROR: нет исходников DUT в src/*.v" >&2
    exit 1
fi

# DUT не должен содержать SystemVerilog: собираем чистым 1364-2005.
echo "Linting DUT (Verilog-2005): ${#DUT[@]} файл(ов)"
iverilog -g2005 -Wall -o /dev/null "${DUT[@]}"

# Тестбенчи компилируются вместе с DUT как SystemVerilog-2012.
if [ ${#TB[@]} -gt 0 ]; then
    echo "Linting testbenches (SystemVerilog-2012): ${#TB[@]} файл(ов)"
    for tb in "${TB[@]}"; do
        echo "  - $(basename "$tb")"
        iverilog -g2012 -Wall -Wno-timescale -o /dev/null "$tb" "${DUT[@]}"
    done
fi

echo "LINT OK"
