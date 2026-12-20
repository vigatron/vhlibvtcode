#!/usr/bin/env bash
# Тестбенч dport_ram_2k_tb (Dual Port RAM 512 x 32).
# См. scripts/tb_lib.sh
SRC=(src/dport_ram_2k.v)
TB=tests/dport_ram_2k_tb.sv
RESULT_MODE=passed

source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tb_lib.sh"
tb_main "$@"
