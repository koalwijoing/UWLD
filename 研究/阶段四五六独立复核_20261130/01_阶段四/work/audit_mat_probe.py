# -*- coding: utf-8 -*-
import os, json, time
import numpy as np
import scipy.io as sio

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
R = os.path.join(BASE, "100帧独立扩展", "结果")

seed = 638000
p = os.path.join(R, "序列%d_绝对像素功率.mat" % seed)
t0 = time.time()
m = sio.loadmat(p)
print("load_s: %.1f" % (time.time() - t0))
for k in ["ballistic","dynamic_scatter","joint_dynamic","static_scatter_for_maps",
          "ballistic_no_turbulence","joint_SE_W","t_s","x_m","mc_groups"]:
    a = m[k]
    print("%-24s shape=%s dtype=%s min=%.6g max=%.6g sum=%.6g" % (k, a.shape, a.dtype, np.min(a), np.max(a), np.sum(a)))

bm = m["ballistic"]; ds = m["dynamic_scatter"]; jd = m["joint_dynamic"]
st = m["static_scatter_for_maps"]; b0 = m["ballistic_no_turbulence"]
x = np.asarray(m["x_m"]).ravel(); t = np.asarray(m["t_s"]).ravel()
print("x_m: n=%d first=%.6g last=%.6g median_dx=%.6g mm" % (len(x), x[0], x[-1], 1000*np.median(np.diff(x))))
print("t_s: first=%.4f last=%.4f median_dt=%.4f" % (t[0], t[-1], np.median(np.diff(t))))
print("mc_groups:", np.asarray(m["mc_groups"]).ravel().astype(int).tolist()[:10], "counts:", {int(k): int(v) for k, v in zip(*np.unique(np.asarray(m["mc_groups"]).ravel(), return_counts=True))})

# semantics tests on frame 0
i = 0
print("\n-- semantics frame 0 --")
print("sum b0 = %.6g; sum st = %.6g; sum(b0+st) = %.6g" % (b0.sum(), st.sum(), (b0+st).sum()))
print("sum bm0 = %.6g; sum jd0 = %.6g; sum(bm0+ds0) = %.6g; sum(bm0+ds0+st) = %.6g" % (
    bm[i].sum(), jd[i].sum(), (bm[i]+ds[i]).sum(), (bm[i]+ds[i]+st).sum()))
print("max|jd - (bm+ds)| = %.6g" % np.abs(jd[i]-(bm[i]+ds[i])).max())
print("max|jd - (bm+ds+st)| = %.6g" % np.abs(jd[i]-(bm[i]+ds[i]+st)).max())
print("dynamic_scatter sum over frames: first=%.6g last=%.6g" % (ds[0].sum(), ds[-1].sum()))

# pixel area and aperture masks
dx = np.diff(x)
px_area = float(np.mean(dx)**2)
Xg, Yg = np.meshgrid(x, x, indexing="xy")
Rg = np.hypot(Xg, Yg)
mR3 = Rg <= 3.0e-3
mR055 = Rg <= 0.55e-3
print("\npixels: R3=%d R055=%d px_area=%.6g m^2" % (mR3.sum(), mR055.sum(), px_area))

def rpow(a):  # aperture power
    return float(a[mR3].sum()), float(a[mR055].sum())

print("\n-- aperture powers (W) --")
A_full = b0 + st
print("A  R3=%.10g R055=%.10g" % rpow(A_full))
B_full = bm + st[None]
C_full = jd + st[None]
print("B  mean R3=%.10g R055=%.10g  (std R3=%.3g)" % (
    np.mean([rpow(B_full[k])[0] for k in range(100)]),
    np.mean([rpow(B_full[k])[1] for k in range(100)]),
    np.std([rpow(B_full[k])[0] for k in range(100)])))
print("C  mean R3=%.10g R055=%.10g" % (
    np.mean([rpow(C_full[k])[0] for k in range(100)]),
    np.mean([rpow(C_full[k])[1] for k in range(100)])))
print("C(jd only) mean R3=%.10g R055=%.10g" % (
    np.mean([rpow(jd[k])[0] for k in range(100)]),
    np.mean([rpow(jd[k])[1] for k in range(100)])))
# scintillation
for nm, maps in [("B", B_full), ("C", C_full)]:
    v = np.array([rpow(maps[k])[0] for k in range(100)])
    w = np.array([rpow(maps[k])[1] for k in range(100)])
    print("%s  scint R3=%.8g R055=%.8g ; mean R3=%.10g mean R055=%.10g" % (
        nm, np.var(v)/np.mean(v)**2, np.var(w)/np.mean(w)**2, v.mean(), w.mean()))
