#!/usr/bin/env python3
"""Фаззинг: генерация валидных последовательностей типов TCode и
сверка трёх реализаций (рекурсивный C++-референс, двухпроходный, стековый DFS)."""
import random
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import verify_tcode as V

NODE_CHILDREN = [0, 1, 1, 2]  # F, L, R, B
MAXSTACK = 0
MAXN = 0


def gen_types(rng, maxn):
    """Слот-грамматика: 1 свободный слот (корень), каждый тип забирает слот
    и добавляет node_children(t) новых. Процесс обязан кончиться нулём слотов,
    поэтому последний тип всегда F."""
    slots = 1
    types = []
    while slots > 0:
        rem = maxn - len(types)
        ok = []
        for t in range(4):
            s2 = slots + NODE_CHILDREN[t] - 1
            if s2 >= 0 and s2 <= rem - 1:
                ok.append(t)
        if not ok:
            return None
        t = rng.choice(ok)
        slots += NODE_CHILDREN[t] - 1
        types.append(t)
    return types


def cmp(a, b, n):
    for i in range(n):
        if (a[i]["l"], a[i]["r"], a[i]["u"], a[i]["y"]) != \
           (b[i]["l"], b[i]["r"], b[i]["u"], b[i]["y"]):
            return i
    return -1


def main():
    global MAXSTACK, MAXN
    rng = random.Random(12345)
    NTEST = 20000
    fails = 0
    maxn_seen = 0
    for _ in range(NTEST):
        types = gen_types(rng, rng.randint(1, 28))
        if not types:
            continue
        st = V.stats(types)
        N = st["sizenods"]
        maxn_seen = max(maxn_seen, N)
        # инварианты
        if not V.rtl_would_accept(types):
            print("RTL-REJECT FAIL", types)
            fails += 1
            continue
        if not (st["nf"] == st["nb"] + 1
                and st["sizesyms"] == st["sizenods"] + 1
                and st["rootidx"] == 2 * st["sizenods"]):
            print("INVARIANT FAIL", types, st)
            fails += 1
            continue
        ref = V.ref_autoenumerate(types, st)
        two, sz, depth = V.two_pass(types, st)
        V.stack_dfs.maxdepth = 0
        dfs = V.stack_dfs(types, st)
        MAXSTACK = max(MAXSTACK, V.stack_dfs.maxdepth)
        MAXN = max(MAXN, N)
        i = cmp(ref, two, st["rootidx"] + 1)
        j = cmp(ref, dfs, st["rootidx"] + 1)
        if i >= 0 or j >= 0:
            fails += 1
            print("MISMATCH types=%s two@%d dfs@%d" % (types, i, j))
            if fails > 5:
                break
        # пути листьев должны быть уникальны и покрывать все листья
        p = V.leaf_paths(ref, st)
        if len(p) != st["sizesyms"] or len(set(p.values())) != st["sizesyms"]:
            print("PATH FAIL", types, len(p))
            fails += 1
    print("tests=%d fails=%d maxN=%d maxStackDepth=%d"
          % (NTEST, fails, MAXN, MAXSTACK))
    print("OK" if fails == 0 else "FAILED")


if __name__ == "__main__":
    main()
