from pathlib import Path
import csv
import numpy as np
from scipy.stats import t
from scipy.io import loadmat
d = Path(__file__).resolve().parent
def columns(name):
    with (d / name).open(encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    return {k: np.array([float(row[k]) for row in rows]) for k in rows[0]}
h = columns("百米逐帧.csv")
m = columns("十米配对.csv")
for r in [3,.55]:
    for k in ["fixed_W","shifted_W","curved_W","C_minus_B_W","C_minus_Bp_W"]:
        v = 1e9*m[k][m["radius_mm"]==r]
        print(r,k, v.mean(), t.ppf(.975,len(v)-1)*v.std(ddof=1)/np.sqrt(len(v)))
print("shift", loadmat(d/"十米快照.mat",variable_names=["shift"])["shift"])
for k in ["fixed_MC_disk_W","fixed_map_disk_W","ballistic_W","fixed_production_W","shifted_production_W","shift_m","retained","joint_centroid_change_m"]:
    v=h[k]
    print(k,v.mean(),v.min(),v.max())
for v in [100*h["motion_fraction_of_total"],100*(h["shifted_production_W"]/h["fixed_production_W"]-1)]:
    print("difference mean peak",v.mean(),np.max(np.abs(v)))
for k,v in h.items():
    if k.endswith("_px"):
        print(k,np.sqrt(np.nanmean(v**2)),np.isfinite(v).sum())
