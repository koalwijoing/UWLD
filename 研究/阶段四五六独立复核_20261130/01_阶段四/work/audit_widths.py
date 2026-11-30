# -*- coding: utf-8 -*-
import os, csv, json, math
import numpy as np
from collections import defaultdict

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
P = os.path.join(BASE, "结果", "宽度估计与独立参考.csv")
rows = list(csv.DictReader(open(P, newline="", encoding="utf-8-sig")))
print("rows:", len(rows), "cols:", list(rows[0].keys()))
regions = sorted(set(r["region"] for r in rows))
methods = sorted(set(r["method"] for r in rows))
snaps = sorted(set(int(r["snapshot"]) for r in rows))
print("regions:", regions)
print("methods:", methods)
print("snapshots:", snaps)

key = lambda r: (int(r["snapshot"]), r["region"], r["axis"])
ref = {}
for r in rows:
    if r["method"] == "直接768k":
        ref[key(r)] = float(r["width_mm"])
print("ref(直接768k) count:", len(ref))

# 12-item table for 全窗 + 配对65k
focus_region = "全窗"
print("\n%-6s %-3s %10s %10s %9s %10s %10s %7s %-6s %-9s" % (
    "snap","ax","w_cand","w_ref","delta%","lo95%","hi95%","dof","pass","cpu"))
items = []
for r in rows:
    if r["method"] != "配对65k" or r["region"] != focus_region:
        continue
    k = key(r)
    wc = float(r["width_mm"]); wr = ref[k]
    d_calc = (wc - wr)/wr*100
    d_file = float(r["delta_pct"])
    se_c = float(r["rse_pct"])/100*wc   # SE of width from RSE
    se_r = None
    # find ref row rse
    for r2 in rows:
        if r2["method"] == "直接768k" and key(r2) == k:
            se_r = float(r2["rse_pct"])/100*wr
    lo = float(r["lo95_pct"]); hi = float(r["hi95_pct"]); dof = float(r["dof"])
    # Welch interval recompute
    v_c, v_r = se_c**2, se_r**2
    se_d = math.sqrt(v_c+v_r)
    dof_c = 5.0  # placeholder
    z = 1.959964
    lo_c = d_calc - z*se_d/wr*100
    items.append(dict(snapshot=int(r["snapshot"]), axis=r["axis"], w_cand=wc, w_ref=wr,
                      delta_calc=d_calc, delta_file=d_file, lo=lo, hi=hi, dof=dof,
                      se_c_pct=float(r["rse_pct"]), se_r_pct=float(r["rse_pct"]),
                      lo_calc=lo_c, hi_calc=lo_c+2*z*se_d/wr*100,
                      pass_file=r["pass_rse"],
                      eq=r["equivalent"], cpu=float(r["cpu_s"]),
                      rvxcpu=float(r["relative_variance_times_cpu"])))
    print("%-6d %-3s %10.6f %10.6f %9.4f %10.4f %10.4f %7.3f %-6s %-9.3f" % (
        int(r["snapshot"]), r["axis"], wc, wr, d_calc, lo, hi, dof, r["equivalent"], float(r["cpu_s"])))
print("\ndelta_file vs delta_calc max abs diff: %.3e" % max(abs(i["delta_file"]-i["delta_calc"]) for i in items))

# CI consistency: implied half-width / (z*se_d)
print("\n%-6s %-3s %10s %10s %10s %8s" % ("snap","ax","halfwidth","z*se_d","ratio","dof"))
for r in rows:
    if r["method"] != "配对65k" or r["region"] != focus_region:
        continue
    k = key(r); wc = float(r["width_mm"]); wr = ref[k]
    se_c = float(r["rse_pct"])/100*wc
    for r2 in rows:
        if r2["method"] == "直接768k" and key(r2) == k:
            se_r = float(r2["rse_pct"])/100*wr
    hw = (float(r["hi95_pct"]) - float(r["lo95_pct"]))/2
    mid = (float(r["hi95_pct"]) + float(r["lo95_pct"]))/2
    zsd = 1.959964*math.sqrt(se_c**2+se_r**2)/wr*100
    print("%-6d %-3s %10.4f %10.4f %10.4f %8.2f mid=%.4f" % (
        int(r["snapshot"]), r["axis"], hw, zsd, hw/zsd if zsd else float('nan'), float(r["dof"]), mid))

# method-level stats
print("\n-- method stats (全窗) --")
for meth in methods:
    sub = [r for r in rows if r["method"] == meth and r["region"] == focus_region]
    rse = np.array([float(r["rse_pct"]) for r in sub])
    cpu = np.array([float(r["cpu_s"]) for r in sub])
    print("%-10s n=%2d RSE min=%.4f max=%.4f  pass_rse=%d/%d  equivalent=%d/%d cpu mean=%.3f" % (
        meth, len(sub), rse.min(), rse.max(), sum(r["pass_rse"]=="True" for r in sub), len(sub),
        sum(r["equivalent"]=="True" for r in sub), len(sub), cpu.mean()))
print("claim: 配对65k RSE 0.169-0.427")
sub = [r for r in rows if r["method"]=="配对65k" and r["region"]==focus_region]
print("  配对65k actual: %.4f - %.4f" % (min(float(r['rse_pct']) for r in sub), max(float(r['rse_pct']) for r in sub)))
for meth, lo_h, hi_h in [("直接16k",0.850,1.963),("配对16k",0.119,1.158),("直接256k",0.355,0.794),("直接768k",0.255,0.360)]:
    sub = [r for r in rows if r["method"]==meth and r["region"]==focus_region]
    print("  %s claim %.3f-%.3f actual %.3f-%.3f cpu claim? mean=%.2f" % (
        meth, lo_h, hi_h, min(float(r['rse_pct']) for r in sub), max(float(r['rse_pct']) for r in sub),
        np.mean([float(r['cpu_s']) for r in sub])))

# ratio check
print("\n-- relative_variance_times_cpu check (配对65k / 直接16k) --")
by = defaultdict(dict)
for r in rows:
    if r["region"] != focus_region: continue
    by[(int(r["snapshot"]), r["axis"])][r["method"]] = r
ratios = []
for k, d in sorted(by.items()):
    if "配对65k" in d and "直接16k" in d:
        a, b = d["配对65k"], d["直接16k"]
        num = (float(a["rse_pct"])**2)*float(a["cpu_s"])
        den = (float(b["rse_pct"])**2)*float(b["cpu_s"])
        ratios.append(num/den)
        print("snap%d %s ratio=%.3f (file 直接16k rvxcpu=%.4g, 配对65k=%.4g)" % (
            k[0], k[1], num/den, float(b["relative_variance_times_cpu"]), float(a["relative_variance_times_cpu"])))
print("ratio range: %.3f - %.3f (claim 1.31-20.56)" % (min(ratios), max(ratios)))
json.dump(items, open(os.path.join(r"E:/UWLD/研究/阶段四五六独立复核_20261130/01_阶段四","work","widths_focus.json"),"w"), indent=1, default=str)
