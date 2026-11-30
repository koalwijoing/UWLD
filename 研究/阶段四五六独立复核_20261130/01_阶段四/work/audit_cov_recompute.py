# -*- coding: utf-8 -*-
import os, csv, math, json
import numpy as np, scipy.io as sio
from scipy import stats

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
M = sio.loadmat(os.path.join(BASE, "结果", "功率矩与完整协方差.mat"))
CROWS = list(csv.DictReader(open(os.path.join(BASE,"结果","宽度估计与独立参考.csv"), newline="", encoding="utf-8-sig")))
meth_order = ["直接16k","配对16k","配对65k","直接256k","直接768k"]
reg_order = ["全窗","中心"]

def get(snap, reg, meth):
    d = M["s%d_%d_%d" % (snap, reg, meth)][0,0]
    return {f: np.asarray(d[f], dtype=float) for f in d.dtype.names}

def widths_from_m(m):
    m = m.ravel()
    P, mx, my, mxx, myy, mxy = m
    vx = mxx/P - (mx/P)**2
    vy = myy/P - (my/P)**2
    return 2*math.sqrt(vx), 2*math.sqrt(vy)

print("%-4s %-4s %-8s %-2s %12s %12s %9s %12s %9s %6s" % ("snap","reg","method","ax","w_from_m","w_csv","rel%","rse_from_cov%","rse_csv%","dofcsv"))
maxw = 0.0; maxr = 0.0
results = {}
for snap in range(1,7):
    for ri, regname in enumerate(reg_order):
        for mi, meth in enumerate(meth_order):
            o = get(snap, ri, mi)
            wx, wy = widths_from_m(o["m"])
            # variance from cov: grad @ cov @ grad'
            g = o["grad"]; cov = o["cov"]
            v = np.einsum("ij,jk,ik->i", g, cov, g)
            se = np.sqrt(np.maximum(v, 0))
            parts = o["parts"].reshape(-1, 2) if o["parts"].ndim == 3 else o["parts"].reshape(-1,2)
            vsum = parts.sum(axis=0)
            # CSV rows
            for ai, (ax, w, s) in enumerate(zip(["x","y"], [wx, wy], se)):
                crow = [r for r in CROWS if int(r["snapshot"])==snap and r["region"]==regname and r["method"]==meth and r["axis"]==ax]
                if not crow:
                    print("MISSING CSV", snap, regname, meth, ax); continue
                r = crow[0]
                wc = float(r["width_mm"]); rc = float(r["rse_pct"])
                relw = (w*1e3 - wc)/wc*100
                rse = s/(w)*100
                relr = (rse - rc)/rc*100
                maxw = max(maxw, abs(relw)); maxr = max(maxr, abs(relr))
                results[(snap,regname,meth,ax)] = dict(w=w, wc=wc, rse=rse, rsec=rc, dof=float(r["dof"]),
                                                       parts=parts[:,ai], dofparts=o["dof"].ravel())
                if mi in (0,2,4):
                    print("%-4d %-4s %-8s %-2s %12.6f %12.6f %9.4f %12.6f %9.4f %6s" % (
                        snap, regname, meth, ax, w*1e3, wc, relw, rse, rc, r["dof"]))
print("\nMAX |w_from_m - w_csv| rel = %.3e %% ; MAX |rse_from_cov - rse_csv| rel = %.3e %%" % (maxw, maxr))

# ---- 12-item table recompute: 全窗 配对65k vs 直接768k, Welch t CI
print("\n== independent 12-item recompute ==")
print("%-4s %-2s %10s %10s %9s %9s %9s %8s %8s %-6s" % ("snap","ax","delta_calc","delta_csv","lo95","hi95","lo_csv","hi_csv","dof","pass"))
items = []
for snap in range(1,7):
    oc = get(snap, 0, 2); orr = get(snap, 0, 4)
    wc = widths_from_m(oc["m"]); wr = widths_from_m(orr["m"])
    vc = np.einsum("ij,jk,ik->i", oc["grad"], oc["cov"], oc["grad"])
    vr = np.einsum("ij,jk,ik->i", orr["grad"], orr["cov"], orr["grad"])
    pc = oc["parts"].reshape(-1,2); pr = orr["parts"].reshape(-1,2)
    dc = oc["dof"].ravel(); dr = orr["dof"].ravel()
    for ai, ax in enumerate(["x","y"]):
        d = (wc[ai]-wr[ai])/wr[ai]*100
        sed = math.sqrt(vc[ai]+vr[ai])/wr[ai]*100
        # Welch dof over all parts of both
        vs = list(pc[:,ai]) + list(pr[:,ai])
        dofs = list(dc) + list(dr)
        vs = [x for x in vs if x > 0]; dofs = [x for x in np.resize(dofs, len(vs))]
        if len(vs) != len(list(pc[:,ai]))+len(list(pr[:,ai])):
            pass
        dof_w = (sum(vs)**2)/sum((x*x)/dd for x, dd in zip(vs, dofs))
        tq = stats.t.ppf(0.975, dof_w)
        lo = d - tq*sed; hi = d + tq*sed
        r = [x for x in CROWS if int(x["snapshot"])==snap and x["region"]=="全窗" and x["method"]=="配对65k" and x["axis"]==ax][0]
        print("%-4d %-2s %10.5f %10s %9.4f %9.4f %9s %8s %8.2f %-6s" % (
            snap, ax, d, r["delta_pct"], lo, hi, r["lo95_pct"], r["hi95_pct"], dof_w, r["equivalent"]))
        items.append(dict(snapshot=snap, axis=ax, delta=d, lo=lo, hi=hi, dof=dof_w,
                          delta_csv=float(r["delta_pct"]), lo_csv=float(r["lo95_pct"]),
                          hi_csv=float(r["hi95_pct"]), dof_csv=float(r["dof"]),
                          w_cand=wc[ai]*1e3, w_ref=wr[ai]*1e3, se_c=math.sqrt(vc[ai])/wc[ai]*100,
                          se_r=math.sqrt(vr[ai])/wr[ai]*100,
                          pass_=abs(d)<2 and lo>-2 and hi<2))
json.dump(items, open(os.path.join(r"E:/UWLD/研究/阶段四五六独立复核_20261130/01_阶段四","work","width12_recompute.json"),"w"), indent=1)
print("\nmax |delta_calc-delta_csv| = %.2e pp" % max(abs(i["delta"]-i["delta_csv"]) for i in items))
print("max |CI calc-csv| = %.2e pp" % max(max(abs(i["lo"]-i["lo_csv"]), abs(i["hi"]-i["hi_csv"])) for i in items))
print("all 12 pass criteria:", all(i["pass_"] for i in items))
print("max cand RSE 配对65k 全窗 = %.4f%%" % max(i["se_c"] for i in items))
print("max ref RSE 直接768k 全窗 = %.4f%%" % max(i["se_r"] for i in items))
