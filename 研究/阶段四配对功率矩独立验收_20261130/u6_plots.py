"""Render study figures and camera localization summaries from the saved arrays."""
from collections import defaultdict
from matplotlib.ticker import NullFormatter
import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

from u6_analysis import OUT, RAW, csv_to, mat

plt.rcParams.update({"font.family":["Microsoft YaHei","DejaVu Sans"],
                     "axes.unicode_minus":False,"axes.spines.top":False,"axes.spines.right":False})
COLORS=("#2c698d","#3a8572","#975a3e")


def rows(name):
    with (OUT/name).open(encoding="utf-8-sig",newline="") as source:
        return list(csv.DictReader(source))


def values(selected,key):
    return np.array([float(row[key]) for row in selected])


def cell(group):
    err=values(group,"error_um")
    valid=err[np.isfinite(err)]
    roi=values(group,'in_roi')>0
    inside=err[roi & np.isfinite(err)]
    return dict(total=len(group),valid=len(valid),within_roi=len(inside),
                outside_roi=len(valid)-len(inside),
                in_roi_rmse_um=np.sqrt(np.mean(inside**2)) if len(inside) else np.nan,
                rmse_um=np.sqrt(np.mean(valid**2)) if len(valid) else np.nan,
                median_um=np.median(valid) if len(valid) else np.nan,
                q95_um=np.quantile(valid,.95) if len(valid) else np.nan,
                pass_pct=100*values(group,"success_one_camera_pixel").mean(),
                median_peak_snr=np.median(values(group,"peak_snr")),
                median_saturation_fraction=np.median(values(group,"saturation_fraction")))


def camera():
    find=OUT/"相机定位逐项.csv"
    if not find.is_file():
        return
    data=rows(find.name)
    assert len(data)==32832
    groups=defaultdict(list)
    for row in data:
        key=tuple(row[k] for k in ("grid","magnification","power_mw","exposure_s","background_level","method_name"))
        groups[key].append(row)
    summary=[]
    for key,g in groups.items():
        assert len(g)==228
        summary.append(dict(zip(("grid","magnification","power_mw","exposure_s","background_level","method"),key),
                            **cell(g)))
    csv_to("相机定位统计.csv",summary)
    geom=[]
    for label,field in (("漂移","truth_offset_mm"),("形态","shape_ecc")):
        cond=[r for r in data if r["grid"]=="1" and r["exposure_s"]=="0.004"
              and r["background_level"]=="2"]
        low,high=np.quantile(values(cond,field),[1/3,2/3])
        strata=defaultdict(list)
        for row in cond:
            regime=int(np.searchsorted([low,high],float(row[field]),side="right"))+1
            strata[row["power_mw"],row["method_name"],regime].append(row)
        for (mw,method,rank),g in strata.items():
            geom.append(dict(kind=label,metric=field,q33=low,q67=high,rank=rank,
                             power_mw=mw,method=method,**cell(g)))
    csv_to("漂移和畸变分组定位统计.csv",geom)
    snr_group=defaultdict(list)
    for row in data:
        Q=float(row["peak_snr"])
        k=int(np.searchsorted([5,10,20,40,80],Q,side="right"))
        snr_group[row["grid"],row["method_name"],k].append(row)
    snrs=(0,5,10,20,40,80,np.inf)
    csv_to("相机峰值SNR分组.csv",[dict(grid=g,method=m,snr_lower=snrs[k],snr_upper=snrs[k+1],**cell(v))
                               for (g,m,k),v in snr_group.items()])
    fig,axs=plt.subplots(2,2,figsize=(11,7.6),layout="constrained")
    for j,method in enumerate(("灰度加权","二维椭圆高斯")):
        for k,power in enumerate(("1","5")):
            ax=axs[j,k]
            for bg,color in zip(("1","2","3"),COLORS):
                match=sorted((r for r in summary if r["grid"]=="1" and r["power_mw"]==power
                              and r["method"]==method and r["background_level"]==bg),
                             key=lambda r:float(r["exposure_s"]))
                t=values(match,"exposure_s")*1000
                error=values(match,"rmse_um")
                ax.plot(t,error,color=color,marker="o",label=("弱背景","中背景","强背景")[int(bg)-1])
            ax.axhline(83.333,color="#817d76",ls="--",lw=1,label="相机 1 像元")
            ax.set(xscale="log",yscale="log",ylim=(5,50000),title=f"{method} · {power} mW",xlabel="曝光时间 (ms)",
                   ylabel="径向 RMSE (μm)",xticks=[.5,4,20])
            ax.set_xticklabels(["0.5","4","20"])
    axs[0,0].legend(frameon=False,ncol=2)
    fig.suptitle("模拟相机定位 · 5 μm 像元与 0.06 倍放大倍率",fontsize=15,fontweight="bold")
    fig.savefig(OUT/"曝光和背景对定位的影响.png",dpi=180)
    plt.close(fig)
    bag=mat(RAW/"camera_grid1.mat")
    meta=bag["meta"]
    raw=bag["raw"]
    cameras=[]
    for bg in (1,2,3):
        for power in (1,5):
            k=np.flatnonzero((meta[:,1]==638001)&(meta[:,2]==10)&(meta[:,4]==power)&
                             (meta[:,5]==.020)&(meta[:,6]==bg)&(meta[:,7]==1))[0]
            cameras.append((raw[:,:,k],meta[k],bg,power))
    fig,axs=plt.subplots(3,2,figsize=(8,9),layout="constrained")
    for ax,(image,info,bg,power) in zip(axs.flat,cameras):
        im=ax.imshow(image,origin="lower",cmap="viridis",vmin=0,vmax=4095,
                     extent=(-3,3,-3,3),interpolation="nearest")
        ax.scatter(*info[8:10]*1e3,marker="+",color="white",s=32)
        ax.set(title=f"{power} mW · {('弱','中','强')[bg-1]}背景 · 饱和 {info[11]:.1%}",
               xlabel="接收面 x (mm)",ylabel="接收面 y (mm)",xticks=[-3,0,3],yticks=[-3,0,3])
    fig.colorbar(im,ax=axs,label="12 bit 数码值")
    fig.suptitle("模拟相机样例 · 20 ms 曝光 · 白十字为参考位置",fontsize=15,fontweight="bold")
    fig.savefig(OUT/"模拟相机帧示例.png",dpi=175)
    plt.close(fig)
    print("Camera images and summaries verified:",len(data),len(summary))


def width():
    raw=rows("宽度估计与独立参考.csv")
    data=[r for r in raw if r["region"]=="全窗"]
    if any(sum(r["method"]==m for r in data)!=12 for m in ("配对65k","直接768k")):
        return
    fig,axs=plt.subplots(1,2,figsize=(12,5.6),layout="constrained")
    order=("直接16k","配对16k","配对65k","直接256k","直接768k")
    for method,delta,col in zip(order,(-.3,-.15,0,.15,.3),("#965536","#c88b41","#346783","#53a181","#707c8d")):
        sel=[r for r in data if r["method"]==method]
        i=np.arange(len(sel))+1
        axs[0].scatter(i+delta,values(sel,"rse_pct"),label=method,color=col,s=22)
        axs[1].scatter(values(sel,"cpu_s"),values(sel,"rse_pct"),color=col,label=method,s=22,alpha=.85)
    for ax in axs:
        ax.axhline(2,color="#647284",ls="--",lw=1)
        ax.set_ylabel("全窗宽度 RSE (%)")
    axs[0].set(xlabel="快照与方向",xticks=range(1,13),
               xticklabels=[f"{j}{axis}" for j in range(1,7) for axis in "xy"])
    axs[1].set(xscale="log",xlabel="全部 MC 组 CPU 时间 (s)")
    axs[0].legend(frameon=False,ncol=2)
    fig.suptitle("独立快照 · 全窗宽度精度及计算成本",fontsize=15,fontweight="bold")
    fig.savefig(OUT/"宽度精度与CPU效率.png",dpi=180)
    plt.close(fig)
    fig,ax=plt.subplots(figsize=(9,5),layout="constrained")
    for method,dy,color in zip(("直接16k","配对16k","配对65k"),(-.18,0,.18),COLORS):
        subset=[r for r in data if r["method"]==method]
        delta=values(subset,"delta_pct")
        y=np.arange(1,13)+dy
        ax.errorbar(delta,y,xerr=[delta-values(subset,"lo95_pct"),values(subset,"hi95_pct")-delta],
                    fmt="o",ms=3,color=color,capsize=2,label=method)
    ax.axvspan(-2,2,color="#dcece7",zorder=-10)
    ax.axvline(0,lw=.8,color="#71808c")
    ax.set(yticks=range(1,13),yticklabels=[f"快照 {j} · {axis}" for j in range(1,7) for axis in "xy"],
           xlabel="相对于独立 768k 参考的宽度差 (%)")
    ax.invert_yaxis()
    ax.legend(frameon=False,ncol=3,loc="upper left",bbox_to_anchor=(0,-.13))
    fig.suptitle("全窗宽度等效性 · 95% 区间与 ±2% 容差",fontsize=15,fontweight="bold")
    fig.savefig(OUT/"独立参考宽度等效区间.png",dpi=180)
    plt.close(fig)


if __name__=="__main__":
    camera()
    width()



