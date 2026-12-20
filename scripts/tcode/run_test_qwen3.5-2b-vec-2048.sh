#!/usr/bin/env bash
# Тестбенч tcode_qwen2b_2048_tb (4 реальных TCode).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/tcode/tcode.src
TB=tests/tcode_qwen2b_2048_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
