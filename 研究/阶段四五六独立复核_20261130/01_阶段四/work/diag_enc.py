# -*- coding: utf-8 -*-
import os, csv
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
P = os.path.join(BASE, "结果", "宽度估计与独立参考.csv")
raw = open(P, "rb").read(400)
print("raw head bytes:", raw[:200])
rows = list(csv.DictReader(open(P, newline="", encoding="utf-8-sig")))
regions = sorted(set(r["region"] for r in rows))
for x in regions:
    print("region:", repr(x), x.encode("utf-8"), x.encode("gbk", "replace"))
methods = sorted(set(r["method"] for r in rows))
for x in methods:
    print("method:", repr(x), x.encode("utf-8"))
print("stdout enc check")
