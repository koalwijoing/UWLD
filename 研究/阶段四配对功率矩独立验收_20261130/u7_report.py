"""Record and plot the 100-frame check after all original and supplementary frames arrive."""
import csv

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

from u7_evaluate import ROOT, OUT


def csv_rows(name):
    with (OUT/name).open(encoding="utf-8-sig",newline="") as f:
        return list(csv.DictReader(f))


def col(rows,key):
    return np.array([float(r[key]) for r in rows])


def report():
    d=csv_rows("逐帧验收与MC组数.csv")
    assert len(d)==300
    assert all(r["near_gate"]=="False" for r in d)
    groups=csv_rows("三工况闪烁与质心.csv")
    tc=csv_rows("动态散射25及50fps对照.csv")
    assert len(tc)==4 and (OUT/"50fps共享时刻核验.json").is_file()
    totals=[
        ("3 mm 散射功率 RSE","scatter_R3_RSE_pct",5,"%"),
        ("联合全图 L2 标准误","joint_L2_pct",5,"%"),
        ("质心 x 向标准误","cx_SE_px",.1," px"),
        ("质心 y 向标准误","cy_SE_px",.1," px"),
        ("全窗宽度 x 向 RSE","width_x_RSE_pct",2,"%"),
        ("全窗宽度 y 向 RSE","width_y_RSE_pct",2,"%"),
        ("联合功率 3 mm RSE","joint_R3_RSE_pct",1,"%"),
        ("联合功率 0.55 mm RSE","joint_R055_RSE_pct",1,"%")]
    quality=[]
    for label,key,limit,unit in totals:
        val=col(d,key)
        quality.append(f"| {label} | {val.max():.5g}{unit} | {limit:g}{unit} | {(val<=limit).sum()}/300 |")
    n6=sum(int(r["mc_groups"])==6 for r in d)
    passed=sum(r["pass_all"]=="True" for r in d)
    fails=[f"{r['seed']} 第 {r['frame']} 帧" for r in d if r["pass_all"]!="True"]
    s=[r for r in groups if r["case"]=="C"]
    summary=[]
    aperture_mm={"R3_W":"3","R055_W":"0.55"}
    for r in s:
        summary.append(f"| {r['seed']} | {aperture_mm[r['aperture']]} | {float(r['mean_W'])*1e6:.4f} | "
                       f"{float(r['scintillation']):.5g} | {float(r['centroid_jitter_RMS_m'])*1e3:.3f} |")
    temporal=[]
    for r in tc:
        temporal.append(f"| {float(r['t_s']):.2f} | {float(r['R3_delta_nW']):+.3f} ± {float(r['R3_SE_nW']):.3f} | "
                        f"{float(r['R055_delta_nW']):+.3f} ± {float(r['R055_SE_nW']):.3f} | "
                        f"{float(r['dynamic_scatter_L2_relative_pct']):.2f}% | "
                        f"{float(r['dynamic_scatter_difference_L2_SE_pct']):.2f}% |")
    detail="所有帧通过本轮五类精度要求。" if not fails else (
        "最终仍有超过阈值的帧。逐帧结果保留实际样本数、精度和状态。"
        + "其中前几项为 " + "、".join(fails[:10]) + "。")
    text=f"""# 100 帧连续动态联合光场 · 阶段四扩展

配对功率矩方法先通过独立快照验收，再按本目录冻结协议扩展。沿用 MATLAB R2025a 的 5 m、532 nm、1 mW、160 层、288×288、25 fps 物理设置和原三个波动种子。每种子有 100 帧，从 0 到 3.96 s。共复用了 60 份首段帧，新计算 240 份连续帧。{n6} 帧按预设的近阈值规则另加 3 个独立 MC 组，每组 16,384 个父包。

**联合验收通过 {passed}/300 帧。** {detail}

| 指标 | 最大相对标准误或标准误 | 预设阈值 | 达标帧 |
| --- | ---: | ---: | ---: |
{chr(10).join(quality)}

A 是无湍流与静态散射，B 是动态弹道与静态散射，C 是同源动态弹道与直接动态散射。C 的宽度用全窗配对功率矩。为缩短计算时间，部分帧由并行 MATLAB 进程执行，跳过未安排的波动帧，直接用相同冻结流系数计算指定时刻。研究版选择帧实现已与原波动函数逐位核对相位、弹道图和时刻。二维图保持直接像素功率估计；存档中用同坐标的确定性弹道与散射图可重建每帧。静态空间图使用原阶段四的参考图。双孔径和宽度采用两组静态基底矩与原生孔径统计估计，分别保留统计精度和绝对尺度。

## 接收功率、闪烁和质心

| 波动种子 | C 孔径半径（mm） | 平均接收功率（μW） | 闪烁指数 | 质心漂移 RMS（mm） |
| --- | --- | ---: | ---: | ---: |
{chr(10).join(summary)}

同一个静态参考在各帧和种子间共享。C−B 用相同参考后，静态参考误差相消。动态配对功率的跨帧 MC 协方差根据复用的父历史估计；有补采的时刻采用实际参加组数归一化。跨帧方差去除序列均值后才估计 MC 的方差份额。100 帧只描述一个连续湍流实现，同一序列不作为 100 个独立湍流样本。

## 动态散射的 25/50 fps 检查

波动种子 638000 的 0.80 s 共享时刻已检查，同相位的弹道和三组散射结果一致。下表为同一冻结流在真正的 50 fps 中间帧与两侧 25 fps 帧线性插值的差。区域功率用同父历史的配对差估计，± 表示一个 MC 标准误。

| 时间（s） | 3 mm 功率差（nW） | 0.55 mm 功率差（nW） | 直接散射全图 L2 差 | 配对差的 L2 标准误 |
| --- | ---: | ---: | ---: | ---: |
{chr(10).join(temporal)}

图像局部差和相对误差主要用于诊断像素跨界和采样噪声，时间分辨率结论仅限这组 5 m 冻结流、给定散射估计器和所检时刻。宽度、功率及相机定位的数值验收仍受折射率代理场和未标定成像模型的物理边界约束。

- [冻结协议](冻结协议.json)、[逐帧验收](结果/逐帧验收与MC组数.csv)、[时序和精度摘要](结果/100帧动态联合摘要.png)。
- [功率与闪烁](结果/三工况闪烁与质心.csv)、[动态散射时间对照](结果/动态散射25及50fps对照.csv)、[跨帧功率方差](结果/跨帧协方差与散射差.csv)。
- [638000 绝对像素功率 MAT](结果/序列638000_绝对像素功率.mat)、[638001 绝对像素功率 MAT](结果/序列638001_绝对像素功率.mat)、[638002 绝对像素功率 MAT](结果/序列638002_绝对像素功率.mat)。
"""
    (ROOT/"100帧连续动态联合光场验收.md").write_text(text,encoding="utf-8")
    plt.rcParams.update({"font.family":["Microsoft YaHei","DejaVu Sans"],"axes.unicode_minus":False,
                         "axes.spines.top":False,"axes.spines.right":False})
    fig,axs=plt.subplots(2,2,figsize=(12,7.8),layout="constrained")
    for seed,color in zip(("638000","638001","638002"),("#235f90","#20766a","#a85740")):
        k=[r for r in d if r["seed"]==seed]
        f=csv_rows(f"序列{seed}_ABC功率与形态.csv")
        c=[r for r in f if r["case"]=="C"]
        b=[r for r in f if r["case"]=="B"]
        t=col(c,"t_s")
        axs[0,0].plot(t,col(c,"R055_W")*1e6,color=color,label=seed)
        axs[0,1].plot(t,(col(c,"R3_W")-col(b,"R3_W"))*1e9,color=color)
        axs[1,0].plot(t,col(c,"full_wy_m")*1e3,color=color)
        axs[1,1].plot(t,np.maximum(col(k,"width_y_RSE_pct"),col(k,"width_x_RSE_pct")),color=color)
    labels=(("C 工况 · 0.55 mm 孔径","接收功率 (μW)"),
            ("3 mm 孔径 · 动态与静态散射差 C−B","功率差 (nW)"),
            ("C 工况 · 全窗 y 向宽度","二阶矩半径 (mm)"),
            ("全窗宽度 · 两轴较大的 RSE","相对标准误 (%)"))
    for a,(title,y) in zip(axs.flat,labels):
        a.set(title=title,ylabel=y,xlabel="信道时间 (s)")
    axs[0,0].legend(frameon=False,ncol=3)
    axs[0,1].axhline(0,ls="--",color="#6f7b80",lw=1)
    axs[1,1].axhline(2,ls="--",color="#6f7b80",lw=1)
    fig.suptitle("5 m 三效应动态联合光场 · 100 帧 · 3 个波动种子",fontsize=16,fontweight="bold")
    fig.savefig(OUT/"100帧动态联合摘要.png",dpi=175)
    plt.close(fig)


if __name__=="__main__":
    report()


