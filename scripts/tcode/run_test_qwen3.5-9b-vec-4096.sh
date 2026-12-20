#!/usr/bin/env bash
# Тестбенч tcode_qwen9b_4096_tb (8 реальных TCode).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/tcode/tcode.src
TB=tests/tcode_qwen9b_4096_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
