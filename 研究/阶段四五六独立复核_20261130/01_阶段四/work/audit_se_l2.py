# -*- coding: utf-8 -*-
import os, csv, math, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
R = os.path.join(BASE, "100帧独立扩展", "结果")
fin = list(csv.DictReader(open(os.path.join(R,"逐帧验收与MC组数.csv"), newline="", encoding="utf-8-sig")))
first = list(csv.DictReader(open(os.path.join(R,"首遍验收与已补验帧.csv"), newline="", encoding="utf-8-sig")))
print("rows fin/first:", len(fin), len(first))
cols = ["mc_groups","scatter_R3_RSE_pct","joint_L2_pct","cx_SE_px","cy_SE_px","width_x_RSE_pct","width_y_RSE_pct","joint_R3_RSE_pct","joint_R055_RSE_pct","pass_all","near_gate"]
ndiff = 0; per = []
for a, b in zip(fin, first):
    assert (a["seed"],a["frame"]) == (b["seed"],b["frame"])
    d = [c for c in cols if a[c] != b[c]]
    if d:
        ndiff += 1
        per.append((a["seed"], a["frame"], a["mc_groups"], b["mc_groups"], d,
                    float(a["width_x_RSE_pct"])/max(float(b["width_x_RSE_pct"]),1e-300),
                    float(a["joint_L2_pct"])/max(float(b["joint_L2_pct"]),1e-300)))
print("rows differing fin vs first:", ndiff)
for x in per[:8]: print("   ", x)
if per:
    rx = np.array([p[5] for p in per]); rl = np.array([p[6] for p in per])
    print("width RSE ratio fin/first: min=%.4f med=%.4f max=%.4f (1/sqrt2=0.7071)" % (rx.min(), np.median(rx), rx.max()))
    print("L2 ratio fin/first: min=%.4f med=%.4f max=%.4f" % (rl.min(), np.median(rl), rl.max()))
print("near_gate True in first-pass:", sum(1 for r in first if r["near_gate"]=="True"),
      " mc_groups=6 in first-pass:", sum(1 for r in first if r["mc_groups"]=="6"))

# direct768k cpu from width CSV vs raw reference blocks
W = list(csv.DictReader(open(os.path.join(BASE,"结果","宽度估计与独立参考.csv"), newline="", encoding="utf-8-sig")))
for snap in [1,2]:
    cpu = set(r["cpu_s"] for r in W if int(r["snapshot"])==snap and r["method"]=="直接768k")
    cpu16 = set(r["cpu_s"] for r in W if int(r["snapshot"])==snap and r["method"]=="直接16k")
    cpu65 = set(r["cpu_s"] for r in W if int(r["snapshot"])==snap and r["method"]=="配对65k")
    print("snap%d csv cpu: 768k=%s 16k=%s 65k=%s" % (snap, cpu, cpu16, cpu65))

# reproduce joint_L2_pct / cx_SE_px from joint_SE_W (seed 638000, all 100 frames)
mg = sio.loadmat(os.path.join(R,"序列638000_绝对像素功率.mat"), variable_names=["joint_dynamic","joint_SE_W","x_m"])
jd = mg["joint_dynamic"]; se = mg["joint_SE_W"]; x = np.asarray(mg["x_m"]).ravel()
Xg, Yg = np.meshgrid(x, x, indexing="xy")
csvrows = {(r["seed"],int(r["frame"])): r for r in fin}
print("\n%-5s %10s %10s %9s | %10s %10s %9s" % ("frame","L2_calc","L2_csv","rel%","cxSE_calc","cxSE_csv","rel%"))
l2rel = []; cxrel = []
for k in range(100):
    img = jd[k]; s = se[k]
    P = img.sum()
    l2 = float(np.sqrt((s**2).sum())/np.sqrt((img**2).sum())*100)
    cx = float((img*Xg).sum()/P)
    secx = float(np.sqrt(((s*(Xg-cx))**2).sum())/P)
    r = csvrows[("638000", k+1)]
    l2c = float(r["joint_L2_pct"]); cxc = float(r["cx_SE_px"])
    l2rel.append((l2-l2c)/l2c*100); cxrel.append((secx-cxc)/cxc*100)
    if k < 5:
        print("%-5d %10.5f %10.5f %9.4f | %10.5f %10.5f %9.4f" % (k+1, l2, l2c, l2rel[-1], secx, cxc, cxrel[-1]))
l2rel = np.array(l2rel); cxrel = np.array(cxrel)
print("\nL2 rel-diff: mean=%.4f%% max|.|=%.4f%% ; cxSE rel-diff: mean=%.4f%% max|.|=%.4f%%" % (
    l2rel.mean(), np.abs(l2rel).max(), cxrel.mean(), np.abs(cxrel).max()))
