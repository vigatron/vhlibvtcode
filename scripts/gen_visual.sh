#!/usr/bin/env bash
# Перегенерация visual/*.gtkw (канонический формат GTKWave 3.3.x).
# Массивы в портах DUT запрещены (Verilog-2005), а Icarus не пишет памяти
# в VCD, поэтому ключевые внутренние регистры tcode выведены в тестбенчах
# отладочными шинами dbg_*.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILTER="${1:-}"

want() {
    [ -z "$FILTER" ] || [ "$1" = "$FILTER" ]
}

# [dumpfile] в .gtkw относительный к самому .gtkw (../build/<name>_tb.vcd),
# поэтому gtkwave находит VCD и из корня, и из visual/ (GTKWave ищет
# сначала в CWD, затем относительно каталога savefile).

gen() {
    local tb="$1"          # tcode_qwen08b_1024_tb
    local base="$2"        # tcode_qwen08b_1024
    local title="$3"
    local out="$ROOT/visual/$base.gtkw"

    want "$base" || return 0

    {
        echo '[*]'
        echo "[*] vhlibvtcode - $title"
        echo '[*]'
        echo "[dumpfile] \"../build/${base}_tb.vcd\""
        echo '[timestart] 0'
        echo '[size] 1600 900'
        echo '[pos] -1 -1'
        echo '[sst_expanded] 1'
        echo '[sst_vpaned_height] 320'
        echo '@28'
        echo "$tb.clk"
        echo "$tb.rst"
        echo '[color] 7'
        echo "$tb.rx_start"
        echo '[color] 3'
        echo "$tb.rx_en"
        echo '@22'
        echo '[color] 3'
        echo "$tb.rx_data[7:0]"
        echo '@28'
        echo '[color] 2'
        echo "$tb.tavail"
        echo '@29'
        echo '[color] 5'
        echo "$tb.rd"
        echo '@28'
        echo '[color] 5'
        echo "$tb.obus[1:0]"
        echo "$tb.dbg_slot_wr"
        echo "$tb.dbg_slot_rd"
        echo "$tb.dbg_wr_active"
        echo "$tb.dbg_wr_ptr[4:0]"
        echo "$tb.dbg_act0"
        echo "$tb.dbg_act1"
        echo "$tb.dbg_n0[7:0]"
        echo "$tb.dbg_n1[7:0]"
        echo "$tb.dbg_nb0[4:0]"
        echo "$tb.dbg_nb1[4:0]"
        echo "$tb.tlen[7:0]"
        echo "$tb.dbg_rd_ptr[6:0]"
        echo "$tb.dbg_cur_byte[7:0]"
        echo "$tb.busy"
        echo "$tb.error"
        echo "$tb.dbg_buf0[7:0]"
        echo "$tb.dbg_buf1[7:0]"
        echo "$tb.dbg_buf16[7:0]"
        echo "$tb.dbg_buf17[7:0]"
    } > "$out"
    echo "written: visual/$base.gtkw"
}

gen_autoenum() {
    local tb="$1"          # autoenum_qwen08b_1024_tb
    local base="$2"        # autoenum_qwen08b_1024
    local title="$3"
    local out="$ROOT/visual/$base.gtkw"

    want "$base" || return 0

    {
        echo '[*]'
        echo "[*] vhlibvtcode - $title"
        echo '[*]'
        echo "[dumpfile] \"../build/${base}_tb.vcd\""
        echo '[timestart] 0'
        echo '[size] 1600 900'
        echo '[pos] -1 -1'
        echo '[sst_expanded] 1'
        echo '[sst_vpaned_height] 320'
        echo '@28'
        echo "$tb.clk"
        echo "$tb.rst"
        echo "$tb.tlen[7:0]"
        echo "$tb.tavail"
        echo "$tb.code[1:0]"
        echo "$tb.rd"
        echo "$tb.wr_en"
        echo "$tb.wr_addr[8:0]"
        echo "$tb.wr_data[31:0]"
        echo "$tb.sp_we"
        echo "$tb.sp_addr[8:0]"
        echo "$tb.sp_wdata[31:0]"
        echo "$tb.sp_rdata[31:0]"
        echo "$tb.busy"
        echo "$tb.done"
        echo "$tb.error"
        echo "$tb.dbg_state[3:0]"
        echo "$tb.dbg_n[7:0]"
        echo "$tb.dbg_rootidx[6:0]"
        echo "$tb.dbg_sizesyms[6:0]"
        echo "$tb.dbg_alloc[6:0]"
        echo "$tb.dbg_leafc[6:0]"
        echo "$tb.dbg_cur[6:0]"
        echo "$tb.dbg_layer[5:0]"
        echo "$tb.dbg_up[6:0]"
        echo "$tb.dbg_lch[6:0]"
        echo "$tb.dbg_rch[6:0]"
        echo "$tb.dbg_sp[9:0]"
        echo "$tb.dbg_req_cnt[7:0]"
        echo "$tb.dbg_use_cnt[7:0]"
        echo "$tb.dbg_code_rdy"
    } > "$out"
    echo "written: visual/$base.gtkw"
}

gen_dport() {
    local tb="$1"          # dport_ram_2k_tb
    local base="$2"        # dport_ram_2k
    local title="$3"
    local out="$ROOT/visual/$base.gtkw"

    want "$base" || return 0

    {
        echo '[*]'
        echo "[*] vhlibvtcode - $title"
        echo '[*]'
        echo "[dumpfile] \"../build/${base}_tb.vcd\""
        echo '[timestart] 0'
        echo '[size] 1600 900'
        echo '[pos] -1 -1'
        echo '[sst_expanded] 1'
        echo '[sst_vpaned_height] 320'
        echo '@28'
        echo "$tb.clk"
        echo "$tb.we_a"
        echo "$tb.addr_a[8:0]"
        echo "$tb.wdata_a[31:0]"
        echo "$tb.rdata_a[31:0]"
        echo "$tb.we_b"
        echo "$tb.addr_b[8:0]"
        echo "$tb.wdata_b[31:0]"
        echo "$tb.rdata_b[31:0]"
    } > "$out"
    echo "written: visual/$base.gtkw"
}

gen tcode_qwen08b_1024_tb tcode_qwen08b_1024 "tcode: qwen3.5-0.8b-vec-1024 (2 TCode)"
gen tcode_qwen2b_2048_tb  tcode_qwen2b_2048  "tcode: qwen3.5-2b-vec-2048 (4 TCode)"
gen tcode_qwen4b_2560_tb  tcode_qwen4b_2560  "tcode: qwen3.5-4b-vec-2560 (5 TCode)"
gen tcode_qwen9b_4096_tb  tcode_qwen9b_4096  "tcode: qwen3.5-9b-vec-4096 (8 TCode)"
gen tcode_qwen08b_1024_fast_tb  tcode_qwen08b_1024_fast  "tcode: qwen3.5-0.8b-vec-1024 fast (2 TCode, spлошной rx_en)"
gen tcode_qwen2b_2048_fast_tb  tcode_qwen2b_2048_fast  "tcode: qwen3.5-2b-vec-2048 fast (4 TCode, spлошной rx_en)"
gen tcode_qwen4b_2560_fast_tb  tcode_qwen4b_2560_fast  "tcode: qwen3.5-4b-vec-2560 fast (5 TCode, spлошной rx_en)"
gen tcode_qwen9b_4096_fast_tb  tcode_qwen9b_4096_fast  "tcode: qwen3.5-9b-vec-4096 fast (8 TCode, spлошной rx_en)"
gen tcode_regression_tb   tcode_regression   "tcode: регрессия (границы, паузы, поток, ping-pong, E1–E5)"

gen_autoenum autoenum_qwen08b_1024_tb autoenum_qwen08b_1024 "autoenum: qwen3.5-0.8b-vec-1024 (2 TCode)"
gen_autoenum autoenum_qwen2b_2048_tb  autoenum_qwen2b_2048  "autoenum: qwen3.5-2b-vec-2048 (4 TCode)"
gen_autoenum autoenum_qwen4b_2560_tb  autoenum_qwen4b_2560  "autoenum: qwen3.5-4b-vec-2560 (5 TCode)"
gen_autoenum autoenum_qwen9b_4096_tb  autoenum_qwen9b_4096  "autoenum: qwen3.5-9b-vec-4096 (8 TCode)"
gen_autoenum autoenum_regression_tb   autoenum_regression   "autoenum: регрессия (границы, паузы, ошибки, back-to-back)"

gen_dport dport_ram_2k_tb dport_ram_2k "dport_ram_2k: dual-port RAM 512x32"
