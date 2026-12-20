# Примеры hufftbl (готовые Huffman Tree)

Готовые деревья для всех реальных TCode из [`examples/vectors/`](../../examples/vectors/), построенные пошаговым `autoenum` из [`../examples_autoenum/README.md`](../examples_autoenum/README.md).

Каждое дерево сверено с реальным логом `*_log_huffm.txt`: `cnt` совпадает с `sizesyms`, а множество путей листьев — с `Bitpath` из лога. В логе внутренние узлы пронумерованы в порядке слития по весам, поэтому сравнение выполняется по путям листьев, а не по индексам внутренних узлов.

Всего: **19 TCode** в 4 группах, **505 строк узлов**.

## Формат

Формат узла и инварианты — [`HuffmanTree.md`](../HuffmanTree.md).

Слово 32 бита: `{layer, up, right, left}`.

| Биты | Поле | Смысл |
|------|------|-------|
| `[31:24]` | `layer` | глубина узла; корень = 0, у листа = длина кода |
| `[23:16]` | `up` | индекс родителя; у корня 0 |
| `[15:8]` | `right` | индекс правого ребёнка |
| `[7:0]` | `left` | индекс левого ребёнка |

Индексы: `0 … sizesyms-1` — листья, `sizesyms … rootidx-1` — внутренние узлы, `rootidx` — корень; `treesize = rootidx + 1 = 2N + 1`.

## Группы

| Файл | Источник TCode | TCode | Строк дерева | treesize |
|------|----------------|------:|-------------:|---------:|
| [`qwen3.5-0.8b-vec-1024.md`](qwen3.5-0.8b-vec-1024.md) | `examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt` | 2 | 50 | 25–25 |
| [`qwen3.5-2b-vec-2048.md`](qwen3.5-2b-vec-2048.md) | `examples/vectors/qwen3.5-2b-vec-2048/qwen3.5-2b-vec-2048.bf16_log_tcode.txt` | 4 | 110 | 25–31 |
| [`qwen3.5-4b-vec-2560.md`](qwen3.5-4b-vec-2560.md) | `examples/vectors/qwen3.5-4b-vec-2560/qwen3.5-4b-vec-2560.bf16_log_tcode.txt` | 5 | 133 | 25–29 |
| [`qwen3.5-9b-vec-4096.md`](qwen3.5-9b-vec-4096.md) | `examples/vectors/qwen3.5-9b-vec-4096/qwen3.5-9b-vec-4096.bf16_log_tcode.txt` | 8 | 212 | 25–29 |

В таблицах узлов колонка `путь` заполнена для листьев (путь от корня: `0` — left, `1` — right), для внутренних узлов стоит `—`.

Связанные примеры: [`../examples_autoenum/README.md`](../examples_autoenum/README.md) — пошаговое построение.
