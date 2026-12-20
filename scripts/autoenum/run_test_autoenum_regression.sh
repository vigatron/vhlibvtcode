#!/usr/bin/env bash
# Тестбенч autoenum_regression_tb (границы, паузы, ошибки, back-to-back).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/autoenum/autoenum.src
TB=tests/autoenum_regression_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
