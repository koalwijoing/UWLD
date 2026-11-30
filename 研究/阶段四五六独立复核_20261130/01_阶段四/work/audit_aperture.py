# -*- coding: utf-8 -*-
import os, json
import numpy as np, scipy.io as sio

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
R = os.path.join(BASE, "100帧独立扩展", "结果")
seed = 638000
m = sio.loadmat(os.path.join(R, "序列%d_绝对像素功率.mat" % seed))
bm, ds, jd = m["ballistic"], m["dynamic_scatter"], m["joint_dynamic"]
st, b0 = m["static_scatter_for_maps"], m["ballistic_no_turbulence"]
x = np.asarray(m["x_m"]).ravel()

A = b0 + st
B = bm + st[None]
C = jd + st[None]
csvv = {("A","R3"):6.457822494875971e-05, ("A","R055"):2.426406604771537e-05,
        ("B","R3"):6.448265906225029e-05, ("B","R055"):2.2255771761222057e-05,
        ("C","R3"):6.448017237098086e-05, ("C","R055"):2.2249951910013372e-05}

def grid(kind):
    if kind == "centers":
        return x, x
    if kind == "linspace":
        e = np.linspace(-12e-3, 12e-3, 288)
        return e, e
    if kind == "edgesmid":
        e = np.linspace(-12e-3, 12e-3, 289); e = 0.5*(e[1:]+e[:-1])
        return e, e

print("%-10s %-6s %-6s %14s %14s %10s" % ("grid","case","ap","mine","csv","reldiff%"))
best = None
for gridkind in ["centers","linspace","edgesmid"]:
    gx, gy = grid(gridkind)
    Xg, Yg = np.meshgrid(gx, gy, indexing="xy")
    Rg = np.hypot(Xg, Yg)
    for strict in [False, True]:
        for (case, ap) in [("A","R3"),("A","R055"),("B","R3"),("B","R055"),("C","R3"),("C","R055")]:
            rad = 3.0e-3 if ap == "R3" else 0.55e-3
            mask = (Rg < rad) if strict else (Rg <= rad)
            mp = {"A":A, "B":B, "C":C}[case]
            if case == "A":
                v = float(mp[mask].sum())
            else:
                v = float(np.mean([mp[k][mask].sum() for k in range(100)]))
            ref = csvv[(case,ap)]
            print("%-10s %-6s %-6s %14.8g %14.8g %10.5f  strict=%s npix=%d" % (
                gridkind, case, ap, v, ref, (v-ref)/ref*100, strict, mask.sum()))
print("\n-- full window sums --")
print("A sum=%.8g  B mean=%.8g  C mean=%.8g  (CSV has no full-window column)" % (
    A.sum(), np.mean([B[k].sum() for k in range(100)]), np.mean([C[k].sum() for k in range(100)])))

# centroid RMS
for case, mp in [("B", B), ("C", C)]:
    cs = []
    for k in range(100):
        img = mp[k]
        tot = img.sum()
        cx = float((img * Xg).sum() / tot); cy = float((img * Yg).sum() / tot)
        cs.append((cx, cy))
    cs = np.array(cs)
    rms = float(np.sqrt(np.mean(cs[:,0]**2 + cs[:,1]**2)))
    rms_dm = float(np.sqrt(np.mean((cs[:,0]-cs[:,0].mean())**2 + (cs[:,1]-cs[:,1].mean())**2)))
    print("%s centroid RMS vs axis=%.6g mm ; vs mean=%.6g mm ; mean cx=%.6g cy=%.6g IQR cx=%.3g" % (
        case, rms*1e3, rms_dm*1e3, cs[:,0].mean()*1e3, cs[:,1].mean()*1e3,
        np.percentile(cs[:,0],75)-np.percentile(cs[:,0],25)))

# widths: second moment under several normalizations
for case, mp in [("B", B), ("C", C)]:
    for defn in ["2sigma","4sigma"]:
        wx, wy = [], []
        for k in range(100):
            img = mp[k]; tot = img.sum()
            cx = (img*Xg).sum()/tot; cy = (img*Yg).sum()/tot
            vx = ((img*(Xg-cx)**2).sum()/tot); vy = ((img*(Yg-cy)**2).sum()/tot)
            f = 2.0 if defn == "2sigma" else 4.0
            wx.append(f*np.sqrt(vx)); wy.append(f*np.sqrt(vy))
        print("%s width(%s): mean wx=%.6g wy=%.6g mm ; std wx=%.3g" % (
            case, defn, np.mean(wx)*1e3, np.mean(wy)*1e3, np.std(wx)*1e3))
