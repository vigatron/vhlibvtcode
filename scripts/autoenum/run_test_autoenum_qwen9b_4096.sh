#!/usr/bin/env bash
# Тестбенч autoenum_qwen9b_4096_tb (8 реальных TCode группы qwen9b).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/autoenum/autoenum.src
TB=tests/autoenum_qwen9b_4096_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
