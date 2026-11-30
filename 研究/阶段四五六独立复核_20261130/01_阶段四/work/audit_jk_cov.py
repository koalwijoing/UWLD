# -*- coding: utf-8 -*-
import os, csv, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
P = os.path.join(BASE, "结果", "宽度估计与独立参考.csv")
rows = list(csv.DictReader(open(P, newline="", encoding="utf-8-sig")))
print("-- jackknife claims --")
d = [abs(float(r["rse_pct"])-float(r["jackknife_rse_pct"])) for r in rows]
print("max |rse - jackknife_rse| all rows = %.6f pp (claim 0.0103)" % max(d))
for meth in sorted(set(r["method"] for r in rows)):
    sub = [r for r in rows if r["method"]==meth]
    dd = [abs(float(r["rse_pct"])-float(r["jackknife_rse_pct"])) for r in sub]
    bb = [abs(float(r["jackknife_bias_pct"])) for r in sub]
    print("  %-8s maxdiff=%.6f pp  max|bias|=%.6f%%" % (meth, max(dd), max(bb)))
sub = [r for r in rows if r["method"]=="配对65k"]
print("配对65k max|jackknife_bias| = %.6f%% (claim 0.0010)" % max(abs(float(r["jackknife_bias_pct"])) for r in sub))

M = sio.loadmat(os.path.join(BASE, "结果", "功率矩与完整协方差.mat"))
print("\n== 功率矩与完整协方差.mat ==")
for k, v in M.items():
    if k.startswith("__"): continue
    a = np.asarray(v)
    print("  %-28s shape=%-16s dtype=%s" % (k, str(a.shape), a.dtype))
