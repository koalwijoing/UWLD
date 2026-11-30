"""Paired seed-wise evaluation from the MATLAB camera and link outputs."""
import csv
from collections import defaultdict
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

P = Path(__file__).resolve().parent / "结果"
CORRECTIONS = ["边缘中位数", "边缘稳健平面", "稳健平面加局部开运算"]
METHODS = ["最大位置", "灰度加权", "阈值质心", "二维椭圆高斯"]


def read(file):
    with (P / file).open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def write(file, rows):
    with (P / file).open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def value(rows, k):
    return np.array([float(a[k]) for a in rows])


def calc(data):
    e = value(data, "error_um")
    good = np.isfinite(e)
    pct = lambda c: 100 * value(data, c).mean()
    return dict(samples=len(data), finite=int(good.sum()), rmse_um=np.sqrt(np.mean(e[good]**2)) if any(good) else np.nan,
                q95_um=np.quantile(e[good], .95) if any(good) else np.nan, one_pixel_pct=pct("one_pixel"),
                out_of_roi_pct=100*sum(x["in_roi"]=="0" and x["finite"]=="1" for x in data)/len(data),
                saturation_percent=pct("saturation_fraction"))


def summarize():
    raw=read("相机定位逐帧.csv")
    assert len(raw)==98496
    unique={(d["camera_id"],d["correction"],d["method"]) for d in raw}
    assert len(unique)==len(raw)
    groups=defaultdict(list)
    paired=defaultdict(dict)
    for r in raw:
        subset="开发" if r["wave_seed"]=="638000" else "评价"
        key=tuple(r[x] for x in ("grid","power_mw","exposure_s","background_level","method","correction"))
        groups[(subset,r["wave_seed"],*key)].append(r)
        groups[(subset,"合计",*key)].append(r)
        if r["method"]=="2":
            paired[(subset,r["wave_seed"],*key[:4])][int(r["correction"]),int(r["camera_id"])]=r
    report=[]
    for (s,seed,g,p,ex,b,m,c),d in groups.items():
        report.append(dict(split=s,seed=seed,grid=g,power_mw=p,exposure_s=ex,background_level=b,
                           method=METHODS[int(m)-1], correction=CORRECTIONS[int(c)-1],**calc(d)))
    write("相机定位分组统计.csv", report)
    comp=[]
    for (s,seed,g,p,ex,b),d in paired.items():
        ids=sorted(i for c,i in d if c==1)
        baseline=[d[1,i] for i in ids]
        for c in (2,3):
            compare=[d[c,i] for i in ids]
            a,b1=value(baseline,"error_um"),value(compare,"error_um")
            common=np.isfinite(a)&np.isfinite(b1)
            ratio=np.mean(b1[common]**2)/np.mean(a[common]**2) if common.any() else np.nan
            delta=100*(value(compare,"one_pixel")-value(baseline,"one_pixel")).mean()
            comp.append(dict(split=s,seed=seed,grid=g,power_mw=p,exposure_s=ex,background_level=b,
                             correction=CORRECTIONS[c-1],n=len(ids),common_finite=int(common.sum()),
                             mse_ratio=ratio,one_pixel_delta_pp=delta,
                             baseline_rmse_um=calc(baseline)["rmse_um"],test_rmse_um=calc(compare)["rmse_um"],
                             weak_guard=bool(delta>=-2) if b=="1" else "",
                             mid_guard=bool(ratio<1 and delta>0) if b=="2" else ""))
    write("灰度质心逐种子配对比较.csv",comp)
    return report


def figures(cam):
    plt.rcParams.update({"font.family":["Microsoft YaHei","DejaVu Sans"],"axes.unicode_minus":False,
                         "axes.spines.top":False,"axes.spines.right":False})
    fig, axes=plt.subplots(1,2,figsize=(11,4.5),sharey=True,layout="constrained")
    colors=["#345e7d","#348470","#a35b46"]
    focus=[r for r in cam if r["split"]=="评价" and r["seed"]=="合计" and r["grid"]=="1"
            and r["exposure_s"]=="0.004" and r["method"]=="灰度加权"]
    for power,ax in zip(["1","5"],axes):
        for j,(c,col) in enumerate(zip(CORRECTIONS,colors)):
            rows=sorted([r for r in focus if r["power_mw"]==power and r["correction"]==c],
                        key=lambda r:r["background_level"])
            ax.bar(np.arange(3)+.25*(j-1),value(rows,"rmse_um"),width=.23,color=col,label=c)
        ax.set(title=f"{power} mW · 4 ms · 评价种子",ylabel="径向 RMSE (μm)",xticks=range(3),
               xticklabels=["弱背景","中背景","强背景"],yscale="log")
    axes[0].legend(frameon=False)
    fig.suptitle("同一批 ADC 图的灰度质心背景抑制对照",fontweight="bold",fontsize=15)
    fig.savefig(P/"相机背景抑制对照.png",dpi=185)
    plt.close(fig)
    if not (P/"5m慢衰落OOK逐帧.csv").is_file():
        return
    data=read("5m慢衰落OOK逐帧.csv")
    arrivals=read("5m散射到达光程权重.csv")
    fig,axes=plt.subplots(1,2,figsize=(11,4.6),layout="constrained")
    for radius,label,style in ((.003,"3 mm","-"),(.00055,"0.55 mm","--")):
        for seed,color in zip(("638000","638001","638002"),colors):
            q=[r for r in data if np.isclose(float(r["radius_m"]),radius) and r["seed"]==seed]
            axes[0].plot(value(q,"time_s"),value(q,"conditional_ber"),color=color,ls=style,label=f"{seed} · {label}")
        q=[r for r in arrivals if np.isclose(float(r["radius_m"]),radius)]
        t=value(q,"excess_delay_s")*1e12
        w=value(q,"power_w")
        i=np.argsort(t)
        axes[1].step(t[i],np.cumsum(w[i])/w.sum(),where="post",label=label)
    axes[0].set(title="100 帧功率回放 · 已知增益中点",xlabel="信道时间 (s)",ylabel="条件 BER",yscale="log")
    axes[0].legend(frameon=False,ncol=2,fontsize=8)
    axes[1].set(title="居中静态光路 · 散射超时延能量",xlabel="超时延 (ps)",ylabel="散射功率累积比例",xscale="symlog",xlim=(0,None))
    axes[1].legend(frameon=False)
    fig.savefig(P/"5m接收链与散射时延.png",dpi=185)
    plt.close(fig)


if __name__=="__main__":
    figures(summarize())


