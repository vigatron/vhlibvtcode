#!/usr/bin/env bash
# Общий движок сборки и запуска тестбенчей (включая визуализацию в gtkwave).
# Напрямую не запускается: подключается из scripts/*/run_test_*.sh
#
# Обёртка обязана задать до подключения:
#   TB          - путь тестбенча относительно корня проекта
#   SRC         - массив исходников DUT относительно корня проекта
#                 (или SRC_FILE - файл со списком, по одному пути в строке,
#                  '#' начинает комментарий)
# Необязательно (есть значения по умолчанию):
#   NAME        - базовое имя артефактов:
#                 build/<NAME>.vvp, logs/<NAME>.log
#                 по умолчанию - имя тестбенча без расширения и без _tb
#   VCD_NAME    - базовое имя VCD: build/<VCD_NAME>.vcd
#                 по умолчанию - имя файла тестбенча без расширения (с _tb)
#   GTKW_NAME   - базовое имя файла visual/<GTKW_NAME>.gtkw
#                 по умолчанию - <категория>/<имя файла тестбенча без .v|.sv>,
#                 категория выводится из подпапки TB (tests/tcode/... -> tcode);
#                 для TB в корне tests/ - без префикса
#   RESULT_MODE - критерий успеха (по умолчанию passed):
#                   passed  - в логе должна быть строка "TEST PASSED"
#                   no_fail - в логе должен быть "PASSED" и не быть "x FAILED"
#
# Использование: run_test_*.sh [sim|wave|clean|help]
#   sim   (по умолчанию, он же all) - собрать и прогнать тестбенч
#   wave  - прогнать тестбенч и открыть gtkwave
#   clean - удалить артефакты сборки и лог
set -euo pipefail

_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$_LIB_DIR/.." && pwd)"
BUILD="$ROOT/build"
LOG_DIR="$ROOT/logs"
VISUAL="$ROOT/visual"

# DUT пишется на Verilog-2005, TB - на SystemVerilog-2012.
IVERILOG_FLAGS="${IVERILOG_FLAGS:--g2012 -Wall -Wno-timescale}"

# Значения по умолчанию выводятся из TB, обёртке достаточно задать TB и SRC.
if [ -z "${NAME:-}" ] && [ -n "${TB:-}" ]; then
    NAME="$(basename "$TB")"
    NAME="${NAME%.*}"        # отбрасываем .v/.sv
    NAME="${NAME%_tb}"
fi
if [ -z "${GTKW_NAME:-}" ] && [ -n "${TB:-}" ]; then
    _tb_dir="$(dirname "$TB")"
    _tb_cat="${_tb_dir#tests/}"   # tests/tcode/x -> tcode ; для корня tests/ вернёт как есть
    if [ -n "${_tb_cat:-}" ] && [ "$_tb_cat" != "$_tb_dir" ] && [ "$_tb_cat" != "." ]; then
        GTKW_NAME="$_tb_cat/$(basename "$TB")"
        GTKW_NAME="${GTKW_NAME%.*}"
    else
        GTKW_NAME="$(basename "$TB")"
        GTKW_NAME="${GTKW_NAME%.*}"
    fi
    GTKW_NAME="${GTKW_NAME%_tb}"   # visual/<name>.gtkw без суффикса _tb
    unset _tb_dir _tb_cat
fi
RESULT_MODE="${RESULT_MODE:-passed}"

# SRC_FILE - список исходников в файле (по одному пути в строке).
declare -a SRC
if [ -n "${SRC_FILE:-}" ]; then
    _src_file="$SRC_FILE"
    [ "${_src_file#/}" = "$_src_file" ] && _src_file="$ROOT/$_src_file"
    SRC=()
    while IFS= read -r _line || [ -n "$_line" ]; do
        _line="${_line%%#*}"
        _line="$(printf '%s' "$_line" | tr -d '[:space:]')"
        [ -n "$_line" ] && SRC+=("$_line")
    done < "$_src_file"
    unset _line _src_file
fi

if [ -z "${VCD_NAME:-}" ] && [ -n "${TB:-}" ]; then
    VCD_NAME="$(basename "$TB")"
    VCD_NAME="${VCD_NAME%.*}"
fi
VCD_NAME="${VCD_NAME:-$NAME}"

SIM="$BUILD/$NAME.vvp"
VCD="$BUILD/$VCD_NAME.vcd"
LOG="$LOG_DIR/$NAME.log"
GTKW="$VISUAL/$GTKW_NAME.gtkw"

need() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "ERROR: не найден $1" >&2
        exit 1
    }
}

check_config() {
    local var
    for var in NAME GTKW_NAME TB RESULT_MODE; do
        if [ -z "${!var:-}" ]; then
            echo "ERROR: обёртка не задала $var" >&2
            exit 1
        fi
    done
    if [ "${#SRC[@]}" -eq 0 ]; then
        echo "ERROR: обёртка не задала список исходников SRC" >&2
        exit 1
    fi
    case "$RESULT_MODE" in
        passed|no_fail) ;;
        *)
            echo "ERROR: неизвестный RESULT_MODE=$RESULT_MODE" >&2
            exit 1
            ;;
    esac
}

# DUT обязан оставаться в рамках Verilog-2005 (IEEE 1364-2005).
check_dut_verilog2005() {
    need iverilog
    local -a files=()
    local f
    for f in "${SRC[@]}"; do
        files+=("$ROOT/$f")
    done
    if ! iverilog -g2005 -Wall -o /dev/null "${files[@]}"; then
        echo "ERROR: DUT не компилируется как Verilog-2005: ${SRC[*]}" >&2
        exit 1
    fi
}

build() {
    need iverilog
    mkdir -p "$BUILD" "$LOG_DIR"

    local -a files=()
    local f
    for f in "${SRC[@]}"; do
        files+=("$ROOT/$f")
    done
    files+=("$ROOT/$TB")

    # shellcheck disable=SC2086
    iverilog $IVERILOG_FLAGS -o "$SIM" "${files[@]}"
}

# Критерий успеха прогона.
check_result() {
    case "$RESULT_MODE" in
        passed)
            grep -q "TEST PASSED" "$LOG"
            ;;
        no_fail)
            grep -q "PASSED" "$LOG" && ! grep -q "x FAILED" "$LOG"
            ;;
    esac
}

# vvp запускается из корня проекта: $dumpfile в TB задан
# относительно корня ("build/<NAME>.vcd").
sim() {
    check_config
    check_dut_verilog2005
    build
    # `|| true` нужен: set -euo pipefail разрушает скрипт до check_result,
    # если vvp завершится с ненулевым кодом ($fatal в TB).
    ( cd "$ROOT" && vvp "$SIM" ) | tee "$LOG" || true

    if ! check_result; then
        echo "RESULT: FAILED (лог: $LOG)"
        return 1
    fi

    echo "RESULT: PASSED"
}

# gtkwave запускается из корня проекта, чтобы нашлись
# build/<NAME>.vcd и visual/<GTKW_NAME>.gtkw.
wave() {
    if ! sim; then
        echo "WARNING: тестбенч не прошёл проверку, gtkwave открывается для анализа" >&2
    fi
    need gtkwave

    if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
        echo "WARNING: DISPLAY не задан — gtkwave не сможет открыть окно" >&2
    fi

    local gwlog="$LOG_DIR/$NAME.gtkwave.log"
    mkdir -p "$LOG_DIR"

    local -a gwargs=()
    # Сразу показать всю трассу, а не первые пикосекунды.
    if [ -f "$_LIB_DIR/gtkw_fit.tcl" ]; then
        gwargs+=( -S "$_LIB_DIR/gtkw_fit.tcl" )
    fi
    gwargs+=( "$VCD" )
    if [ -f "$GTKW" ]; then
        gwargs+=( "$GTKW" )
    else
        echo "WARNING: не найден $GTKW, открывается пустая сессия gtkwave" >&2
    fi

    # Отдельная сессия, stdin из /dev/null, вывод в лог: окно gtkwave
    # не должно зависеть от stdout вызывающего терминала/пайпа.
    if command -v setsid >/dev/null 2>&1; then
        ( cd "$ROOT" && setsid -f gtkwave "${gwargs[@]}" >"$gwlog" 2>&1 </dev/null )
    else
        ( cd "$ROOT" && nohup gtkwave "${gwargs[@]}" >"$gwlog" 2>&1 </dev/null & )
    fi

    # Оконный менеджер не всегда выводит новое окно поверх редактора —
    # поднимаем его по заголовку (X11, без wmctrl/xdotool).
    if command -v python3 >/dev/null 2>&1 && [ -f "$_LIB_DIR/raise_window.py" ]; then
        python3 "$_LIB_DIR/raise_window.py" >/dev/null 2>&1 || true
    fi

    # Быстрая диагностика: gtkwave не смог открыть дисплей и сразу упал.
    if grep -qi "cannot open display" "$gwlog" 2>/dev/null; then
        echo " ERROR: gtkwave не смог открыть дисплей:" >&2
        sed 's/^/   /' "$gwlog" >&2
        return 1
    fi

    echo "gtkwave: осциллограмма $VCD (лог: $gwlog)"
}

clean() {
    rm -f "$SIM" "$VCD" "$LOG"
}

usage() {
    cat <<EOF
Использование: $(basename "$0") [команда]

Список сигналов gtkwave: visual/$GTKW_NAME.gtkw
Тестбенч: $TB
Артефакты: build/$NAME.vvp, build/$VCD_NAME.vcd
Лог:       logs/$NAME.log

Команды:
  sim   (по умолчанию, он же all) - собрать и прогнать тестбенч
  wave  - прогнать тестбенч и открыть gtkwave
  clean - удалить артефакты сборки и лог
  help  - показать эту справку
EOF
}

tb_main() {
    case "${1:-sim}" in
        all|sim)
            sim
            ;;
        wave)
            wave
            ;;
        clean)
            clean
            ;;
        -h|--help|help)
            usage
            ;;
        *)
            echo "ERROR: неизвестная команда: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
}
