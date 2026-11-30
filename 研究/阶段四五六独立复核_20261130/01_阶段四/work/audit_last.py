# -*- coding: utf-8 -*-
import os, csv, math, json, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
R = os.path.join(BASE,"100帧独立扩展","结果")
W = list(csv.DictReader(open(os.path.join(BASE,"结果","宽度估计与独立参考.csv"), newline="", encoding="utf-8-sig")))
# rvxcpu ratio range
rat = []
for snap in range(1,7):
    for ax in ["x","y"]:
        a = [r for r in W if int(r["snapshot"])==snap and r["region"]=="全窗" and r["method"]=="直接16k" and r["axis"]==ax][0]
        b = [r for r in W if int(r["snapshot"])==snap and r["region"]=="全窗" and r["method"]=="配对65k" and r["axis"]==ax][0]
        rat.append(float(a["relative_variance_times_cpu"])/float(b["relative_variance_times_cpu"]))
print("rvxcpu ratio (16k/65k): min=%.4f max=%.4f" % (min(rat), max(rat)))
# rvxcpu formula check
r0 = [r for r in W if int(r["snapshot"])==1 and r["region"]=="全窗" and r["method"]=="直接16k" and r["axis"]=="x"][0]
print("rvxcpu formula check: (rse/100)^2*cpu = %.10g vs file %.10g" % ((float(r0["rse_pct"])/100)**2*float(r0["cpu_s"]), float(r0["relative_variance_times_cpu"])))
# C centroid with jd only
d = sio.loadmat(os.path.join(R,"序列638000_绝对像素功率.mat"), variable_names=["joint_dynamic","x_m"])
jd = d["joint_dynamic"]; x = np.asarray(d["x_m"]).ravel(); Xg,Yg = np.meshgrid(x,x,indexing="xy")
cs = []
for k in range(100):
    img = jd[k]; P = img.sum()
    cs.append(((img*Xg).sum()/P, (img*Yg).sum()/P))
cs = np.array(cs)
print("C centroid (jd only) RMS about mean = %.6f mm ; about axis = %.6f mm (csv 0.350586)" % (
    np.sqrt(np.mean((cs[:,0]-cs[:,0].mean())**2+(cs[:,1]-cs[:,1].mean())**2))*1e3,
    np.sqrt(np.mean(cs[:,0]**2+cs[:,1]**2))*1e3))
# B centroid exact
d2 = sio.loadmat(os.path.join(R,"序列638000_绝对像素功率.mat"), variable_names=["ballistic","static_scatter_for_maps","x_m"])
bm = d2["ballistic"]; st = d2["static_scatter_for_maps"]
cs2 = []
for k in range(100):
    img = bm[k]+st; P = img.sum()
    cs2.append(((img*Xg).sum()/P, (img*Yg).sum()/P))
cs2 = np.array(cs2)
print("B centroid RMS about mean = %.9f mm (csv 0.3400269103817882)" % (np.sqrt(np.mean((cs2[:,0]-cs2[:,0].mean())**2+(cs2[:,1]-cs2[:,1].mean())**2))*1e3))
# B scintillation check variants
for case, mm in [("B", bm+st), ("C", jd)]:
    for ddof in [0,1]:
        v = np.array([mm[k][np.hypot(Xg,Yg)<=3e-3].sum() for k in range(100)])
        w = np.array([mm[k][np.hypot(Xg,Yg)<=0.55e-3].sum() for k in range(100)])
        print("%s ddof=%d scint R3=%.8g R055=%.8g" % (case, ddof, np.var(v, ddof=ddof)/v.mean()**2, np.var(w, ddof=ddof)/w.mean()**2))
# input fingerprint csv head
f = open(os.path.join(BASE,"输入指纹_运行前.csv"), encoding="utf-8-sig").read().splitlines()
print("\n指纹行数:", len(f)); print("\n".join(f[:4]))
g = open(os.path.join(BASE,"输入保护复核.csv"), encoding="utf-8-sig").read().splitlines()
print("输入保护复核 header:", g[0][:150]); print("行数:", len(g)); print("例:", g[1][:150])
