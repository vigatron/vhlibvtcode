#!/usr/bin/env bash
# Тестбенч autoenum_qwen4b_2560_tb (5 реальных TCode группы qwen4b).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/autoenum/autoenum.src
TB=tests/autoenum_qwen4b_2560_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
