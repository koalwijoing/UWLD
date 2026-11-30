# -*- coding: utf-8 -*-
import os, glob, csv, numpy as np, scipy.io as sio
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
RAW = os.path.join(BASE, "原始"); R = os.path.join(BASE,"100帧独立扩展","结果")
W = list(csv.DictReader(open(os.path.join(BASE,"结果","宽度估计与独立参考.csv"), newline="", encoding="utf-8-sig")))
def cpus(j, pat):
    tot = 0.0; n = 0
    for f in glob.glob(os.path.join(RAW, pat % j)):
        r = sio.loadmat(f)["row"][0,0]; d = {k: np.asarray(r[k]) for k in r.dtype.names}
        tot += float(d.get("cpu_dynamic", np.array([[0.]])).ravel()[0]) + float(d.get("cpu_static", np.array([[0.]])).ravel()[0])
        n += 1
    return tot, n
print("%-4s %-22s %-22s" % ("snap","配对65k raw/csv","直接768k raw/csv"))
tot65=[]; tot768=[]
for j in range(1,7):
    c65, n65 = cpus(j, "paired_%d_*.mat")
    c768, n768 = cpus(j, "reference_%d_*.mat")
    csv65 = float([r for r in W if int(r["snapshot"])==j and r["method"]=="配对65k" and r["region"]=="全窗"][0]["cpu_s"])
    csv768 = float([r for r in W if int(r["snapshot"])==j and r["method"]=="直接768k" and r["region"]=="全窗"][0]["cpu_s"])
    tot65.append(c65); tot768.append(c768)
    print("%-4d %-10.4f / %-10.4f (n=%d) %-10.3f / %-10.3f (n=%d)" % (j, c65, csv65, n65, c768, csv768, n768))
print("mean 65k raw=%.3f csv=%.3f ; mean 768k raw=%.3f csv=%.3f" % (
    np.mean(tot65), np.mean([float(r['cpu_s']) for r in W if r['method']=='配对65k' and r['region']=='全窗']),
    np.mean(tot768), np.mean([float(r['cpu_s']) for r in W if r['method']=='直接768k' and r['region']=='全窗'])))

# aperture reproducibility across seeds
SC = {(r["seed"], r["case"], r["aperture"]): float(r["mean_W"]) for r in csv.DictReader(open(os.path.join(R,"三工况闪烁与质心.csv"), newline="", encoding="utf-8-sig"))}
print("\n-- R3/R055 aperture reproducibility (map sum r<=r_ap) --")
print("%-8s %-4s %-6s %14s %14s %9s %14s %14s %9s" % ("seed","case","ap","calc","csv","rel%","calcR055","csvR055","rel%"))
for s in [638000, 638001, 638002]:
    d = sio.loadmat(os.path.join(R,"序列%d_绝对像素功率.mat"%s), variable_names=["ballistic","joint_dynamic","static_scatter_for_maps","ballistic_no_turbulence","x_m"])
    x = np.asarray(d["x_m"]).ravel(); Xg,Yg = np.meshgrid(x,x,indexing="xy"); Rg = np.hypot(Xg,Yg)
    m3 = Rg<=3e-3; m55 = Rg<=0.55e-3
    st = d["static_scatter_for_maps"]
    maps = {"A": (d["ballistic_no_turbulence"]+st)[None], "B": d["ballistic"]+st[None], "C": d["joint_dynamic"]}
    for case in ["A","B","C"]:
        mm = maps[case]
        v3 = float(np.mean([k[m3].sum() for k in mm])); v55 = float(np.mean([k[m55].sum() for k in mm]))
        c3 = SC[(str(s),case,"R3_W")]; c55 = SC[(str(s),case,"R055_W")]
        print("%-8s %-4s %-6s %14.8g %14.8g %9.4f %14.8g %14.8g %9.4f" % (
            s, case, "R3", v3, c3, (v3-c3)/c3*100, v55, c55, (v55-c55)/c55*100))

# scatter_R3_RSE attempt from joint_SE_W
d = sio.loadmat(os.path.join(R,"序列638000_绝对像素功率.mat"), variable_names=["joint_dynamic","joint_SE_W","dynamic_scatter","x_m"])
x = np.asarray(d["x_m"]).ravel(); Xg,Yg = np.meshgrid(x,x,indexing="xy"); Rg=np.hypot(Xg,Yg); m3=Rg<=3e-3
jr = {int(r["frame"]): r for r in csv.DictReader(open(os.path.join(R,"逐帧验收与MC组数.csv"), newline="", encoding="utf-8-sig")) if r["seed"]=="638000"}
print("\n-- scatter_R3_RSE / joint_R3_RSE reconstruct attempts (seed 638000) --")
print("%-5s %12s %12s %12s %12s %12s" % ("fr","scat_csv","se_rms/dyn","jointR3_csv","se_rms/joint","sqrt(se^2)/jd"))
for k in range(6):
    img = d["joint_dynamic"][k]; se = d["joint_SE_W"][k]; dyn = d["dynamic_scatter"][k]
    P = img[m3].sum(); S = np.sqrt((se[m3]**2).sum())
    r = jr[k+1]
    print("%-5d %12.6f %12.6f %12.6f %12.6f %12.6f" % (k+1, float(r["scatter_R3_RSE_pct"]),
        S/float(dyn[m3].sum())*100, float(r["joint_R3_RSE_pct"]), S/P*100, S/float(img.sum())*100))
