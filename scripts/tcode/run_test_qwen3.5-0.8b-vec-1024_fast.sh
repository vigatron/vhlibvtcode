#!/usr/bin/env bash
# Тестбенч tcode_qwen08b_1024_fast_tb (2 реальных TCode, режим fast rx_en=1 без пауз).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/tcode/tcode.src
TB=tests/tcode_qwen08b_1024_fast_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
