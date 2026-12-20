#!/usr/bin/env bash
# =============================================================
# build_wave.sh — сборка всего необходимого для просмотра GTKWave:
#   * lint DUT/TB;
#   * сборка и прогон всех тестбенчей (build/*.vvp, build/*.vcd);
#   * проверка наличия сохранённых сессий visual/*.gtkw и их VCD;
#   * генерация только отсутствующих стандартных сессий.
# Использование:
#   ./scripts/build_wave.sh
#   ./scripts/gtkwave.sh <name>
# =============================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$ROOT"

echo "============================================================"
echo "1/3 Проверка стандартов (lint)..."
echo "============================================================"
./scripts/run_all.sh lint

echo ""
echo "============================================================"
echo "2/3 Сборка и прогон всех тестбенчей (sim)..."
echo "============================================================"
./scripts/run_all.sh sim

echo ""
echo "============================================================"
echo "3/3 Проверка сессий GTKWave и VCD..."
echo "============================================================"

# Стандартные сессии (генерируются scripts/gen_visual.sh):
#   tcode_qwen08b_1024, tcode_qwen2b_2048,
#   tcode_qwen4b_2560, tcode_qwen9b_4096, tcode_regression,
#   autoenum_qwen08b_1024, autoenum_qwen2b_2048,
#   autoenum_qwen4b_2560, autoenum_qwen9b_4096, autoenum_regression.
KNOWN_SESSIONS=(
    tcode_qwen08b_1024
    tcode_qwen2b_2048
    tcode_qwen4b_2560
    tcode_qwen9b_4096
    tcode_regression
    autoenum_qwen08b_1024
    autoenum_qwen2b_2048
    autoenum_qwen4b_2560
    autoenum_qwen9b_4096
    autoenum_regression
)

# Генерируем только отсутствующие сессии, существующие не перезаписываем.
for name in "${KNOWN_SESSIONS[@]}"; do
    if [ ! -f "$ROOT/visual/$name.gtkw" ]; then
        ./scripts/gen_visual.sh "$name"
    fi
done

# Проверяем, что для каждой существующей сессии есть VCD.
missing=0
for gtkw in "$ROOT"/visual/*.gtkw; do
    [ -f "$gtkw" ] || continue
    name="$(basename "$gtkw" .gtkw)"
    dump_rel="$(sed -n 's/^\[dumpfile\] "\(.*\)"/\1/p' "$gtkw" | head -n 1 || true)"
    if [ -z "$dump_rel" ]; then
        echo "ERROR: в visual/$name.gtkw не задан [dumpfile]" >&2
        missing=1
        continue
    fi
    case "$dump_rel" in
        /*) vcd="$dump_rel" ;;
        *)  vcd="$ROOT/visual/$dump_rel" ;;
    esac
    if [ ! -f "$vcd" ]; then
        echo "ERROR: нет VCD для visual/$name.gtkw: $dump_rel" >&2
        missing=1
    fi
done

if [ "$missing" -ne 0 ]; then
    echo "ERROR: не все сессии обеспечены VCD." >&2
    exit 1
fi

echo ""
echo "============================================================"
echo "Готово. Доступные сессии GTKWave:"
echo "============================================================"
for gtkw in "$ROOT"/visual/*.gtkw; do
    [ -f "$gtkw" ] || continue
    name="$(basename "$gtkw" .gtkw)"
    echo "  ./scripts/gtkwave.sh $name"
done
echo "============================================================"
