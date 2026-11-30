"""Plot archived per-seed optical power maps with physical coordinates."""
import matplotlib
matplotlib.use("Agg")
from matplotlib import pyplot as plt
from matplotlib.colors import LogNorm
from matplotlib.patches import Rectangle
import numpy as np
from scipy.io import loadmat
from u3_review import ROOT


def main():
    d=loadmat(ROOT/"权重与分区"/"各预算原始种子图和标准误.mat")
    plt.rcParams.update({"font.sans-serif":["Microsoft YaHei","SimHei"],"axes.unicode_minus":False})
    cases=[("legacy_32768_g288","冻结估计器 · 32,768"),("region_all_32768_g288","全程分区 · 32,768"),
           ("legacy_768000_g288","冻结估计器 · 768,000")]
    assert all(key+"_mean" in d for key,_ in cases)
    area=(.024/288)**2
    fig,axes=plt.subplots(2,3,figsize=(12,7.2),layout="constrained")
    pictures=[]
    colors=plt.colormaps["viridis"].copy()
    colors.set_bad("#d4d8df")
    for j,(key,title) in enumerate(cases):
        for i,suffix in enumerate(("mean","se")):
            a=axes[i,j]
            matrix=d[key+"_"+suffix]/area
            im=a.imshow(np.ma.masked_less_equal(matrix,0),extent=(-12,12,-12,12),origin="lower",
                        norm=LogNorm(vmin=1e-5,vmax=20),interpolation="none",cmap=colors)
            pictures.append(im)
            for r in [3,8]:
                a.add_patch(Rectangle((-r,-r),2*r,2*r,fill=False,edgecolor="white",linestyle="--",linewidth=.8))
            a.set(xlabel="x (mm)",ylabel="y (mm)",title=f"{title} · {('均值','标准误')[i]}")
    fig.colorbar(pictures[0],ax=axes,shrink=.82,label="像素光强／标准误（W/m²，对数色标）")
    fig.supxlabel("灰色表示像素记录值为零。各图使用相同绝对色标。",fontsize=10)
    fig.savefig(ROOT/"权重与分区"/"原生像素光晕及标准误.png",dpi=160)


if __name__=="__main__":
    main()

