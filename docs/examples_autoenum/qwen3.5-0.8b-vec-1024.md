# qwen3.5-0.8b-vec-1024

## Описание

Векторный пример `qwen3.5-0.8b-vec-1024`: 2 кадра TCode.

- Источник TCode: [`examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt`](../../examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt)
- Лог Huffman: [`examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt`](../../examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt)
- TCode: 2
- Шагов autoenum: 24
- Алгоритм: [`TCode.md`](../TCode.md) §5, [`HuffmanTree.md`](../HuffmanTree.md)

## TCode 0BF23648

- TCode: [`0BF23648`](../tcode_qwen08b_1024.md) — типы `BBFRFBLRLFRF`; `N=12`, `sizesyms=13`, `rootidx=24`, `treesize=25`.
- Лог: [`qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt`](../../examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt), `Block #0`, `cnt=13`.
- Старт: `cur=24`, `alloc=23`, `layer=0`, `leafc=0`, `стек=[]`.

| # | k | t | cur | layer | действие | alloc' | leafc' | стек' |
|---|--:|--:|----:|------:|----------|-------:|-------:|-------|
| 1 | 0 | B (11) | 24 | 0 | cur[24].l=23; узел 23: up=24, layer=1; push (24,0); cur=23 | 22 | 0 | (24,0) |
| 2 | 1 | B (11) | 23 | 1 | cur[23].l=22; узел 22: up=23, layer=2; push (23,1); cur=22 | 21 | 0 | (24,0), (23,1) |
| 3 | 2 | F (00) | 22 | 2 | cur[22].l=0, .r=1; листья 0,1: up=22, layer=3; pop (23,1); right=21: up=23, layer=2; 23.r=21; cur=21 | 20 | 2 | (24,0) |
| 4 | 3 | R (10) | 21 | 2 | cur[21].l=2, .r=20; лист 2: up=21, layer=3; узел 20: up=21, layer=3; cur=20 | 19 | 3 | (24,0) |
| 5 | 4 | F (00) | 20 | 3 | cur[20].l=3, .r=4; листья 3,4: up=20, layer=4; pop (24,0); right=19: up=24, layer=1; 24.r=19; cur=19 | 18 | 5 | — |
| 6 | 5 | B (11) | 19 | 1 | cur[19].l=18; узел 18: up=19, layer=2; push (19,1); cur=18 | 17 | 5 | (19,1) |
| 7 | 6 | L (01) | 18 | 2 | cur[18].l=17, .r=5; узел 17: up=18, layer=3; лист 5: up=18, layer=3; cur=17 | 16 | 6 | (19,1) |
| 8 | 7 | R (10) | 17 | 3 | cur[17].l=6, .r=16; лист 6: up=17, layer=4; узел 16: up=17, layer=4; cur=16 | 15 | 7 | (19,1) |
| 9 | 8 | L (01) | 16 | 4 | cur[16].l=15, .r=7; узел 15: up=16, layer=5; лист 7: up=16, layer=5; cur=15 | 14 | 8 | (19,1) |
| 10 | 9 | F (00) | 15 | 5 | cur[15].l=8, .r=9; листья 8,9: up=15, layer=6; pop (19,1); right=14: up=19, layer=2; 19.r=14; cur=14 | 13 | 10 | — |
| 11 | 10 | R (10) | 14 | 2 | cur[14].l=10, .r=13; лист 10: up=14, layer=3; узел 13: up=14, layer=3; cur=13 | 12 | 11 | — |
| 12 | 11 | F (00) | 13 | 3 | cur[13].l=11, .r=12; листья 11,12: up=13, layer=4; стек пуст → ГОТОВО | 12 | 13 | — |

Итог: `alloc=12=N`, `leafc=13=sizesyms`, стек пуст, шагов `12=N`.

Сверка с логом: `cnt=13`, `Bitpath` = `{000 001 010 0110 0111 1000 100100 100101 10011 101 110 1110 1111}` — совпадает с множеством путей листьев дерева.

Готовое дерево: [`examples_hufftbl/qwen3.5-0.8b-vec-1024.md#tcode-0bf23648`](../examples_hufftbl/qwen3.5-0.8b-vec-1024.md#tcode-0bf23648).

## TCode 0BF91330

- TCode: [`0BF91330`](../tcode_qwen08b_1024.md) — типы `BBRLFLFBFBFF`; `N=12`, `sizesyms=13`, `rootidx=24`, `treesize=25`.
- Лог: [`qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt`](../../examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt), `Block #1`, `cnt=13`.
- Старт: `cur=24`, `alloc=23`, `layer=0`, `leafc=0`, `стек=[]`.

| # | k | t | cur | layer | действие | alloc' | leafc' | стек' |
|---|--:|--:|----:|------:|----------|-------:|-------:|-------|
| 1 | 0 | B (11) | 24 | 0 | cur[24].l=23; узел 23: up=24, layer=1; push (24,0); cur=23 | 22 | 0 | (24,0) |
| 2 | 1 | B (11) | 23 | 1 | cur[23].l=22; узел 22: up=23, layer=2; push (23,1); cur=22 | 21 | 0 | (24,0), (23,1) |
| 3 | 2 | R (10) | 22 | 2 | cur[22].l=0, .r=21; лист 0: up=22, layer=3; узел 21: up=22, layer=3; cur=21 | 20 | 1 | (24,0), (23,1) |
| 4 | 3 | L (01) | 21 | 3 | cur[21].l=20, .r=1; узел 20: up=21, layer=4; лист 1: up=21, layer=4; cur=20 | 19 | 2 | (24,0), (23,1) |
| 5 | 4 | F (00) | 20 | 4 | cur[20].l=2, .r=3; листья 2,3: up=20, layer=5; pop (23,1); right=19: up=23, layer=2; 23.r=19; cur=19 | 18 | 4 | (24,0) |
| 6 | 5 | L (01) | 19 | 2 | cur[19].l=18, .r=4; узел 18: up=19, layer=3; лист 4: up=19, layer=3; cur=18 | 17 | 5 | (24,0) |
| 7 | 6 | F (00) | 18 | 3 | cur[18].l=5, .r=6; листья 5,6: up=18, layer=4; pop (24,0); right=17: up=24, layer=1; 24.r=17; cur=17 | 16 | 7 | — |
| 8 | 7 | B (11) | 17 | 1 | cur[17].l=16; узел 16: up=17, layer=2; push (17,1); cur=16 | 15 | 7 | (17,1) |
| 9 | 8 | F (00) | 16 | 2 | cur[16].l=7, .r=8; листья 7,8: up=16, layer=3; pop (17,1); right=15: up=17, layer=2; 17.r=15; cur=15 | 14 | 9 | — |
| 10 | 9 | B (11) | 15 | 2 | cur[15].l=14; узел 14: up=15, layer=3; push (15,2); cur=14 | 13 | 9 | (15,2) |
| 11 | 10 | F (00) | 14 | 3 | cur[14].l=9, .r=10; листья 9,10: up=14, layer=4; pop (15,2); right=13: up=15, layer=3; 15.r=13; cur=13 | 12 | 11 | — |
| 12 | 11 | F (00) | 13 | 3 | cur[13].l=11, .r=12; листья 11,12: up=13, layer=4; стек пуст → ГОТОВО | 12 | 13 | — |

Итог: `alloc=12=N`, `leafc=13=sizesyms`, стек пуст, шагов `12=N`.

Сверка с логом: `cnt=13`, `Bitpath` = `{000 00100 00101 0011 0100 0101 011 100 101 1100 1101 1110 1111}` — совпадает с множеством путей листьев дерева.

Готовое дерево: [`examples_hufftbl/qwen3.5-0.8b-vec-1024.md#tcode-0bf91330`](../examples_hufftbl/qwen3.5-0.8b-vec-1024.md#tcode-0bf91330).

Назад: [`README.md`](README.md)
