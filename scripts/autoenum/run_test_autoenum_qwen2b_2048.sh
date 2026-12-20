#!/usr/bin/env bash
# Тестбенч autoenum_qwen2b_2048_tb (4 реальных TCode группы qwen2b).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/autoenum/autoenum.src
TB=tests/autoenum_qwen2b_2048_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
