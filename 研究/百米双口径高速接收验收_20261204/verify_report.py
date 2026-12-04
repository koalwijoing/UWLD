from pathlib import Path
import csv
import math
import numpy as np
from scipy.io import loadmat
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

here = Path(__file__).resolve().parent
def read(path):
    with path.open(encoding="utf-8-sig",newline="") as f:
        return list(csv.DictReader(f))
def write(path, rows):
    with path.open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
def join(stem,key):
    records={}
    for p in [here/(stem+".csv"),here/(stem+"_低功率.csv")]:
        if not p.exists(): continue
        for row in read(p):
            k=tuple(row[v] for v in key)
            if k in records: assert records[k]==row
            records[k]=row
    return list(records.values())

key=["case_id","radius_mm","method"]
frames=join("回放逐帧",key+["display_frame"])
data=join("全工况汇总",key)
fec=read(here/"弱帧LDPC译码.csv")
assert len(data)==36 and len(fec)==72
for r in data:
    subset=[v for v in frames if all(v[k]==r[k] for k in key) and v["covered_ready"]=="1"]
    assert len(subset)==int(r["frames"])
    assert sum(int(v["tested_bits"]) for v in subset)==int(r["bits"])
    assert sum(int(v["errors"]) for v in subset)==int(r["errors"])
    assert sum(float(v["ber"])>0.003 for v in subset)==int(r["frames_above_target"])
    assert float(r["raw_peak_V"])*10**(-float(r["atten_dB"])/10)<=4+1e-8
    if r["method"] in ["fixed","protected"]:
        assert math.isclose(min(float(v["aperture_W"]) for v in subset),float(r["min_W"]),rel_tol=1e-10)
for dist in [100,101]:
    ref=read(here.parent/"阶段指标预演_20261203"/f"{dist}m_dynamic_tracking_summary.csv")
    for old in ref:
        new=next(v for v in data if v["case_id"]==f"{dist}m" and v["radius_mm"]=="50" and v["method"]==old["method"])
        assert math.isclose(float(new["min_W"]),float(old["min_on_w"]),rel_tol=1e-10)
for r in fec:
    assert int(r["coded_bits"])==4*64800 and int(r["info_bits"])==4*32400
    assert int(r["coded_errors"])<=int(r["coded_bits"]) and int(r["decoded_errors"])<=int(r["info_bits"])
stats=[]
for path in sorted(here.glob("ch_*.mat")):
    z=loadmat(path,variable_names=["mc","pix_scatter"])
    mc=z["mc"].ravel()
    stats.append(dict(channel=path.stem,seeds=len(mc),mc_disk_W=mc.mean(),mc_RSE=mc.std(ddof=1)/np.sqrt(len(mc))/mc.mean(),image_disk_W=z["pix_scatter"].item()))
write(here/"九组口径功率核验.csv",stats)
write(here/"高速回放汇总.csv",data)
write(here/"高速逐帧结果.csv",frames)
plt.rcParams["font.family"]="Microsoft YaHei"
fig,axes=plt.subplots(1,2,figsize=(9.6,3.5),layout="constrained",sharey=True)
for ax,rad in zip(axes,["25","50"]):
    for method,label,color in [("fixed","固定光轴","#243f69"),("protected","滤波保护跟踪","#008079")]:
        rows=[v for v in frames if v["case_id"]=="101low" and v["radius_mm"]==rad and v["method"]==method and v["covered_ready"]=="1"]
        ax.plot([float(v["time_s"]) for v in rows],[float(v["aperture_W"])*1e6 for v in rows],label=label,color=color)
    r=next(v for v in data if v["case_id"]=="101low" and v["radius_mm"]==rad)
    ax.axhline(float(r["target_W"])*1e6,color="#a24924",ls="--",label="BER 参考线对应功率")
    ax.set(title=f"接收半径 {rad} mm",xlabel="信道时间 (s)",ylim=(0,300))
    ax.grid(axis="y",alpha=.2)
axes[0].set_ylabel("开电平孔径功率 (µW)")
axes[0].legend(fontsize=8)
fig.suptitle("101 m · 450 nm · 发射峰值 50 mW · 101 Mb/s 未编码 OOK")
fig.savefig(here/"101米低功率回放.png",dpi=180)
print("Validated 36 operating groups, 72 coded tests, 8 historical 50 mm minimum powers and 9 static aperture checks.")
