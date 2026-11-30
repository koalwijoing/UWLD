# -*- coding: utf-8 -*-
import csv
p = r"E:/UWLD/研究/阶段四五六独立复核_20261130/01_阶段四/audit_阶段四.csv"
rows = list(csv.DictReader(open(p, newline="", encoding="utf-8-sig")))
print("cols:", len(rows[0]), list(rows[0].keys()))
print("rows:", len(rows))
from collections import Counter
print("grades:", dict(Counter(r["等级"] for r in rows)))
print("modules:", dict(Counter(r["模块"] for r in rows)))
for r in rows[:3]:
    print("---", r["item_id"], "|", r["等级"])
    for k, v in r.items():
        print("   ", k, ":", v[:90])
