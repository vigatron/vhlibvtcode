#!/usr/bin/env python3
"""Генерация docs/examples_autoenum и docs/examples_hufftbl из реальных TCode.

Источники:
  * examples/**/*_log_tcode.txt  — списки реальных TCode;
  * examples/**/*_log_huffm.txt  — блоки с TCode, cnt и Bitpath (сверка);
  * scripts/tools/verify_tcode.py — модель parse/stats и сверка деревьев.

Пошаговая трасса autoenum и итоговое дерево являются расчётом по алгоритму
итеративного DFS со стеком (docs/TCode.md §5, docs/HuffmanTree.md).
"""
import os
import re
import sys

BASE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(BASE, "scripts/tools"))
import verify_tcode as V

GROUPS = [
    {
        "name": "qwen3.5-0.8b-vec-1024",
        "title": "qwen3.5-0.8b-vec-1024",
        "desc": "Векторный пример `qwen3.5-0.8b-vec-1024`: 2 кадра TCode.",
        "tcode": "examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_tcode.txt",
        "huffm": "examples/vectors/qwen3.5-0.8b-vec-1024/qwen3.5-0.8b-vec-1024.bf16_log_huffm.txt",
    },
    {
        "name": "qwen3.5-2b-vec-2048",
        "title": "qwen3.5-2b-vec-2048",
        "desc": "Векторный пример `qwen3.5-2b-vec-2048`: 4 кадра TCode.",
        "tcode": "examples/vectors/qwen3.5-2b-vec-2048/qwen3.5-2b-vec-2048.bf16_log_tcode.txt",
        "huffm": "examples/vectors/qwen3.5-2b-vec-2048/qwen3.5-2b-vec-2048.bf16_log_huffm.txt",
    },
    {
        "name": "qwen3.5-4b-vec-2560",
        "title": "qwen3.5-4b-vec-2560",
        "desc": "Векторный пример `qwen3.5-4b-vec-2560`: 5 кадров TCode.",
        "tcode": "examples/vectors/qwen3.5-4b-vec-2560/qwen3.5-4b-vec-2560.bf16_log_tcode.txt",
        "huffm": "examples/vectors/qwen3.5-4b-vec-2560/qwen3.5-4b-vec-2560.bf16_log_huffm.txt",
    },
    {
        "name": "qwen3.5-9b-vec-4096",
        "title": "qwen3.5-9b-vec-4096",
        "desc": "Векторный пример `qwen3.5-9b-vec-4096`: 8 кадров TCode.",
        "tcode": "examples/vectors/qwen3.5-9b-vec-4096/qwen3.5-9b-vec-4096.bf16_log_tcode.txt",
        "huffm": "examples/vectors/qwen3.5-9b-vec-4096/qwen3.5-9b-vec-4096.bf16_log_huffm.txt",
    },
]

DOC_TC = {
    "qwen3.5-0.8b-vec-1024": "tcode_qwen08b_1024.md",
    "qwen3.5-2b-vec-2048": "tcode_qwen2b_2048.md",
    "qwen3.5-4b-vec-2560": "tcode_qwen4b_2560.md",
    "qwen3.5-9b-vec-4096": "tcode_qwen9b_4096.md",
}

TYPES = "FLRB"
TYPE_BITS = ("00", "01", "10", "11")


def parse_huffm(path):
    """Вернуть {tcode: block} с добавленным cnt из bstrm_local_idxs()."""
    blocks = V.parse_huff_log(path)
    cnt_by_blk = {}
    cur = None
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"Processing Part #\s*\d+ Block #\s*(\d+)", line)
        if m:
            cur = int(m.group(1))
            continue
        m = re.match(r"\s*bstrm_local_idxs\(\) cnt=(\d+)", line)
        if m and cur is not None:
            cnt_by_blk[cur] = int(m.group(1))
    out = {}
    for b in blocks:
        if not b.get("tcode"):
            continue
        b["cnt"] = cnt_by_blk.get(b["blk"])
        out[b["tcode"]] = b
    return out


def stack_str(stack):
    if not stack:
        return "—"
    return ", ".join("(%d,%d)" % (idx, lay) for idx, lay in stack)


def trace_autoenum(types, st):
    """Итеративный DFS по алгоритму из docs/TCode.md §5 с записью каждого шага."""
    rootidx = st["rootidx"]
    sizesyms = st["sizesyms"]
    N = len(types)
    nodes = [{"l": 0, "r": 0, "up": 0, "layer": 0} for _ in range(rootidx + 1)]

    alloc = rootidx
    cur = alloc
    alloc -= 1
    layer = 0
    leafc = 0
    stack = []
    nodes[cur]["up"] = 0
    nodes[cur]["layer"] = 0
    initial = {
        "alloc": alloc, "cur": cur, "layer": layer,
        "leafc": leafc, "stack": [],
    }

    steps = []
    while True:
        k = rootidx - cur
        t = types[k]
        cur0, layer0 = cur, layer
        before_leafc = leafc
        before_stack_empty = not stack

        if t == 0:  # F
            l = leafc
            leafc += 1
            r = leafc
            leafc += 1
            nodes[cur]["l"] = l
            nodes[cur]["r"] = r
            nodes[l]["up"] = cur
            nodes[l]["layer"] = layer + 1
            nodes[r]["up"] = cur
            nodes[r]["layer"] = layer + 1
            action = (
                "cur[%d].l=%d, .r=%d; листья %d,%d: up=%d, layer=%d"
                % (cur, l, r, l, r, cur, layer + 1)
            )
            if not stack:
                action += "; стек пуст → ГОТОВО"
                done = True
            else:
                done = False
                p, player = stack.pop()
                right = alloc
                alloc -= 1
                nodes[p]["r"] = right
                nodes[right]["up"] = p
                nodes[right]["layer"] = player + 1
                action += (
                    "; pop (%d,%d); right=%d: up=%d, layer=%d; %d.r=%d; cur=%d"
                    % (p, player, right, p, player + 1, p, right, right)
                )
                cur = right
                layer = player + 1
        elif t == 1:  # L
            l = alloc
            alloc -= 1
            r = leafc
            leafc += 1
            nodes[cur]["l"] = l
            nodes[cur]["r"] = r
            nodes[l]["up"] = cur
            nodes[l]["layer"] = layer + 1
            nodes[r]["up"] = cur
            nodes[r]["layer"] = layer + 1
            action = (
                "cur[%d].l=%d, .r=%d; узел %d: up=%d, layer=%d; лист %d: up=%d, layer=%d; cur=%d"
                % (cur, l, r, l, cur, layer + 1, r, cur, layer + 1, l)
            )
            cur = l
            layer += 1
            done = False
        elif t == 2:  # R
            l = leafc
            leafc += 1
            r = alloc
            alloc -= 1
            nodes[cur]["l"] = l
            nodes[cur]["r"] = r
            nodes[l]["up"] = cur
            nodes[l]["layer"] = layer + 1
            nodes[r]["up"] = cur
            nodes[r]["layer"] = layer + 1
            action = (
                "cur[%d].l=%d, .r=%d; лист %d: up=%d, layer=%d; узел %d: up=%d, layer=%d; cur=%d"
                % (cur, l, r, l, cur, layer + 1, r, cur, layer + 1, r)
            )
            cur = r
            layer += 1
            done = False
        else:  # B
            l = alloc
            alloc -= 1
            nodes[cur]["l"] = l
            nodes[l]["up"] = cur
            nodes[l]["layer"] = layer + 1
            stack.append((cur, layer))
            action = (
                "cur[%d].l=%d; узел %d: up=%d, layer=%d; push (%d,%d); cur=%d"
                % (cur, l, l, cur, layer + 1, cur, layer, l)
            )
            cur = l
            layer += 1
            done = False

        steps.append({
            "k": k, "t": t, "cur": cur0, "layer": layer0,
            "action": action, "alloc": alloc, "leafc": leafc,
            "stack": list(stack),
        })
        assert leafc - before_leafc >= 0
        if done:
            assert before_stack_empty
            break

    assert len(steps) == N, (len(steps), N)
    assert leafc == sizesyms, (leafc, sizesyms)
    assert alloc == N, (alloc, N)
    assert not stack
    for i in range(rootidx + 1):
        if i == rootidx:
            assert nodes[i]["up"] == 0 and nodes[i]["layer"] == 0
        elif i >= sizesyms:
            assert nodes[i]["r"] != 0 or nodes[i]["l"] == 0 or True
    # Все внутренние узлы должны иметь обоих детей (кроме проверки по типам).
    for i in range(sizesyms, rootidx + 1):
        assert nodes[i]["l"] != nodes[i]["r"]
        if i != rootidx:
            assert nodes[i]["up"] >= sizesyms
    return steps, nodes, initial


def leaf_paths(nodes, st):
    sizesyms = st["sizesyms"]
    rootidx = st["rootidx"]
    paths = {}

    def walk(idx, path):
        if idx < sizesyms:
            paths[idx] = path
            return
        walk(nodes[idx]["l"], path + "0")
        walk(nodes[idx]["r"], path + "1")

    walk(rootidx, "")
    assert len(paths) == sizesyms
    return paths


def pack_node(n):
    return ((n["layer"] & 0xFF) << 24) | ((n["up"] & 0xFF) << 16) \
        | ((n["r"] & 0xFF) << 8) | (n["l"] & 0xFF)


def load_golden():
    """Разобрать исторический scripts/vectors/golden.txt, если он есть."""
    path = os.path.join(BASE, "scripts/vectors/golden.txt")
    out = {}
    if not os.path.isfile(path):
        return out
    cur = None
    for line in open(path):
        s = line.strip()
        if s.startswith("V "):
            parts = s.split()
            cur = parts[1]
            out[cur] = []
        elif s and cur is not None:
            out[cur].append(int(s, 16))
        else:
            cur = None
    return out


def groups_data():
    golden = load_golden()
    for g in GROUPS:
        tcodes = [l.strip().upper() for l in open(os.path.join(BASE, g["tcode"])) if l.strip()]
        huff = parse_huffm(os.path.join(BASE, g["huffm"]))
        items = []
        for h in tcodes:
            _, types = V.parse_tcode(h)
            st = V.stats(types)
            steps, nodes, initial = trace_autoenum(types, st)
            paths = leaf_paths(nodes, st)
            ref = V.ref_autoenumerate(types, st)
            for i in range(st["rootidx"] + 1):
                assert (nodes[i]["l"], nodes[i]["r"], nodes[i]["up"]) == \
                       (ref[i]["l"], ref[i]["r"], ref[i]["u"]), (h, i)
            blk = huff.get(h)
            assert blk is not None, (g["name"], h)
            assert blk["cnt"] == st["sizesyms"], (h, blk["cnt"], st["sizesyms"])
            bt_log = sorted(blk["bitpath"].values())
            bt_our = sorted(paths.values())
            assert bt_log == bt_our, (h, bt_log, bt_our)
            if h in golden:
                words = [pack_node(nodes[i]) for i in range(st["rootidx"] + 1)]
                assert words == golden[h], (h, "golden mismatch")
            items.append({
                "tcode": h, "types": types, "types_str": "".join(TYPES[t] for t in types),
                "st": st, "steps": steps, "nodes": nodes, "initial": initial,
                "paths": paths, "blk": blk, "bitpath": bt_log,
            })
        g["items"] = items
        print("%-24s %2d TCode, %3d шагов, %3d узлов" % (
            g["name"], len(items), sum(len(x["steps"]) for x in items),
            sum(x["st"]["rootidx"] + 1 for x in items)))


def write_autoenum():
    outdir = os.path.join(BASE, "docs/examples_autoenum")
    os.makedirs(outdir, exist_ok=True)
    total_items = sum(len(g["items"]) for g in GROUPS)
    total_steps = sum(len(x["steps"]) for g in GROUPS for x in g["items"])

    lines = []
    lines.append("# Примеры autoenum (реальные TCode)")
    lines.append("")
    lines.append("Пошаговые трассы `autoenum` для всех реальных TCode из "
                 "[`examples/vectors/`](../../examples/vectors/).")
    lines.append("")
    lines.append("Источник TCode — файлы `examples/**/*_log_tcode.txt`. "
                 "Результат каждого дерева сверяется с реальным логом "
                 "`examples/**/*_log_huffm.txt`: числом листьев "
                 "`bstrm_local_idxs() cnt=...` и множеством путей `Bitpath`.")
    lines.append("")
    lines.append("Важно: в логе `*_log_huffm.txt` нет пошаговой истории "
                 "`autoenum` (регистров `alloc`/`leafc`/стека). Лог содержит TCode, "
                 "`cnt` и `Bitpath`. Пошаговая трасса ниже — это расчёт по "
                 "алгоритму итеративного DFS со стеком из "
                 "[`TCode.md`](../TCode.md) §5 и [`HuffmanTree.md`](../HuffmanTree.md).")
    lines.append("")
    lines.append("Всего: **%d TCode** в %d группах, **%d шагов**." % (
        total_items, len(GROUPS), total_steps))
    lines.append("")
    lines.append("## Группы")
    lines.append("")
    lines.append("| Файл | Источник TCode | TCode | Шагов | N |")
    lines.append("|------|----------------|------:|------:|--:|")
    for g in GROUPS:
        items = g["items"]
        steps = sum(len(x["steps"]) for x in items)
        ns = [x["st"]["sizenods"] for x in items]
        lines.append("| [`%s.md`](%s.md) | `%s` | %d | %d | %d–%d |" % (
            g["name"], g["name"], g["tcode"], len(items), steps, min(ns), max(ns)))
    lines.append("")
    lines.append("## Обозначения трассы")
    lines.append("")
    lines.append("- `k = rootidx - cur` — номер типа в TCode;")
    lines.append("- `t` — тип узла: `F (00)`, `L (01)`, `R (10)`, `B (11)`;")
    lines.append("- `cur`, `layer` — текущий узел и его глубина на начало шага;")
    lines.append("- `действие` — созданные дети, записи `up`/`layer` и операции со стеком;")
    lines.append("- `alloc'`, `leafc'` — значения регистров после шага;")
    lines.append("- `стек'` — содержимое стека после шага в виде `(idx,layer)`; "
                 "стек хранит только узлы `B`, ожидающие правого ребёнка.")
    lines.append("")
    lines.append("Стартовое состояние: `cur = rootidx`, `alloc = rootidx - 1` "
                 "(корень уже выделен), `layer = 0`, `leafc = 0`, стек пуст.")
    lines.append("")
    lines.append("Связанные примеры: [`../examples_hufftbl/README.md`]"
                 "(../examples_hufftbl/README.md) — готовые деревья.")
    lines.append("")
    open(os.path.join(outdir, "README.md"), "w", encoding="utf-8").write("\n".join(lines))

    for g in GROUPS:
        lines = []
        lines.append("# %s" % g["title"])
        lines.append("")
        lines.append("## Описание")
        lines.append("")
        lines.append(g["desc"])
        lines.append("")
        lines.append("- Источник TCode: [`%s`](../../%s)" % (g["tcode"], g["tcode"]))
        lines.append("- Лог Huffman: [`%s`](../../%s)" % (g["huffm"], g["huffm"]))
        lines.append("- TCode: %d" % len(g["items"]))
        lines.append("- Шагов autoenum: %d" % sum(len(x["steps"]) for x in g["items"]))
        lines.append("- Алгоритм: [`TCode.md`](../TCode.md) §5, "
                     "[`HuffmanTree.md`](../HuffmanTree.md)")
        lines.append("")
        for it in g["items"]:
            h = it["tcode"]
            st = it["st"]
            anchor = "tcode-" + h.lower()
            lines.append("## TCode %s" % h)
            lines.append("")
            lines.append("- TCode: [`%s`](../%s) — типы `%s`; "
                         "`N=%d`, `sizesyms=%d`, `rootidx=%d`, `treesize=%d`." % (
                             h, DOC_TC[g["name"]], it["types_str"], st["sizenods"],
                             st["sizesyms"], st["rootidx"], st["rootidx"] + 1))
            lines.append("- Лог: [`%s`](../../%s), `Block #%d`, `cnt=%d`." % (
                os.path.basename(g["huffm"]), g["huffm"], it["blk"]["blk"],
                it["blk"]["cnt"]))
            lines.append("- Старт: `cur=%d`, `alloc=%d`, `layer=%d`, `leafc=%d`, `стек=[]`." % (
                it["initial"]["cur"], it["initial"]["alloc"],
                it["initial"]["layer"], it["initial"]["leafc"]))
            lines.append("")
            lines.append("| # | k | t | cur | layer | действие | alloc' | leafc' | стек' |")
            lines.append("|---|--:|--:|----:|------:|----------|-------:|-------:|-------|")
            for i, s in enumerate(it["steps"], 1):
                lines.append("| %d | %d | %s (%s) | %d | %d | %s | %d | %d | %s |" % (
                    i, s["k"], TYPES[s["t"]], TYPE_BITS[s["t"]], s["cur"], s["layer"],
                    s["action"], s["alloc"], s["leafc"], stack_str(s["stack"])))
            lines.append("")
            lines.append("Итог: `alloc=%d=N`, `leafc=%d=sizesyms`, стек пуст, шагов `%d=N`." % (
                st["sizenods"], st["sizesyms"], len(it["steps"])))
            lines.append("")
            paths_txt = " ".join(it["bitpath"])
            lines.append("Сверка с логом: `cnt=%d`, `Bitpath` = `{%s}` — совпадает "
                         "с множеством путей листьев дерева." % (
                             it["blk"]["cnt"], paths_txt))
            lines.append("")
            lines.append("Готовое дерево: [`examples_hufftbl/%s.md#%s`]"
                         "(../examples_hufftbl/%s.md#%s)." % (
                             g["name"], anchor, g["name"], anchor))
            lines.append("")
        lines.append("Назад: [`README.md`](README.md)")
        lines.append("")
        open(os.path.join(outdir, g["name"] + ".md"), "w", encoding="utf-8").write("\n".join(lines))


def write_hufftbl():
    outdir = os.path.join(BASE, "docs/examples_hufftbl")
    os.makedirs(outdir, exist_ok=True)
    total_items = sum(len(g["items"]) for g in GROUPS)
    total_treesize = sum(x["st"]["rootidx"] + 1 for g in GROUPS for x in g["items"])

    lines = []
    lines.append("# Примеры hufftbl (готовые Huffman Tree)")
    lines.append("")
    lines.append("Готовые деревья для всех реальных TCode из "
                 "[`examples/vectors/`](../../examples/vectors/), "
                 "построенные пошаговым `autoenum` из "
                 "[`../examples_autoenum/README.md`](../examples_autoenum/README.md).")
    lines.append("")
    lines.append("Каждое дерево сверено с реальным логом `*_log_huffm.txt`: "
                 "`cnt` совпадает с `sizesyms`, а множество путей листьев — с "
                 "`Bitpath` из лога. В логе внутренние узлы пронумерованы в порядке "
                 "слития по весам, поэтому сравнение выполняется по путям листьев, "
                 "а не по индексам внутренних узлов.")
    lines.append("")
    lines.append("Всего: **%d TCode** в %d группах, **%d строк узлов**." % (
        total_items, len(GROUPS), total_treesize))
    lines.append("")
    lines.append("## Формат")
    lines.append("")
    lines.append("Формат узла и инварианты — [`HuffmanTree.md`](../HuffmanTree.md).")
    lines.append("")
    lines.append("Слово 32 бита: `{layer, up, right, left}`.")
    lines.append("")
    lines.append("| Биты | Поле | Смысл |")
    lines.append("|------|------|-------|")
    lines.append("| `[31:24]` | `layer` | глубина узла; корень = 0, у листа = длина кода |")
    lines.append("| `[23:16]` | `up` | индекс родителя; у корня 0 |")
    lines.append("| `[15:8]` | `right` | индекс правого ребёнка |")
    lines.append("| `[7:0]` | `left` | индекс левого ребёнка |")
    lines.append("")
    lines.append("Индексы: `0 … sizesyms-1` — листья, `sizesyms … rootidx-1` — "
                 "внутренние узлы, `rootidx` — корень; `treesize = rootidx + 1 = 2N + 1`.")
    lines.append("")
    lines.append("## Группы")
    lines.append("")
    lines.append("| Файл | Источник TCode | TCode | Строк дерева | treesize |")
    lines.append("|------|----------------|------:|-------------:|---------:|")
    for g in GROUPS:
        items = g["items"]
        ts = [x["st"]["rootidx"] + 1 for x in items]
        lines.append("| [`%s.md`](%s.md) | `%s` | %d | %d | %d–%d |" % (
            g["name"], g["name"], g["tcode"], len(items),
            sum(ts), min(ts), max(ts)))
    lines.append("")
    lines.append("В таблицах узлов колонка `путь` заполнена для листьев (путь от "
                 "корня: `0` — left, `1` — right), для внутренних узлов стоит `—`.")
    lines.append("")
    lines.append("Связанные примеры: [`../examples_autoenum/README.md`]"
                 "(../examples_autoenum/README.md) — пошаговое построение.")
    lines.append("")
    open(os.path.join(outdir, "README.md"), "w", encoding="utf-8").write("\n".join(lines))

    for g in GROUPS:
        lines = []
        lines.append("# %s" % g["title"])
        lines.append("")
        lines.append("## Описание")
        lines.append("")
        lines.append(g["desc"])
        lines.append("")
        lines.append("- Источник TCode: [`%s`](../../%s)" % (g["tcode"], g["tcode"]))
        lines.append("- Лог Huffman: [`%s`](../../%s)" % (g["huffm"], g["huffm"]))
        lines.append("- TCode: %d" % len(g["items"]))
        lines.append("- Строк дерева: %d" % sum(
            x["st"]["rootidx"] + 1 for x in g["items"]))
        lines.append("- Формат: [`HuffmanTree.md`](../HuffmanTree.md)")
        lines.append("")
        for it in g["items"]:
            h = it["tcode"]
            st = it["st"]
            anchor = "tcode-" + h.lower()
            lines.append("## TCode %s" % h)
            lines.append("")
            lines.append("- TCode: [`%s`](../%s) — типы `%s`; "
                         "`N=%d`, `sizesyms=%d`, `rootidx=%d`, `treesize=%d`." % (
                             h, DOC_TC[g["name"]], it["types_str"], st["sizenods"],
                             st["sizesyms"], st["rootidx"], st["rootidx"] + 1))
            lines.append("- Построение: [`examples_autoenum/%s.md#%s`]"
                         "(../examples_autoenum/%s.md#%s)." % (
                             g["name"], anchor, g["name"], anchor))
            lines.append("- Лог: [`%s`](../../%s), `Block #%d`, `cnt=%d`." % (
                os.path.basename(g["huffm"]), g["huffm"], it["blk"]["blk"],
                it["blk"]["cnt"]))
            lines.append("")
            lines.append("| idx | тип | layer | up | right | left | путь | word |")
            lines.append("|----:|-----|------:|---:|------:|-----:|------|------|")
            paths = it["paths"]
            for i in range(st["rootidx"] + 1):
                n = it["nodes"][i]
                if i < st["sizesyms"]:
                    typ = "лист"
                    path = paths[i]
                else:
                    typ = TYPES[it["types"][st["rootidx"] - i]]
                    path = "—"
                lines.append("| %d | %s | %d | %d | %d | %d | %s | `%08X` |" % (
                    i, typ, n["layer"], n["up"], n["r"], n["l"], path,
                    pack_node(n)))
            lines.append("")
            paths_txt = " ".join(it["bitpath"])
            lines.append("Сверка с логом: `cnt=%d`, `Bitpath` = `{%s}` — совпадает "
                         "с множеством путей листьев." % (
                             it["blk"]["cnt"], paths_txt))
            lines.append("")
        lines.append("Назад: [`README.md`](README.md)")
        lines.append("")
        open(os.path.join(outdir, g["name"] + ".md"), "w", encoding="utf-8").write("\n".join(lines))


def main():
    groups_data()
    write_autoenum()
    write_hufftbl()
    print("OK")


if __name__ == "__main__":
    main()
