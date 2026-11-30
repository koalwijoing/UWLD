# -*- coding: utf-8 -*-
"""bm_split_stat_power_ci.py

用途
    为《盲测划分方案.md》提供样本量与功效的可复现计算：跟踪成功率（二项比例）
    的 Wilson 95% 置信区间、零失败时的置信上界（rule of three）、达到指定区间
    半宽所需的帧数，以及把仿真数据的帧间相关换算成"等效独立帧数"的参考值。
    只读取本目录 结果/bm_sim_split_correlation.csv 作参考，不修改任何数据。

输出
    结果/bm_split_stat_power_ci.csv
运行
    python bm_split_stat_power_ci.py
"""

import math
import os

import pandas as pd

OUT = "E:/UWLD/研究/接收链噪声标定_20261127_150521/结果"
CORR = os.path.join(OUT, "bm_sim_split_correlation.csv")
Z95 = 1.959963984540054


def wilson(p, n, z=Z95):
    """二项比例的 Wilson 得分区间。"""
    den = 1.0 + z * z / n
    centre = (p + z * z / (2.0 * n)) / den
    half = z * math.sqrt(p * (1.0 - p) / n + z * z / (4.0 * n * n)) / den
    return max(0.0, centre - half), min(1.0, centre + half)


def required_n(p, half_width, z=Z95):
    """正态近似下使 95% 置信区间半宽不超过 half_width 所需帧数（向上取整）。"""
    return math.ceil(z * z * p * (1.0 - p) / (half_width * half_width))


def main():
    rows = []

    # 1) 观测成功率 99% 时的 Wilson 区间（对应任务书 99% 跟踪精度）
    for n in [100, 300, 500, 900, 1000, 1500, 3000, 5000]:
        lo, hi = wilson(0.99, n)
        rows.append({
            "metric": "wilson_ci_tracking_success_rate",
            "n_frames": n,
            "p_hat": 0.99,
            "ci95_low": lo,
            "ci95_high": hi,
            "ci95_half_width": (hi - lo) / 2.0,
            "note": "假设帧独立；真实数据帧间相关时区间会偏窄，应以独立批次为单元另算",
        })

    # 2) 零失败帧数 N 时的 95% 置信上界（rule of three 及其精确式）
    for n in [100, 300, 1000, 3000, 10000]:
        exact = 1.0 - 0.05 ** (1.0 / n)
        rows.append({
            "metric": "zero_failure_95pct_upper_bound",
            "n_frames": n,
            "p_hat": 0.0,
            "ci95_low": 0.0,
            "ci95_high": exact,
            "ci95_half_width": "",
            "note": "0/N 报法；rule of three 近似为 3/N=%.5f，精确式 1-0.05^(1/N)=%.5f" % (3.0 / n, exact),
        })

    # 3) 达到指定 95% 区间半宽所需帧数
    for hw in [0.01, 0.005, 0.003]:
        rows.append({
            "metric": "required_n_for_ci_half_width",
            "n_frames": required_n(0.99, hw),
            "p_hat": 0.99,
            "ci95_low": "",
            "ci95_high": "",
            "ci95_half_width": hw,
            "note": "正态近似 n = z^2 p(1-p)/d^2；未计帧间相关，实际需按等效独立帧数放大",
        })

    # 4) 单侧 α=0.05、80% 功效区分 99% 与 98% 所需帧数
    def n_for_discrimination(p0, p1, alpha_z=1.6448536269514722, beta_z=0.8416212335729143):
        num = (alpha_z * math.sqrt(p0 * (1 - p0)) + beta_z * math.sqrt(p1 * (1 - p1))) ** 2
        return math.ceil(num / (p1 - p0) ** 2)

    rows.append({
        "metric": "required_n_discriminate_p0_p1_one_sided_80pct_power",
        "n_frames": n_for_discrimination(0.99, 0.98),
        "p_hat": "p0=0.99 vs p1=0.98",
        "ci95_low": "",
        "ci95_high": "",
        "ci95_half_width": "",
        "note": "正态近似，单侧 α=0.05、功效 80%，未计帧间相关；同时要求每个独立批次都满足",
    })

    # 5) 由仿真帧间相关换算等效独立帧数（参考值，真实数据需自测）
    corr = pd.read_csv(CORR)
    tau = corr["acf_integral_time_frames"]
    neff100 = corr["n_eff_centroid_mean"]
    rows.append({
        "metric": "sim_reference_acf_integral_time_frames",
        "n_frames": 100,
        "p_hat": "",
        "ci95_low": float(tau.min()),
        "ci95_high": float(tau.max()),
        "ci95_half_width": "",
        "note": "UWLD-Sim v0.1 15 条序列的 τ 范围（帧），来源 结果/bm_sim_split_correlation.csv 列 acf_integral_time_frames",
    })
    rows.append({
        "metric": "sim_reference_neff_per_100_frames",
        "n_frames": 100,
        "p_hat": "",
        "ci95_low": float(neff100.min()),
        "ci95_high": float(neff100.max()),
        "ci95_half_width": "",
        "note": "每序列 100 帧的等效独立样本量范围，来源列 n_eff_centroid_mean",
    })
    rows.append({
        "metric": "sim_reference_neff_scaled_to_300_frames",
        "n_frames": 300,
        "p_hat": "",
        "ci95_low": float(neff100.min() * 3.0),
        "ci95_high": float(neff100.max() * 3.0),
        "ci95_half_width": "",
        "note": "按相关时间线性放大得到的参考值：300 帧约相当于 %.1f–%.1f 个独立帧" % (neff100.min() * 3.0, neff100.max() * 3.0),
    })

    df = pd.DataFrame(rows)
    os.makedirs(OUT, exist_ok=True)
    df.to_csv(os.path.join(OUT, "bm_split_stat_power_ci.csv"), index=False, encoding="utf-8-sig")
    print(df.to_string(index=False))


if __name__ == "__main__":
    main()
