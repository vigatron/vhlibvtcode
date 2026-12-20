#!/usr/bin/env python3
"""Дамп эталонного treenodes[] для одного TCode + разбор семантики layer/up."""
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import verify_tcode as V


def main(hexs):
    tcode, types = V.parse_tcode(hexs)
    st = V.stats(types)
    ref = V.ref_autoenumerate(types, st)
    two, sz, depth = V.two_pass(types, st)

    print("TCode  :", hexs, " bytes=", len(tcode), " tcode[0]=", tcode[0])
    print("types  :", "".join("FLRB"[t] for t in types), "=", types)
    print("N=%d sizesyms=%d rootidx=%d treesize=%d"
          % (st["sizenods"], st["sizesyms"], st["rootidx"], st["rootidx"] + 1))
    print("sz[]   :", sz)
    print("depth[]:", depth)
    print()

    print("idx  type  l   r   u   | C++ y | leaf-depth | path")
    paths = V.leaf_paths(ref, st)
    for i in range(st["rootidx"] + 1):
        t = "-" if i < st["sizesyms"] else "FLRB"[types[st["rootidx"] - i]]
        p = paths.get(i, "")
        print("%3d  %s   %3d %3d %3d |  %3d  |   %3s      | %s"
              % (i, t, ref[i]["l"], ref[i]["r"], ref[i]["u"],
                 ref[i]["y"], (depth[st["rootidx"] - i] + 1) if i >= st["sizesyms"] else "",
                 p))
    print()
    print("Проверка: root.up=%d (0 => нет родителя, т.к. родитель всегда >=%d)"
          % (ref[st["rootidx"]]["u"], st["sizesyms"]))
    print("C++ y: внутренние=0, листья=глубина. Spec '0=leaf' => противоположно.")
    print("l==r==0 только у листьев:",
          all((ref[i]["l"] == 0 and ref[i]["r"] == 0) == (i < st["sizesyms"])
              for i in range(st["rootidx"] + 1)))
    print("ref == two-pass:",
          all(ref[i]["l"] == two[i]["l"] and ref[i]["r"] == two[i]["r"]
              and ref[i]["u"] == two[i]["u"] for i in range(st["rootidx"] + 1)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "0BF23648")
