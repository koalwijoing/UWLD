# -*- coding: utf-8 -*-
import os, glob, json, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
RAW = os.path.join(BASE, "原始")
fs = sorted(glob.glob(os.path.join(RAW, "paired_1_*.mat")))
print("paired_1 files:", len(fs))
m = sio.loadmat(fs[0])
for k, v in m.items():
    if k.startswith("__"): continue
    a = np.asarray(v)
    print("  %-16s shape=%-12s dtype=%-8s %s" % (k, str(a.shape), a.dtype,
        np.array2string(a.ravel()[:10], precision=8) if a.size <= 200 else ""))
