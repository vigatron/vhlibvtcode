#!/usr/bin/env bash
# Тестбенч autoenum_qwen08b_1024_tb (2 реальных TCode группы qwen0.8b).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/autoenum/autoenum.src
TB=tests/autoenum_qwen08b_1024_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
