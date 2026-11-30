# -*- coding: utf-8 -*-
import csv, os, json
import numpy as np

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
CSVP = os.path.join(BASE, "100帧独立扩展", "结果", "逐帧验收与MC组数.csv")

with open(CSVP, newline="", encoding="utf-8-sig") as f:
    rd = csv.DictReader(f)
    rows = list(rd)
print("header:", rd.fieldnames)
print("n_rows:", len(rows))

seeds = sorted(set(r["seed"] for r in rows))
print("seeds:", seeds)
per_seed = {s: sum(1 for r in rows if r["seed"] == s) for s in seeds}
print("frames_per_seed:", per_seed)
frames = [int(r["frame"]) for r in rows]
print("frame_min/max:", min(frames), max(frames), "unique:", len(set(frames)))
g = {}
for r in rows:
    g.setdefault(int(r["mc_groups"]), 0)
    g[int(r["mc_groups"])] += 1
print("mc_groups distribution:", g)

cols = ["scatter_R3_RSE_pct","joint_L2_pct","cx_SE_px","cy_SE_px","width_x_RSE_pct",
        "width_y_RSE_pct","joint_R3_RSE_pct","joint_R055_RSE_pct"]
mx = {}
for c in cols:
    v = np.array([float(r[c]) for r in rows])
    mx[c] = (float(v.max()), int(v.argmax()))
    print("%-22s max=%.10g at seed=%s frame=%s  min=%.6g mean=%.6g" % (
        c, v.max(), rows[v.argmax()]["seed"], rows[v.argmax()]["frame"], v.min(), v.mean()))
print("n_pass_all_true:", sum(1 for r in rows if r["pass_all"] == "True"))
print("near_gate_true:", sum(1 for r in rows if r["near_gate"] == "True"))

# 报告声明值
claim = {"scatter_R3_RSE_pct": 0.39226, "joint_L2_pct": 2.9013, "cx_SE_px": 0.061206,
         "cy_SE_px": 0.071334, "width_x_RSE_pct": 1.3201, "width_y_RSE_pct": 1.0036,
         "joint_R3_RSE_pct": 0.0038736, "joint_R055_RSE_pct": 0.030391}
print("\n--- claim compare ---")
for c, cv in claim.items():
    m = mx[c][0]
    rel = abs(m - cv) / abs(cv) * 100 if cv else float('nan')
    print("%-22s claim=%.7g recomputed=%.10g rel_diff=%.4f%%  %s" % (
        c, cv, m, rel, "MATCH<=0.01%" if rel <= 0.01 else "DIFF"))

json.dump({"rows": len(rows), "per_seed": per_seed, "mc_groups": g, "maxima": mx,
           "claim": claim}, open(os.path.join(r"E:/UWLD/研究/阶段四五六独立复核_20261130/01_阶段四", "work", "frames_csv.json"), "w"), indent=1)
