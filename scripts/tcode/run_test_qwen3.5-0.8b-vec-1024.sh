#!/usr/bin/env bash
# Тестбенч tcode_qwen08b_1024_tb (2 реальных TCode).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/tcode/tcode.src
TB=tests/tcode_qwen08b_1024_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
