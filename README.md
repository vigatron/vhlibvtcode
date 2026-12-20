# vhlibvtcode

![Verilog-2005](https://img.shields.io/badge/DUT_Verilog--2005_(IEEE_1364--2005)-1364FF)
![SystemVerilog-2012](https://img.shields.io/badge/TB_SystemVerilog--2012_(IEEE_1800--2012)-CC3300)
![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)
![Rev](https://img.shields.io/badge/Rev-0.0.1-informational)
![Stage](https://img.shields.io/badge/stage-1%20of%203-informational)
![Date](https://img.shields.io/badge/date-2026--12--20-informational)

Verilog-2005 DUT that accepts a TCode byte stream, reconstructs a Huffman
tree and stores it in a dual-port RAM table.
**Rev 0.0.1 — stage 1 of 3, work in progress.** See [Status](#status).

Author: Viktor Glebov / vigatron / V01G04A81, 2026
Rev: 0.0.1 (stage 1 of 3)

## Overview (target pipeline)

- Streaming TCode input: `rx_start` / `rx_en` / `rx_data[7:0]`
- Frame limit: 16 bytes (`N <= 60` internal nodes)
- Pipeline: `tcode -> autoenum -> hufftbl -> DPORT_RAM_2K`
- Node word (32 bit): `{layer, up, right, left}`
- Table limits: up to 256 nodes, `treesize = 2N + 1 <= 121`
- Frames are processed sequentially

Real TCode tree reconstruction: 47–60 clock cycles (~0.35–0.45 µs at 133 MHz) for N_nodes = 12..15.

![](docs/autoenum.png)
*`autoenum`: iterative DFS tree build (reference run).*

> **Note — lossless BF16 decompression, not quantization.**
> These vectors are **not** a Q8/Q4/INT8 (or any other low-bit) quantized
> representation of the weights. `bf16_src.bin` contains the original
> `bfloat16` values, and `bf16_e8.bin` / `bf16_sm8.bin` are simply the two
> byte fields of each 16-bit BF16 word (`{e8, sm8}` = `{sign, exp, mantissa}`),
> a reversible 1:1 split with no precision loss. TCode + Huffman is a
> **lossless entropy-coding layer** on top of those exact values: decoding
> reconstructs the original BF16 weights **bit-exactly**. By contrast, Q8/Q4
> quantization is lossy and permanently discards mantissa bits.
>
> The target hardware is an FPGA decompressor intended to run on a streaming
> TCode/Huffman pipeline in near real time: tree reconstruction alone takes
> 47–60 clock cycles (~0.35–0.45 µs at 133 MHz) for the real N = 12..15
> frames. Full BF16 output reconstruction (bitstream decode, keys, stream
> assembly) is a later stage; this revision implements the tree/table stage.



## Architecture (target, integration in progress)

The top-level DUT receives a TCode byte stream through `tcode`, which buffers
the frame and emits 2-bit node types. `autoenum` consumes these types and builds
the Huffman tree using an iterative DFS with a stack stored in `SPORT_RAM_2K`.
The resulting nodes are written by `hufftbl` through port A of `DPORT_RAM_2K`.
Port B of `DPORT_RAM_2K` is exposed to `TOP`, which provides access to the
completed tree.

| Component | Source | Role |
|---|---|---|
| `tcode` | [src/tcode.v](src/tcode.v) | TCode stream receiver, ping-pong buffer |
| `autoenum` | [src/autoenum.v](src/autoenum.v) | Huffman tree builder (iterative DFS) |
| `hufftbl` | [src/hufftbl.v](src/hufftbl.v) | Tree table logic / write port A |
| `SPORT_RAM_2K` | [src/sport_ram_2k.v](src/sport_ram_2k.v) | 512x32 single-port RAM |
| `DPORT_RAM_2K` | [src/dport_ram_2k.v](src/dport_ram_2k.v) | 512x32 dual-port RAM |
| `TOP` | [src/tcode2tblhuff.v](src/tcode2tblhuff.v) | Top-level integration |


## Repository layout

- `src/` — Verilog-2005 DUT sources
- `tests/` — SystemVerilog-2012 testbenches
- `docs/` — TCode and Huffman tree specifications
- `examples/vectors/` — reference Qwen3.5 data slices
- `scripts/` — build, lint and test scripts
- `visual/` — saved GTKWave sessions

## Requirements

- Icarus Verilog (`iverilog`, `vvp`)
- GTKWave (optional, `wave` mode)
- Python 3 (optional verification tools)

## Quick start

```bash
./scripts/run_all.sh lint   # lint DUT as Verilog-2005, TBs as SV-2012
./scripts/run_all.sh        # build and run all testbenches
./scripts/run_all.sh wave   # simulate and open GTKWave
./scripts/run_all.sh clean  # remove build/log artifacts
```

Individual testbenches live in `scripts/tcode/`, `scripts/autoenum/` and
`scripts/dport_ram_2k/`. A failing testbench terminates with `$fatal`.

## Examples data

`examples/vectors/` contains decomposed and compressed slices of Qwen3.5
model weights used as real TCode/Huffman reference vectors. These derived
data files are subject to the upstream Qwen3.5 license (Apache-2.0), while
the project source code is licensed under MIT.

Example layout (`qwen3.5-0.8b-vec-1024/`):

| File | Purpose |
|---|---|
| `bf16_src.bin` | Raw BF16 weight slice (`1024 × uint16` LE) |
| `bf16_e8.bin` | 8-bit exponent stream (`N` bytes) |
| `bf16_sm8.bin` | Sign (bit 7) + 7-bit mantissa stream (`N` bytes) |
| `GKeys.bin` | PUSHK global G-key table |
| `LIDXHuff.bin` | Local→global reindex table + packed Huffman bitstream |
| `qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt` | TCode hex list, one per block |
| `qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt` | Reference Huffman log (`cnt`, `Bitpath`) |
| `rdrp_tbl.bin` | ResoDrop RDROP table (split output) |
| `rdrp_out.bin.rdrop_log.txt` | ResoDrop split log |
| `tcode_B0_0BF23648.svg` | Huffman tree diagram, block `B0` |
| `tcode_B1_0BF91330.svg` | Huffman tree diagram, block `B1` |

The other vectors share the same layout; the number of `tcode_B*.svg` files
matches the block count (4, 5 and 8 for the 2048-, 2560- and 4096-element
slices). Full format and provenance details:
[docs/examples.md](docs/examples.md).

### PUSHK `.bf16` compression benchmarks

Compressed size in bytes for the same Qwen3.5 BF16 slices, comparing PUSHK
0.1.0 against standard archivers. Original sizes are `2 × N` bytes
(`bf16_src.bin`).

| File | Original | pushk | zip | rar | lzma | 7z | xz | zstd | brotli | bzip2 | gzip | arj |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `qwen3.5-0.8b-vec-1024.bf16` | 2 048 | 1 604 | 1 900 | 1 814 | 1 767 | 1 918 | 1 812 | 1 683 | 1 575 | 1 832 | 1 743 | 1 845 |
| `qwen3.5-2b-vec-2048.bf16` | 4 096 | 3 141 | 3 492 | 3 403 | 3 310 | 3 458 | 3 356 | 3 263 | 3 015 | 3 362 | 3 337 | 3 438 |
| `qwen3.5-4b-vec-2560.bf16` | 5 120 | 3 875 | 4 307 | 4 296 | 4 043 | 4 197 | 4 088 | 4 055 | 3 763 | 4 117 | 4 152 | 4 262 |
| `qwen3.5-9b-vec-4096.bf16` | 8 192 | 6 279 | 6 781 | 6 768 | 6 319 | 6 503 | 6 364 | 6 527 | 6 045 | 6 323 | 6 626 | 6 762 |

Tool versions and parameters: `pushk 0.1.0` (default), `zip 3.0 -9`,
`rar 7.00 -m5`, `lzma 5.4.5 -9e`, `7z 23.01 -mx9`, `xz 5.4.5 -9e`,
`zstd 1.5.5 --ultra -22`, `brotli 1.1.0 -q 11`, `bzip2 1.0.8 -9`,
`gzip 1.12 -9`, `arj 3.10 -jm`.

All PUSHK results are from the 0.1.0 demonstration pipeline, not the planned
0.2.0 feature set. Source:
`https://github.com/vigatron/pushk` (`.bf16 — BFloat16 arrays benchmarks`).


## Documentation

- [docs/TCode.md](docs/TCode.md) — TCode byte format and tree reconstruction
- [docs/HuffmanTree.md](docs/HuffmanTree.md) — node format and invariants
- [docs/examples.md](docs/examples.md) — vector file layout, formats and provenance
- [docs/autoenum_gtkw.md](docs/autoenum_gtkw.md) — GTKWave workflow
- Per-vector breakdowns:  
  [docs/tcode_qwen08b_1024.md](docs/tcode_qwen08b_1024.md),
  [docs/tcode_qwen2b_2048.md](docs/tcode_qwen2b_2048.md),
  [docs/tcode_qwen4b_2560.md](docs/tcode_qwen4b_2560.md),
  [docs/tcode_qwen9b_4096.md](docs/tcode_qwen9b_4096.md)
- Testbenches: [tests/](tests/)
- Reference vectors: [examples/vectors/](examples/vectors/)

> Internal docs in `docs/*.md` are written in Russian.

## Status

- Revision 0.0.1 — stage 1 of 3 (current scope: `tcode -> autoenum -> hufftbl -> DPORT_RAM_2K`)
- Implemented and tested: `tcode`, `autoenum`, `SPORT_RAM_2K`,
  `DPORT_RAM_2K`
- In progress: `hufftbl` and top-level `TOP` integration
- Out of scope for now: bitstream decoding, keys, output stream assembly
- Next stages: (2) `hufftbl` + `TOP` integration, (3) bitstream decode, keys, output assembly

## License

MIT — see [LICENSE](LICENSE). The reference data in `examples/vectors/`
is derived from Qwen3.5 weights and remains under Apache-2.0.
