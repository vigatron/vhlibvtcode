#!/usr/bin/env bash
# Открыть сохранённую сессию visual/<name>.gtkw из любого каталога.
#
#   ./scripts/gtkwave.sh tcode_qwen08b_1024
#   ./scripts/gtkwave.sh visual/tcode_qwen08b_1024.gtkw
#
# Путь в [dumpfile] внутри .gtkw относительный к savefile (../build/<name>_tb.vcd),
# поэтому gtkwave находит VCD из любого каталога.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ $# -lt 1 ]; then
    echo "Использование: $(basename "$0") <name|path.gtkw> [опции gtkwave]" >&2
    echo "Доступные сессии:" >&2
    for f in "$ROOT"/visual/*.gtkw; do
        [ -f "$f" ] && echo "  $(basename "${f%.gtkw}")" >&2
    done
    exit 2
fi

NAME="$1"
shift
NAME="${NAME##*/}"          # отбросить каталог
NAME="${NAME%.gtkw}"        # отбросить расширение

GTKW="$ROOT/visual/$NAME.gtkw"
if [ ! -f "$GTKW" ]; then
    echo "ERROR: нет сессии $GTKW" >&2
    exit 1
fi

# Путь к VCD берём из [dumpfile] сессии (он относительный к visual/),
# с fallback на build/<name>_tb.vcd и build/<name>.vcd.
DUMP_REL="$(sed -n 's/^\[dumpfile\] "\(.*\)"/\1/p' "$GTKW" | head -n 1 || true)"
VCD=""
if [ -n "$DUMP_REL" ]; then
    case "$DUMP_REL" in
        /*) VCD="$DUMP_REL" ;;
        *)  VCD="$ROOT/visual/$DUMP_REL" ;;
    esac
fi
if [ -z "$VCD" ] || [ ! -f "$VCD" ]; then
    if [ -f "$ROOT/build/${NAME}_tb.vcd" ]; then
        VCD="$ROOT/build/${NAME}_tb.vcd"
    elif [ -f "$ROOT/build/${NAME}.vcd" ]; then
        VCD="$ROOT/build/${NAME}.vcd"
    fi
fi
if [ -z "$VCD" ] || [ ! -f "$VCD" ]; then
    echo "ERROR: нет VCD (ожидается $ROOT/build/${NAME}_tb.vcd)" >&2
    echo "Сначала прогони: ./scripts/run_all.sh sim" >&2
    exit 1
fi
VCD="$(cd "$(dirname "$VCD")" && pwd)/$(basename "$VCD")"

cd "$ROOT"

ARGS=()
if [ -f "$SCRIPT_DIR/gtkw_fit.tcl" ]; then
    ARGS+=( -S "$SCRIPT_DIR/gtkw_fit.tcl" )
fi
exec gtkwave "${ARGS[@]}" "$VCD" "$GTKW" "$@"
