"""Render the formal-budget control comparison and the optical application figures."""
from u4_analysis import ROOT
from scipy.io import loadmat
import csv
import numpy as np
import matplotlib
matplotlib.use("Agg")
from matplotlib import pyplot as plt
from matplotlib.colors import LogNorm

plt.rcParams.update({"font.sans-serif":["Microsoft YaHei","SimHei"],"axes.unicode_minus":False})
def read(path):
    return list(csv.DictReader((ROOT/path).open(encoding="utf-8-sig")))

sp=read("正式配对/正式预算差分空间精度.csv")
pw=read("正式配对/正式预算差分圆孔功率.csv")
f,a=plt.subplots(1,2,figsize=(9.5,4.5),layout="constrained")
grid=[96,144,288]
for j,(key,name) in enumerate([("direct_RSE_pct","直接动态"),("cv_RSE_pct","静态基底＋配对差分")]):
    vals=[float(next(r[key] for r in sp if r["region"]=="whole" and int(r["grid"])==n and r["N_per_seed"]=="768000")) for n in grid]
    a[0].bar(np.arange(3)+(j-.5)*.35,vals,.35,label=name)
a[0].set(xticks=range(3),xticklabels=[f"{n}²" for n in grid],ylabel="全图 L2 相对标准误（%）",
         title="每个种子 768,000 父包")
for j,(key,name) in enumerate([("direct_RSE_pct","直接动态"),("cv_RSE_pct","静态基底＋配对差分")]):
    vals=[float(next(r[key] for r in pw if r["region"]=="R3mm" and int(r["N_per_seed"])==n)) for n in [256000,768000]]
    a[1].bar(np.arange(2)+(j-.5)*.35,vals,.35,label=name)
a[1].set(xticks=range(2),xticklabels=["256,000","768,000"],ylabel="3 mm 功率相对标准误（%）",
         title="同一批动态父包的圆孔功率")
for ax in a: ax.grid(axis="y",alpha=.25); ax.legend()
f.savefig(ROOT/"正式配对"/"正式预算控制变量对照.png",dpi=160)

data=loadmat(ROOT/"联合精度"/"绝对功率的三个分量.mat",simplify_cells=True)
p=[data["B"],data["S"].mean(0),data["Joint"].mean(0)]
label=["弹道光强","散射光强","联合光强"]
f,a=plt.subplots(1,3,figsize=(11.4,4.1),layout="constrained")
pa=(.024/288)**2
for ax,w,title in zip(a,p,label):
    im=ax.imshow(np.ma.masked_less_equal(w/pa,0),extent=[-12,12,-12,12],origin="lower",
                 interpolation="none",norm=LogNorm(vmin=1e-3,vmax=80),cmap="viridis")
    ax.set(title=title,xlabel="x (mm)",ylabel="y (mm)")
f.colorbar(im,ax=a,label="光强 (W/m²)，共享对数色标",shrink=.8)
f.savefig(ROOT/"联合精度"/"弹道散射及联合分量图.png",dpi=160)

