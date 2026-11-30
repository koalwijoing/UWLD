# -*- coding: utf-8 -*-
import os, glob, csv, json, numpy as np, scipy.io as sio, datetime
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
RAW = os.path.join(BASE, "原始")

# 1) raw paired block integrity + CPU aggregation per snapshot
def blocks(pat):
    out = []
    for f in sorted(glob.glob(os.path.join(RAW, pat))):
        r = sio.loadmat(f)["row"][0,0]
        d = {k: np.asarray(r[k]) for k in r.dtype.names}
        out.append((os.path.basename(f), d))
    return out

print("%-4s %-5s %-6s %-12s %-12s %-10s %-10s" % ("j","ngrp","nblk","cpu_dyn_sum","cpu_stat_sum","closure_max","N"))
for j in range(1,7):
    bs = blocks("paired_%d_*.mat" % j)
    cd = sum(float(b[1]["cpu_dynamic"].ravel()[0]) for b in bs)
    cs = sum(float(b[1]["cpu_static"].ravel()[0]) for b in bs)
    clo = max(float(b[1]["closure"].ravel()[0]) for b in bs)
    Ns = set(int(b[1]["N"].ravel()[0]) for b in bs)
    print("%-4d %-5d %-6d %-12.4f %-12.4f %-10.2e %s" % (j, len(bs)//4, len(bs), cd, cs, clo, Ns))
    if j == 1:
        grp = sorted(set(int(b[1]["group"].ravel()[0]) for b in bs))
        seeds = [int(b[1]["seed"].ravel()[0]) for b in bs]
        print("   groups:", grp, "distinct seeds:", len(set(seeds)))

# 2) reference blocks (768k) for j=1 -> 2 groups x 24 blocks x 32000
bs = blocks("reference_1_*.mat")
print("\nreference_1 nblocks:", len(bs))
cd = sum(float(b[1].get("cpu_dynamic", np.array([0])).ravel()[0]) if "cpu_dynamic" in b[1] else 0.0 for b in bs)
print("reference keys:", [k for k in bs[0][1].keys()])
clo = max(float(b[1]["closure"].ravel()[0]) for b in bs) if "closure" in bs[0][1] else float('nan')
print("reference_1 blocks=%d sum_cpu=%.3f closure_max=%.2e N=%s" % (
    len(bs), cd, clo, set(int(b[1]["N"].ravel()[0]) for b in bs)))

# 3) mc_groups per seed from the three absolute-power MATs
print("\n-- mc_groups from 结果/序列*_绝对像素功率.mat --")
for s in [638000, 638001, 638002]:
    p = os.path.join(BASE, "100帧独立扩展", "结果", "序列%d_绝对像素功率.mat" % s)
    mg = sio.loadmat(p, variable_names=["mc_groups"])["mc_groups"].ravel().astype(int)
    u, c = np.unique(mg, return_counts=True)
    print("  %d: %s  frames6=%s" % (s, dict(zip(u.tolist(), c.tolist())), np.where(mg == 6)[0].tolist()[:20]))

# 4) mtime timeline
print("\n-- mtime timeline (key artifacts) --")
paths = ["冻结协议.json","输入指纹_运行前.csv","运行前git状态.txt","SHA256.csv","输入保护复核.csv",
         "结果/验收判定.json","结果/宽度估计与独立参考.csv","结果/功率矩与完整协方差.mat",
         "100帧独立扩展/冻结协议.json","100帧独立扩展/冻结协议指纹.csv","100帧独立扩展/冻结补采样清单.csv",
         "100帧独立扩展/结果/逐帧验收与MC组数.csv","100帧独立扩展/结果/三工况闪烁与质心.csv",
         "100帧独立扩展/结果/序列638000_绝对像素功率.mat","100帧独立扩展/100帧连续动态联合光场验收.md"]
for p in paths:
    fp = os.path.join(BASE, p.replace("/", os.sep))
    st = os.stat(fp)
    print("  %-45s %s  %12d bytes" % (p, datetime.datetime.fromtimestamp(st.st_mtime).isoformat(), st.st_size))
# raw block first/last
for pat in ["100帧独立扩展/原始/main_638000_*.mat","100帧独立扩展/原始/supplement_*.mat","原始/paired_1_1_01.mat","原始/reference_1_1_01.mat"]:
    fs = sorted(glob.glob(os.path.join(BASE, pat.replace("/", os.sep))))
    if fs:
        t0 = os.stat(fs[0]).st_mtime; t1 = os.stat(fs[-1]).st_mtime
        print("  %-45s first=%s last=%s n=%d" % (pat, datetime.datetime.fromtimestamp(t0).isoformat(), datetime.datetime.fromtimestamp(t1).isoformat(), len(fs)))
