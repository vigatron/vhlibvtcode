# Примеры autoenum (реальные TCode)

Пошаговые трассы `autoenum` для всех реальных TCode из [`examples/vectors/`](../../examples/vectors/).

Источник TCode — файлы `examples/**/*_log_tcode.txt`. Результат каждого дерева сверяется с реальным логом `examples/**/*_log_huffm.txt`: числом листьев `bstrm_local_idxs() cnt=...` и множеством путей `Bitpath`.

Важно: в логе `*_log_huffm.txt` нет пошаговой истории `autoenum` (регистров `alloc`/`leafc`/стека). Лог содержит TCode, `cnt` и `Bitpath`. Пошаговая трасса ниже — это расчёт по алгоритму итеративного DFS со стеком из [`TCode.md`](../TCode.md) §5 и [`HuffmanTree.md`](../HuffmanTree.md).

Всего: **19 TCode** в 4 группах, **243 шагов**.

## Группы

| Файл | Источник TCode | TCode | Шагов | N |
|------|----------------|------:|------:|--:|
| [`qwen3.5-0.8b-vec-1024.md`](qwen3.5-0.8b-vec-1024.md) | `examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt` | 2 | 24 | 12–12 |
| [`qwen3.5-2b-vec-2048.md`](qwen3.5-2b-vec-2048.md) | `examples/vectors/qwen3.5-2b-vec-2048/qwen3.5-2b-vec-2048.bf16_log_tcode.txt` | 4 | 53 | 12–15 |
| [`qwen3.5-4b-vec-2560.md`](qwen3.5-4b-vec-2560.md) | `examples/vectors/qwen3.5-4b-vec-2560/qwen3.5-4b-vec-2560.bf16_log_tcode.txt` | 5 | 64 | 12–14 |
| [`qwen3.5-9b-vec-4096.md`](qwen3.5-9b-vec-4096.md) | `examples/vectors/qwen3.5-9b-vec-4096/qwen3.5-9b-vec-4096.bf16_log_tcode.txt` | 8 | 102 | 12–14 |

## Обозначения трассы

- `k = rootidx - cur` — номер типа в TCode;
- `t` — тип узла: `F (00)`, `L (01)`, `R (10)`, `B (11)`;
- `cur`, `layer` — текущий узел и его глубина на начало шага;
- `действие` — созданные дети, записи `up`/`layer` и операции со стеком;
- `alloc'`, `leafc'` — значения регистров после шага;
- `стек'` — содержимое стека после шага в виде `(idx,layer)`; стек хранит только узлы `B`, ожидающие правого ребёнка.

Стартовое состояние: `cur = rootidx`, `alloc = rootidx - 1` (корень уже выделен), `layer = 0`, `leafc = 0`, стек пуст.

Связанные примеры: [`../examples_hufftbl/README.md`](../examples_hufftbl/README.md) — готовые деревья.
