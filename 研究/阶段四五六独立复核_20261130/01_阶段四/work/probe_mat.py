# -*- coding: utf-8 -*-
import os, json
import numpy as np
import scipy.io as sio

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
R = os.path.join(BASE, "100帧独立扩展", "结果")
for name in ["序列638000_绝对像素功率.mat"]:
    p = os.path.join(R, name)
    print("==", name, os.path.getsize(p) / 1048576.0, "MB")
    info = sio.whosmat(p)
    print("n_vars:", len(info))
    for nm, shape, cls in info[:40]:
        print("   %-20s %-16s %s" % (nm, str(shape), cls))
