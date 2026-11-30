"""Select one early-connection strategy with independent pilot seeds."""
from pathlib import Path
import json
import csv
import numpy as np
from scipy.io import loadmat

root=Path(__file__).resolve().parent/"等CPU"
rows=[]
coord=(np.arange(288)-144+.5)*.024/288
outer=np.maximum(np.abs(coord[:,None]),np.abs(coord[None,:]))>.008
for m in range(3):
    files=sorted(root.glob(f"scout_{m}_*.mat"))
    assert len(files)==2
    a=[loadmat(f,simplify_cells=True)["data"] for f in files]
    map_set=np.stack([x["r"]["map_w"] for x in a])
    mean=map_set.mean(0)
    se=map_set.std(0,ddof=1)/np.sqrt(len(a))
    whole=np.linalg.norm(se)/np.linalg.norm(mean)
    peripheral=np.linalg.norm(se[outer])/np.linalg.norm(mean[outer])
    cpu=sum(x["CPU_s"] for x in a)
    rows.append(dict(method=m,whole_l2_pct=100*whole,outer_l2_pct=100*peripheral,
                     sum_cpu_s=cpu,outer_efficiency=1/(peripheral**2*cpu)))
selected=max(rows[1:],key=lambda z:z["outer_efficiency"])
plan=dict(selected=selected["method"],N_baseline=32768,
          N_candidate=max(1024,round(32768*rows[0]["sum_cpu_s"]/selected["sum_cpu_s"]/512)*512),
          seeds=[655601,655602,655603],cpu_target_per_family_s=rows[0]["sum_cpu_s"]*2,
          cpu_mismatch_tolerance_pct=20,score="balanced variance per actual CPU at three fresh seeds")
f=root/"确认协议.json"
assert not f.exists(),"Confirmation protocol is frozen"
f.write_text(json.dumps(plan,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
with (root/"筛选结果.csv").open("w",encoding="utf-8-sig",newline="") as out:
    w=csv.DictWriter(out,fieldnames=rows[0]); w.writeheader(); w.writerows(rows)
print(plan, rows)

