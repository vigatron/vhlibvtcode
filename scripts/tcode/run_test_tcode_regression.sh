#!/usr/bin/env bash
# Тестбенч tcode_regression_tb (границы, паузы, потоковое чтение, ping-pong, E1–E5).
# См. scripts/tb_lib.sh
SRC_FILE=scripts/tcode/tcode.src
TB=tests/tcode_regression_tb.sv

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
