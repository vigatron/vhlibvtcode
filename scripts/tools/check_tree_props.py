#!/usr/bin/env python3
"""Проверка свойств результирующего дерева Huffman и сопоставление с
деревом, построенным реальным декодером (нумерация узлов в них разная).

Результаты ложатся в основание docs/HuffmanTree.md.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import verify_tcode as V

BASE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


# ---------------------------------------------------------------------------
def walk_our(ooo, st):
    """-> (node_path, leaf_path). node_path[узел] = битовый путь от корня."""
    S, R = st["sizesyms"], st["rootidx"]
    npath, lpath = {R: ""}, {}
    stack = [R]
    while stack:
        i = stack.pop()
        for bit, c in (("0", ooo[i]["l"]), ("1", ooo[i]["r"])):
            p = npath[i] + bit
            if c < S:
                lpath[c] = p
            else:
                npath[c] = p
                stack.append(c)
    return npath, lpath


def walk_log(nodes, root, nleaf):
    npath, lpath = {root: ""}, {}
    stack = [root]
    while stack:
        i = stack.pop()
        for bit, c in (("0", nodes[i][0]), ("1", nodes[i][1])):
            p = npath[i] + bit
            if c < nleaf:
                lpath[c] = p
            else:
                npath[c] = p
                stack.append(c)
    return npath, lpath


# ---------------------------------------------------------------------------
def check_invariants(hexs):
    tcode, types = V.parse_tcode(hexs)
    st = V.stats(types)
    ooo = V.ref_autoenumerate(types, st)
    N, S, R = st["sizenods"], st["sizesyms"], st["rootidx"]
    out = []

    # (1) достижимость из корня ровно один раз
    npath, lpath = walk_our(ooo, st)
    assert len(npath) == N and len(lpath) == S, (len(npath), len(lpath))
    out.append("достижимость: %d внутр. + %d листьев = %d = treesize"
               % (N, S, R + 1))

    # (2) признак листа и диапазоны детей
    for i in range(R + 1):
        leaf = i < S
        assert (ooo[i]["l"] == 0 and ooo[i]["r"] == 0) == leaf, i
        if not leaf:
            a, b = ooo[i]["l"], ooo[i]["r"]
            assert a != b, "у узла %d оба ребёнка = %d" % (i, a)
            for c in (a, b):
                assert c < S or (S <= c < R), (i, c)
    out.append("лист <=> l==r==0; оба ребёнка внутреннего в допустимых диапазонах")

    # (3) up / layer.  ВАЖНО: слой берём из глубины дерева, а не из ooo[].y -
    # в C++-референсе y внутренних узлов принудительно обнуляется.
    depth = {i: len(p) for i, p in npath.items()}
    for i in lpath:
        depth[i] = len(lpath[i])
    assert ooo[R]["u"] == 0 and depth[R] == 0
    for i in range(R + 1):
        if i == R:
            continue
        p = ooo[i]["u"]
        assert S <= p <= R and (ooo[p]["l"] == i or ooo[p]["r"] == i), i
        assert depth[i] == depth[p] + 1, (i, depth[i], depth[p])
    out.append("up[ребёнка]==родитель, layer[ребёнка]==layer[родителя]+1, "
               "layer[корня]==0")

    # (4) layer листа == длина кода == длина пути
    for i in range(S):
        assert depth[i] == len(lpath[i]), i
    out.append("layer[листа]==длина кода")

    # (5) префиксная свободность + Kraft
    ls = sorted(lpath.values())
    for a, b in zip(ls, ls[1:]):
        assert not b.startswith(a), (a, b)
    kraft = sum(2.0 ** -len(p) for p in ls)
    assert abs(kraft - 1.0) < 1e-9, kraft
    out.append("коды префиксно-свободны, Kraft=%.6f, длина %d..%d"
               % (kraft, min(map(len, ls)), max(map(len, ls))))
    return st, ooo, npath, lpath, out


# ---------------------------------------------------------------------------
def check_log_weights(hexs, blk):
    """vals[idx] в логе = сумма весов поддерева; порядок слития возрастающий."""
    nodes, root = {}, None
    for a, b, idx, w in blk["links"]:
        nodes[idx] = (a, b)
    root = max(nodes)
    vals = {idx: w for a, b, idx, w in blk["links"]}
    syms = blk["syms"]
    nleaf = len(blk["bitpath"])

    def weight(i):
        if i < nleaf:
            return syms[i]
        a, b = nodes[i]
        return weight(a) + weight(b)

    for i in nodes:
        assert vals[i] == weight(i), (hexs, i, vals[i], weight(i))
    order = [vals[i] for i in sorted(nodes)]
    assert order == sorted(order), (hexs, order)
    return order


# ---------------------------------------------------------------------------
def main():
    groups = V.vector_groups()
    assert groups, "не найдены пары examples/vectors/**/*_log_tcode.txt + _log_huffm.txt"

    print("=== (A) инварианты нашего дерева ===")
    for name, tpath, hpath in groups:
        print("--- %s" % name)
        tcodes, by_tc = V.load_group(tpath, hpath)
        for h in tcodes:
            st, ooo, np_, lp, rep = check_invariants(h)
            print("%-10s N=%2d S=%2d R=%2d treesize=%2d | %s"
                  % (h, st["sizenods"], st["sizesyms"], st["rootidx"],
                     st["rootidx"] + 1, " ; ".join(rep)))

    print("\n=== (B) дерево лога: веса и порядок слития ===")
    for name, tpath, hpath in groups:
        print("--- %s" % name)
        tcodes, by_tc = V.load_group(tpath, hpath)
        for h in tcodes:
            blk = by_tc[h]
            order = check_log_weights(h, blk)
            print("%-10s vals поддеревьев по возрастанию: %s"
                  % (h, order))

    print("\n=== (C) изоморфизм: наше дерево vs дерево лога ===")
    for name, tpath, hpath in groups:
        print("--- %s" % name)
        tcodes, by_tc = V.load_group(tpath, hpath)
        for h in tcodes:
            st, ooo, _, _, _ = check_invariants(h)
            blk = by_tc[h]
            nodes, root = {}, None
            for a, b, idx, w in blk["links"]:
                nodes[idx] = (a, b)
            root = max(nodes)
            np1, lp1 = walk_our(ooo, st)
            np2, lp2 = walk_log(nodes, root, len(blk["bitpath"]))
            assert sorted(lp1.values()) == sorted(lp2.values()), h
            inv_leaf = {v: k for k, v in lp2.items()}
            inv_node = {v: k for k, v in np2.items()}
            im = {i: inv_node[np1[i]] for i in np1}
            lm = {i: inv_leaf[lp1[i]] for i in lp1}
            print("%-10s пути идентичны; внутренние: %s"
                  % (h, " ".join("%d->%d" % (a, b)
                                 for a, b in sorted(im.items(), reverse=True))))

    print("\n=== (D) чек-лист для testbench ===")
    for i, s in enumerate([
        "treesize == 2N+1; treenodes[rootidx].up==0 и .layer==0",
        "up[ребёнка]==родитель; layer[ребёнка]==layer[родителя]+1",
        "idx < sizesyms  <=>  left==right==0",
        "оба ребёнка внутреннего != друг другу и в [0..sizesyms)∪[sizesyms..rootidx]",
        "все узлы достижимы из корня ровно один раз; число==treesize",
        "листьев == sizesyms; коды уникальны и префиксно-свободны; Kraft==1",
        "множество путей == эталон из examples/vectors/**/*_log_huffm.txt",
    ], 1):
        print("  %d. %s" % (i, s))


if __name__ == "__main__":
    main()
