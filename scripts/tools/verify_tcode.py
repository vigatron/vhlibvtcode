#!/usr/bin/env python3
"""Верификация понимания формата TCode -> Huffman Tree.

1) Порт C++ autoenumerate (unpackv81.hpp) как эталон.
2) Альтернативный двухпроходный алгоритм, пригодный для hardware.
3) Сверка с реальными логами examples/vectors/**/*_log_huffm.txt.
"""
import re
import os

BASE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W = [2, 1, 1, 0]  # nodeweight F,L,R,B


def parse_tcode(hexstr):
    data = bytes.fromhex(hexstr.strip())
    tcode = list(data)
    n = tcode[0] + 1
    out = []
    for i in range(n):
        pos = 1 + (i >> 2)
        shl = (3 - (i % 4)) << 1
        if pos >= len(tcode):
            raise AssertionError("tcode too short for %d types" % n)
        out.append((tcode[pos] >> shl) & 3)
    return tcode, out


def stats(types):
    nf = types.count(0)
    nl = types.count(1)
    nr = types.count(2)
    nb = types.count(3)
    sizesyms = 2 * nf + nl + nr
    sizenods = len(types)
    rootidx = sizesyms + sizenods - 1
    return dict(nf=nf, nl=nl, nr=nr, nb=nb,
                sizesyms=sizesyms, sizenods=sizenods, rootidx=rootidx)


# --------------------------------------------------------------------------
# 1. Порт C++ autoenumerate
# --------------------------------------------------------------------------
def ref_autoenumerate(types, st):
    rootidx, sizesyms = st["rootidx"], st["sizesyms"]
    N = 512
    ooo = [{"l": 0, "r": 0, "u": 0, "y": 0} for _ in range(N)]
    box = {"cnt": 0, "tcd": 0}
    reads = []

    def LL(idx, parent, lay):
        ooo[parent]["l"] = idx
        ooo[idx]["y"] = lay
        ooo[idx]["u"] = parent

    def LR(idx, parent, lay):
        ooo[parent]["r"] = idx
        ooo[idx]["y"] = lay
        ooo[idx]["u"] = parent

    def rec(tid, lay=0):
        if tid == rootidx:
            box["cnt"] = 0
            box["tcd"] = 0
        tt = types[box["tcd"]]
        reads.append(box["tcd"])
        r = tid
        layn = lay + 1
        ooo[tid]["y"] = 0
        if tt == 1:          # L
            LL(r - 1, tid, layn)
            LR(box["cnt"], tid, layn); box["cnt"] += 1
            box["tcd"] += 1
            r = rec(r - 1, layn)
        elif tt == 2:        # R
            LL(box["cnt"], tid, layn); box["cnt"] += 1
            LR(r - 1, tid, layn)
            box["tcd"] += 1
            r = rec(r - 1, layn)
        elif tt == 3:        # B
            LL(r - 1, tid, layn)
            box["tcd"] += 1
            r = rec(r - 1, layn)
            LR(r - 1, tid, layn)
            box["tcd"] += 1
            r = rec(r - 1, layn)
        else:                # F
            LL(box["cnt"], tid, layn); box["cnt"] += 1
            LR(box["cnt"], tid, layn); box["cnt"] += 1
        return r

    rec(rootidx)
    assert box["cnt"] == sizesyms, (box["cnt"], sizesyms)
    assert box["tcd"] == len(types) - 1, (box["tcd"], len(types))
    assert sorted(reads) == list(range(len(types))), reads
    return ooo


# --------------------------------------------------------------------------
# 2. Двухпроходный алгоритм (кандидат для Verilog)
#    Проход A (k = N-1 .. 0): размер поддерева sz[k]
#    Проход B (k = 0 .. N-1): родитель/уровень + назначение детей
# --------------------------------------------------------------------------
def two_pass(types, st):
    rootidx, sizesyms = st["rootidx"], st["sizesyms"]
    N = len(types)
    sz = [0] * N
    for k in range(N - 1, -1, -1):
        t = types[k]
        if t == 3:      # B: оба ребёнка - узлы
            assert k + 1 + sz[k + 1] < N
            sz[k] = 1 + sz[k + 1] + sz[k + 1 + sz[k + 1]]
        elif t == 0:    # F: оба ребёнка - листья
            sz[k] = 1
        else:           # L / R: ровно один ребёнок-узел, он всегда в позиции k+1
            assert k + 1 < N, "L/R на последней позиции невозможен"
            sz[k] = 1 + sz[k + 1]
    assert sz[0] == N, (sz[0], N)

    parent = [None] * N
    depth = [0] * N
    stack = []
    for k in range(N):
        while stack and stack[-1] + sz[stack[-1]] == k:
            stack.pop()
        parent[k] = stack[-1] if stack else None
        if parent[k] is not None:
            depth[k] = depth[parent[k]] + 1
        if types[k] != 0:
            stack.append(k)

    ooo = [{"l": 0, "r": 0, "u": 0, "y": 0} for _ in range(512)]
    leafc = 0
    for k in range(N):
        tid = rootidx - k
        t = types[k]
        if t == 0:                      # F
            l = leafc; leafc += 1
            r = leafc; leafc += 1
        elif t == 1:                    # L: слева узел, справа лист
            l = rootidx - (k + 1)
            r = leafc; leafc += 1
        elif t == 2:                    # R: слева лист, справа узел
            l = leafc; leafc += 1
            r = rootidx - (k + 1)
        else:                           # B: оба узла
            l = rootidx - (k + 1)
            r = rootidx - (k + 1 + sz[k + 1])
        ooo[tid]["l"] = l
        ooo[tid]["r"] = r
        ooo[tid]["u"] = 0 if parent[k] is None else rootidx - parent[k]
        ooo[tid]["y"] = 0              # внутренний узел (семантика C++)
        for ch in (l, r):
            if ch < sizesyms:          # лист
                ooo[ch]["u"] = tid
                ooo[ch]["y"] = depth[k] + 1
    assert leafc == sizesyms, (leafc, sizesyms)
    return ooo, sz, depth


# --------------------------------------------------------------------------
# 3. Итеративный стековый DFS - самый близкий к RTL (без массива sz[])
#    Стек хранит только узлы B, ожидающие правого ребёнка.
# --------------------------------------------------------------------------
def stack_dfs(types, st):
    rootidx, sizesyms = st["rootidx"], st["sizesyms"]
    ooo = [{"l": 0, "r": 0, "u": 0, "y": 0} for _ in range(512)]
    alloc = rootidx          # индекс следующего создаваемого внутреннего узла
    leafc = 0
    stack = []               # (idx узла, его уровень)
    cur = alloc; alloc -= 1
    layer = 0
    ooo[cur]["u"] = 0        # корень: родителя нет (родитель всегда >= sizesyms)
    ooo[cur]["y"] = 0
    steps = 0
    while True:
        steps += 1
        assert steps < 10000
        t = types[rootidx - cur]      # тип узла с индексом i == tt(rootidx - i)
        if t == 0:                    # F: оба ребёнка - листья
            l = leafc; leafc += 1
            r = leafc; leafc += 1
            ooo[cur]["l"] = l; ooo[cur]["r"] = r
            ooo[l]["u"] = cur; ooo[l]["y"] = layer + 1
            ooo[r]["u"] = cur; ooo[r]["y"] = layer + 1
            if not stack:
                break
            p, player = stack.pop()   # левое поддерево p завершено
            right = alloc; alloc -= 1
            ooo[p]["r"] = right
            ooo[right]["u"] = p; ooo[right]["y"] = 0
            cur = right
            layer = player + 1
        elif t == 1:                  # L: слева узел, справа лист
            l = alloc; alloc -= 1
            r = leafc; leafc += 1
            ooo[cur]["l"] = l; ooo[cur]["r"] = r
            ooo[l]["u"] = cur; ooo[l]["y"] = 0
            ooo[r]["u"] = cur; ooo[r]["y"] = layer + 1
            cur = l; layer += 1
        elif t == 2:                  # R: слева лист, справа узел
            l = leafc; leafc += 1
            r = alloc; alloc -= 1
            ooo[cur]["l"] = l; ooo[cur]["r"] = r
            ooo[l]["u"] = cur; ooo[l]["y"] = layer + 1
            ooo[r]["u"] = cur; ooo[r]["y"] = 0
            cur = r; layer += 1
        else:                         # B: оба ребёнка - узлы
            l = alloc; alloc -= 1
            ooo[cur]["l"] = l
            ooo[l]["u"] = cur; ooo[l]["y"] = 0
            stack.append((cur, layer))
            stack_dfs.maxdepth = max(stack_dfs.maxdepth, len(stack))
            cur = l; layer += 1
    assert leafc == sizesyms, (leafc, sizesyms)
    assert alloc + 1 == sizesyms, (alloc, sizesyms)
    stack_dfs.maxdepth = max(stack_dfs.maxdepth, len(stack))
    return ooo


stack_dfs.maxdepth = 0


# --------------------------------------------------------------------------
# 4. Модель принимаемого/отклоняемого TCode - повторяет проверки RTL:
#    индекс внутреннего узла i <-> тип tt(rootidx - i); новый внутренний
#    индекс всегда >= sizesyms; в конце обязано совпасть с sizesyms/N.
# --------------------------------------------------------------------------
def rtl_would_accept(types):
    N = len(types)
    sizesyms = N + 1
    rootidx = 2 * N
    alloc = rootidx - 1      # корень уже занят
    leafc = 0
    stack = []
    cur = rootidx
    guard = 0
    while True:
        guard += 1
        if guard > 4096:
            return False
        k = rootidx - cur
        if k < 0 or k >= N:
            return False
        t = types[k]
        if t == 0:                       # F
            leafc += 2
            if not stack:
                break
            stack.pop()
            if alloc <= N:
                return False
            cur = alloc; alloc -= 1
        else:                            # L / R / B создают ровно один узел сейчас
            if alloc <= N:
                return False
            child = alloc; alloc -= 1
            if t in (1, 2):
                leafc += 1
            else:
                stack.append(cur)
            cur = child
    return leafc == sizesyms and alloc == N


def leaf_paths(ooo, st, nbits=None):
    rootidx, sizesyms = st["rootidx"], st["sizesyms"]
    paths = {}

    def walk(idx, path):
        if idx < sizesyms:
            paths[idx] = path
            return
        walk(ooo[idx]["l"], path + "0")
        walk(ooo[idx]["r"], path + "1")

    walk(rootidx, "")
    return paths


# --------------------------------------------------------------------------
# 3. Парсер реального лога
# --------------------------------------------------------------------------
def parse_huff_log(path):
    blocks = []
    cur = None
    for raw in open(path, encoding="utf-8", errors="replace"):
        s = raw.rstrip("\n")
        m = re.match(r"Processing Part #\s*\d+ Block #\s*(\d+)", s)
        if m:
            cur = {"blk": int(m.group(1)), "links": [], "tcode": None,
                   "bitpath": {}, "syms": {}}
            blocks.append(cur)
            continue
        if cur is None:
            continue
        m = re.match(r"Link #\s*(\d+) & #\s*(\d+)\s+vals\[\s*(\d+)\]=\s*(\d+)", s)
        if m:
            cur["links"].append(tuple(int(g) for g in m.groups()))
            continue
        m = re.match(r"^([0-9A-F]{4,}) : ", s)
        if m:
            cur["tcode"] = m.group(1)
            continue
        m = re.match(r"SYM #\s*(\d+) S=\s*(\d+)", s)
        if m:
            cur["syms"][int(m.group(1))] = int(m.group(2))
            continue
        m = re.match(r"^\s*#\s*(\d+):(\d+) ([01]+)\s*$", s)
        if m:
            cur["bitpath"][int(m.group(1))] = m.group(3)
    return blocks


def log_tree_paths(block):
    """Строит дерево из Link-строк и возвращает {символ: путь}."""
    nodes = {}
    for a, b, idx, w in block["links"]:
        nodes[idx] = (a, b)
    if not nodes:
        return {}, None, {}
    root = max(nodes)
    paths = {}

    def walk(idx, path):
        if idx < len(block["bitpath"]):
            paths[idx] = path
            return
        a, b = nodes[idx]
        walk(a, path + "0")
        walk(b, path + "1")

    walk(root, "")
    return paths, root, nodes


def vector_groups():
    """Найти пары examples/vectors/**/<name>_log_tcode.txt + _log_huffm.txt."""
    root = os.path.join(BASE, "examples/vectors")
    groups = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames.sort()
        for fname in sorted(filenames):
            if not fname.endswith("_log_tcode.txt"):
                continue
            tpath = os.path.join(dirpath, fname)
            hpath = tpath[:-len("_log_tcode.txt")] + "_log_huffm.txt"
            if os.path.isfile(hpath):
                groups.append((os.path.basename(dirpath), tpath, hpath))
    return groups


def load_group(tpath, hpath):
    tcodes = [l.strip() for l in open(tpath, encoding="utf-8") if l.strip()]
    blocks = parse_huff_log(hpath)
    by_tc = {b["tcode"]: b for b in blocks if b["tcode"]}
    return tcodes, by_tc


def main():
    groups = vector_groups()
    assert groups, "не найдены пары examples/vectors/**/*_log_tcode.txt + _log_huffm.txt"

    print("tcode      types            N  syms root  nF=nB+1  2N  ref==2pass  ref==dfs   paths==log  maxstk")
    allok = True
    for name, tpath, hpath in groups:
        print("--- %s" % name)
        tcodes, by_tc = load_group(tpath, hpath)
        for hexs in tcodes:
            tcode, types = parse_tcode(hexs)
            st = stats(types)
            ok_inv = (st["nf"] == st["nb"] + 1) and (st["sizesyms"] == st["sizenods"] + 1) \
                     and (st["rootidx"] == 2 * st["sizenods"])
            ref = ref_autoenumerate(types, st)
            two, sz, depth = two_pass(types, st)
            stack_dfs.maxdepth = 0
            dfs = stack_dfs(types, st)
            same = all(ref[i]["l"] == two[i]["l"] and ref[i]["r"] == two[i]["r"]
                       and ref[i]["u"] == two[i]["u"] for i in range(st["rootidx"] + 1))
            same3 = same and all(ref[i]["l"] == dfs[i]["l"] and ref[i]["r"] == dfs[i]["r"]
                                 and ref[i]["u"] == dfs[i]["u"] and ref[i]["y"] == dfs[i]["y"]
                                 for i in range(st["rootidx"] + 1))
            p_ref = leaf_paths(ref, st)
            blk = by_tc.get(hexs)
            p_match = "FAIL"
            if blk:
                p_log, lroot, lnodes = log_tree_paths(blk)
                p_match = "OK" if sorted(p_ref.values()) == sorted(p_log.values()) else "FAIL"
            if not ok_inv or not same3 or p_match != "OK":
                allok = False
            tstr = "".join("FLRB"[t] for t in types)
            print("%-10s %-16s %2d %4d %4d  %-7s  %2d  %-9s  %-9s  %-10s  %d"
                  % (hexs, tstr, st["sizenods"], st["sizesyms"], st["rootidx"],
                     ok_inv, st["rootidx"] == 2 * st["sizenods"], same, same3,
                     p_match, stack_dfs.maxdepth))
    print("\nALL OK" if allok else "\nSOME CHECKS FAILED")


if __name__ == "__main__":
    main()
