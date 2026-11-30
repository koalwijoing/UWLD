# -*- coding: utf-8 -*-
import os, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
M = sio.loadmat(os.path.join(BASE, "结果", "功率矩与完整协方差.mat"))
def rec(name):
    s = M[name]
    d = s[0,0]
    out = {}
    for f in d.dtype.names:
        a = np.asarray(d[f])
        out[f] = a
    return out
for name in ["s1_0_0","s1_0_2","s1_1_2","s1_0_4","s1_1_4"]:
    o = rec(name)
    print("==", name)
    for f in ["m","w","grad","parts","cov","cov_parts","dof","jk","bias","numeric_gradient"]:
        a = o[f]
        print("   %-16s shape=%s  %s" % (f, str(a.shape), np.array2string(a.ravel()[:8], precision=6, suppress_small=False)))
r = M["s1_repeats"][0,0]
for f in r.dtype.names:
    a = np.asarray(r[f]); print("repeat", f, a.shape, np.array2string(a.ravel()[:6], precision=6))
