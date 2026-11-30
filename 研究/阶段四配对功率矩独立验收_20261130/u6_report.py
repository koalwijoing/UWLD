"""Build the Chinese acceptance record from final archived evidence."""
import csv
import json
import math

from u6_analysis import ROOT, OUT, RAW, mat


def read(name):
    with (OUT/name).open(encoding="utf-8-sig", newline="") as source:
        return list(csv.DictReader(source))


def build():
    verdict=json.loads((OUT/"验收判定.json").read_text(encoding="utf-8"))
    if not verdict["complete"]:
        raise RuntimeError("独立验证数据尚未齐全，不生成正式验收报告。")
    width=[r for r in read("宽度估计与独立参考.csv") if r["region"]=="全窗"]
    by={m:[r for r in width if r["method"]==m] for m in ("直接16k","配对16k","配对65k","直接256k","直接768k")}
    cam=read("相机定位统计.csv")
    assert sum(int(r["total"]) for r in cam)==32832
    cam_sel=[r for r in cam if r["grid"]=="1" and r["power_mw"] in ("1","5")
             and r["method"]=="灰度加权" and r["exposure_s"] in ("0.004","0.02")]
    geom=read("光学漂移与畸变覆盖.csv")
    historical=next(r for r in read("历史候选偏差分块区间.csv")
                    if r["cohort"]=="合并全程候选" and r["region"]=="3mm")
    audits=read("候选估计器贡献与ESS.csv")
    checks=read("候选估计器配对差.csv")
    assert len(audits)==162 and len(checks)==54
    separated=[r for r in checks if r["region"]=="3mm" and r["left"]=="末段旧提议" and r["right"]=="全程分区16步"]
    steps=[r for r in audits if r["region"]=="3mm" and r["variant"]=="全程分区32步"]
    width_names=list(by)
    coverage_min=min(float(r["centroid_offset_mm"]) for r in geom)
    coverage_max=max(float(r["centroid_offset_mm"]) for r in geom)
    aspect_min=min(float(r["ballistic_axis_ratio"]) for r in geom)
    aspect_max=max(float(r["ballistic_axis_ratio"]) for r in geom)
    fresh_cpu=sum(mat(f)["row"]["cpu_dynamic"] for f in RAW.glob("static_*.mat"))
    rates=[float(a["relative_variance_times_cpu"])/float(b["relative_variance_times_cpu"])
           for a,b in zip(by["直接16k"],by["配对65k"])]
    worst_jk=max(abs(float(r["jackknife_rse_pct"])-float(r["rse_pct"])) for r in width)
    max_bias=max(abs(float(r["jackknife_bias_pct"])) for r in by["配对65k"])
    step_diff=sum(8192-int(r["same_exit_count"]) for r in steps)
    max_landing=max(float(r["max_position_diff_um"]) for r in steps)
    method_table=[]
    for method in width_names:
        ss=by[method]
        rse=[float(r["rse_pct"]) for r in ss]
        cpu=sum(float(r["cpu_s"]) for r in ss)/2/6
        count=sum(r["pass_rse"]=="True" for r in ss)
        method_table.append(f"| {method} | {min(rse):.3f}%–{max(rse):.3f}% | {count}/12 | {cpu:.1f} s |")
    eq_table=[]
    fails=[]
    for r in by["配对65k"]:
        outcome="通过" if r["equivalent"]=="True" and r["pass_rse"]=="True" else "未通过"
        if outcome=="未通过": fails.append(f"{r['snapshot']}{r['axis']}")
        eq_table.append(f"| {r['snapshot']} {r['axis']} | {float(r['width_mm']):.4f} | "
                        f"{float(r['delta_pct']):+.3f}% | [{float(r['lo95_pct']):+.3f}%, {float(r['hi95_pct']):+.3f}%] | {outcome} |")
    cam_table=[]
    for r in sorted(cam_sel,key=lambda m:(float(m["exposure_s"]),int(m["background_level"]),int(m["power_mw"]))):
        cam_table.append(f"| {r['power_mw']} | {float(r['exposure_s'])*1000:g} | {r['background_level']} | "
                         f"{float(r['rmse_um']):.2f} | {float(r['pass_pct']):.1f}% | "
                         f"{float(r['median_saturation_fraction'])*100:.2f}% |")
    compare_table=[]
    for r in separated:
        compare_table.append(f"| {r['snapshot']} | {float(r['delta_w'])*1e9:+.2f} | "
                             f"[{float(r['lower_w'])*1e9:+.2f}, {float(r['upper_w'])*1e9:+.2f}] |")
    decision=("配对矩满足本轮独立快照的预设条件。" if verdict["passed"] else
              "配对矩的预设条件未全部满足。100 帧连续序列暂缓。")
    hold=("全部独立快照判据满足。100 帧的单独协议与实测状态见本文随附记录。" if verdict["passed"] else
          f"未满足等效或 RSE 的快照轴向为 {', '.join(fails)}。下一次研究应预先固定补充快照及参考精度，复查配对估计与直接估计之间的宽度均值差。")
    report=f"""# 2026AFC0611 阶段四补充验收 · 配对功率矩与相机定位

2026 年 11 月 30 日  
输运、波动传播和相机采样使用 MATLAB R2025a。计算以 5 m、532 nm、160 层、288×288、24 mm 窗口和 25 fps 的阶段四物理配置为基准。

## 验收摘要

{decision}

6 个新快照来自 3 个独立波动种子，每个种子选了两个预先固定的时刻。原生图上的弹道质心相对光轴偏移为 {coverage_min:.3f}–{coverage_max:.3f} mm，椭圆主轴比为 {aspect_min:.2f}–{aspect_max:.2f}。同一种子的两帧共享冻结流实现；Monte Carlo 统计针对每个条件独立计算。验证未修改生产 MATLAB 源码、GUI 或历史阈值。

## 全窗宽度与计算效率

低预算使用 6 个独立组，每组内保存 4 个 16,384 父包的积分块。独立高预算参考使用 2 组各 768,000 父包，每组由 24 个独立 32,000 父包块组成。256k 参考是 768k 的固定前缀。与配对候选的比较在独立种子间进行。表中直接估计沿用首程分层与末段混合角度估计，直接计算动态散射功率矩。配对矩统计保留 6×6 协方差，包括 3 组历史静态基底和 5 组新静态基底的不确定度。新增静态基底 CPU 耗时 {fresh_cpu:.1f} s，可在全部受测快照复用。

| 估计方法 | 全窗双轴 RSE 范围 | RSE ≤2% | 平均每快照 CPU |
| --- | ---: | ---: | ---: |
{chr(10).join(method_table)}

这里平均 CPU 对实际所有 MC 组求和再对六个快照平均。配对组耗时包括同父包的静态与动态追迹。静态基底的一次性成本单独记录。直接16k 与配对65k 的相对方差×CPU 比值范围为 {min(rates):.2f}–{max(rates):.2f}，大于 1 说明配对65k 在对应轴上更省总计算成本。

解析与数值梯度逐项对照通过。留一法与一阶方差传播所得 RSE 的最大差为 {worst_jk:.4f} 个百分点；配对65k 的宽度留一偏差估计最大绝对值为 {max_bias:.4f}%。三种检查使用相同的原始数据，判断均值的一致性仍基于独立高预算参考。

| 快照与轴 | 配对65k 宽度（mm） | 相对 768k 参考差 | 近似 95% 区间 | 预设判据 |
| --- | ---: | ---: | ---: | --- |
{chr(10).join(eq_table)}

{hold} 这项验收描述 24 mm 全窗的二阶矩。中心方区的宽度另存 CSV。

## 全程分区估计器原偏低问题

按历史原始 MAT 复算得到 3 mm 相对差 **{float(historical['relative_pct']):+.2f}%**。原报告以父包统计得到的区间是 [−3.98%, −0.24%]；本次把独立计算块作为复核单位，138 个参考块与 15 个候选块给出 [{float(historical['block_lo95_pct']):+.2f}%, {float(historical['block_hi95_pct']):+.2f}%]。逐一留出一个候选种子族时，点估计在 [{float(historical['leave_one_family_min_pct']):+.2f}%, {float(historical['leave_one_family_max_pct']):+.2f}%]。留出分析仅用于衡量对少量种子族的敏感性，正式点估计使用全部原样本。

在快照 1、4、6 上，用 3 组每组 8,192 个父包分别比较普通 MC、首程分层、末段旧提议、末段分区、全程分区、全程分区加密步长。重新核对了普通与条件得分之和、首次自由程层权重、碰撞路径对齐和最大父历史贡献。3 mm 处全程分区相对末段旧提议的比较如下。

| 快照 | 功率差（nW） | 近似 95% 配对区间（nW） |
| --- | ---: | ---: |
{chr(10).join(compare_table)}

加密积分时 {step_diff} 个父包的出口类别变化，最大终态位置差 {max_landing:.1f} μm。小审计中记录的候选方向和父历史贡献可区分敏感区域，但独立计算块的区间和三快照小预算对照不足以确认原 −2.11% 是系统偏差。生产散射估计器保留原口径。

## 相机成像与传统定位

复用已完成的 C 工况时序光场，用分段线性曝光积分生成 8,208 张保留整数 ADC 值的模拟帧，共 32,832 次定位。每种设定针对同一光场提供 4 次独立相机噪声抽样。放大倍率为 0.06 和 0.03，固定 5 μm 像元。低倍的光学取样采用面积与功率守恒的 2×2 合并。表中以 0.06 倍的灰度加权为例，1 相机像元约为 83.33 μm。背景档 1/2/3 分别对应 500/40,000/500,000 e⁻/s/像元的基准背景率，2、3 档另外叠加固定空间结构。

| 发射功率（mW） | 曝光（ms） | 背景档 | 径向 RMSE（μm） | 1 像元内成功率 | 中位饱和像素比例 |
| ---: | ---: | ---: | ---: | ---: | ---: |
{chr(10).join(cam_table)}

两档发射功率共用通过线性检验的无探测器光场，随后分别模拟散粒噪声、背景、暗电流、读出、满阱与量化。复核时发现 MATLAB 混合整数种子与浮点量导致初次导出数据列舍入，已从同一批原始 ADC 图重新计算定位和浮点元数据，并核对 ADC 图逐位相同。椭圆高斯拟合在强背景下可能得到视野外的中心坐标，原始误差、有限解数、视野外估计和视野内 RMSE 一并报告。SNR 分组、漂移与形态分组、两档像元投影间距和四种算法的完整结果均存档。当前输入只覆盖连续单光斑及参数化背景，未模拟真实相机 PSF、多个目标、强遮挡或失光重捕。仿真相机的参数与结果还需要设备标定。

## 交付

- [冻结协议](冻结协议.json)、[估计器和相机方法](估计器推导与相机方法.md)、[复核入口](复核入口.md)。
- [宽度对照 CSV](结果/宽度估计与独立参考.csv)、[原始 MAT](原始/)、[完整协方差 MAT](结果/功率矩与完整协方差.mat)。
- [精度和 CPU 图](结果/宽度精度与CPU效率.png)、[独立参考区间图](结果/独立参考宽度等效区间.png)。
- [历史偏差复核](结果/历史候选偏差分块区间.csv)、[当前候选配对差](结果/候选估计器配对差.csv)、[最大父包](结果/候选估计器最大父包.csv)。
- [相机参数](相机协议.json)、[定位统计](结果/相机定位统计.csv)、[成像样例](结果/模拟相机帧示例.png)、[定位退化图](结果/曝光和背景对定位的影响.png)。
- [阶段判定](结果/验收判定.json)、[SHA256](SHA256.csv)。
"""
    (ROOT/"阶段四补充验收报告.md").write_text(report,encoding="utf-8")


if __name__=="__main__":
    build()



