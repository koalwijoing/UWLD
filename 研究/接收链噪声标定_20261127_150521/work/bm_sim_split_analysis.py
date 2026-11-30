# -*- coding: utf-8 -*-
"""bm_sim_split_analysis.py

用途
    复核 UWLD-Sim v0.1（5 m、532 nm、144×144、24 mm 窗口）现有划分的性质，
    统计各集合帧数/功率/质心分布，并量化"同一波动种子内相邻帧高度相关"以及
    "逐帧随机划分会泄漏"的具体程度。只读 labels.csv / manifest.csv / splits.csv，
    不读取 MAT 图像、不运行 MATLAB、不修改数据集。

输入
    E:/UWLD/数据集/UWLD-Sim-v0.1/labels.csv      （1500 行 = 15 序列 × 100 帧）
    E:/UWLD/数据集/UWLD-Sim-v0.1/manifest.csv    （4500 行 = 1500 标签 × 3 个相机档）
    E:/UWLD/数据集/UWLD-Sim-v0.1/splits.csv      （5 个波动种子 → 集合）
    E:/UWLD/数据集/UWLD-Sim-v0.1/README.md       （口径说明，只读）

输出（全部写入 结果/，文件名前缀 bm_）
    bm_sim_split_counts.csv                各集合/档的标签数、观测数、序列数、种子数
    bm_sim_split_power_centroid.csv        各集合/档的窗口功率与质心分布统计
    bm_sim_split_correlation.csv           各序列（种子×档）的帧间相关统计
    bm_sim_split_crosslevel_crossseed.csv  同帧跨档 / 跨种子几何距离
    bm_sim_split_leakage.csv               三种划分方式的最近邻泄漏指标
    bm_sim_split_meta.csv                  输入指纹、常量、版本与可复现参数

运行
    python bm_sim_split_analysis.py
    结果只取决于固定随机种子 RNG_SEED，可重复运行。
"""

import hashlib
import os
import platform

import numpy as np
import pandas as pd

DATA = "E:/UWLD/数据集/UWLD-Sim-v0.1"
OUT = "E:/UWLD/研究/接收链噪声标定_20261127_150521/结果"

# 固定常量（来自 README.md / metadata.json，只读，不修改）
WINDOW_M = 0.024          # 24 mm 窗口宽
GRID = 144                # 144×144 像素
PIXEL_M = WINDOW_M / GRID # 0.1666667 mm/px
FPS = 25.0
FRAMES_PER_SEQ = 100
LEVELS = [0, 3, 6]
SPLIT_ORDER = ["train", "validation", "test"]
RNG_SEED = 20261127       # 随机划分实验的固定随机种子（脚本内自行设定）
LAGS = [1, 2, 5, 10, 20]
NEAR_FRAME = 2            # "近邻帧" 判据：|Δframe0| ≤ 2


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def to_um(px):
    return px * PIXEL_M * 1e6


def pos_autocorr(xy, lag):
    """把 x、y 两个分量各自去均值后拼起来，计算滞后 lag 的 Pearson 相关。"""
    parts_a = []
    parts_b = []
    for col in (0, 1):
        s = xy[:, col]
        m = s.mean()
        parts_a.append(s[:-lag] - m)
        parts_b.append(s[lag:] - m)
    a = np.concatenate(parts_a)
    b = np.concatenate(parts_b)
    den = np.sqrt((a * a).sum() * (b * b).sum())
    return float((a * b).sum() / den) if den > 0 else float("nan")


def acf_integral_time(ser, kmax=50):
    """相关时间 τ = 1 + 2·Σ_{k=1}^{K} ρ_k，截断到首个非正自相关（K ≤ 50）。
    用于把 100 帧的质心序列换算成等效独立样本量 n_eff = n / τ。"""
    n = len(ser)
    m = ser.mean()
    s = 0.0
    for k in range(1, min(kmax, n - 2) + 1):
        a = ser[:-k] - m
        b = ser[k:] - m
        den = np.sqrt((a * a).sum() * (b * b).sum())
        rho = float((a * b).sum() / den) if den > 0 else 0.0
        if rho <= 0:
            break
        s += rho
    return 1.0 + 2.0 * s


def effective_sample_size(xy):
    """质心均值的等效独立样本量：n_eff = n / mean(τ_x, τ_y)。"""
    n = len(xy)
    taus = [acf_integral_time(xy[:, c]) for c in (0, 1)]
    return float(n / np.mean(taus)), float(np.mean(taus))


def load_data():
    labels = pd.read_csv(os.path.join(DATA, "labels.csv"))
    manifest = pd.read_csv(os.path.join(DATA, "manifest.csv"))
    splits = pd.read_csv(os.path.join(DATA, "splits.csv"))
    return labels, manifest, splits


def check_integrity(labels, manifest, splits):
    lines = []
    assert len(labels) == 1500, len(labels)
    assert labels["frame_id"].is_unique
    assert len(manifest) == 4500, len(manifest)
    assert manifest["observation_id"].is_unique
    # 同一 (frame_id, dose) 只出现一次；三个 dose 共享同一真值
    g = manifest.groupby("frame_id")[["truth_x_m", "truth_y_m", "truth_col0", "truth_row0"]].nunique()
    assert int(g.to_numpy().max()) == 1, "同帧三个相机档的真值应完全一致"
    assert set(manifest["dose"]) == {"high", "medium", "low"}
    assert set(manifest["split"]) == set(SPLIT_ORDER)
    # splits.csv 与 labels.csv 的 split 列一致
    m = labels[["wave_seed", "split"]].drop_duplicates()
    m = m.merge(splits, on="wave_seed", how="outer", suffixes=("_labels", "_splits"))
    assert (m["split_labels"] == m["split_splits"]).all(), "splits.csv 与 labels.csv 划分不一致"
    lines.append("完整性检查通过：labels 1500 行唯一；manifest 4500 行唯一；"
                 "同帧三档真值一致；splits.csv 与 labels.csv 划分一致。")
    # 序列、帧数与 README 一致
    seq = labels.groupby(["wave_seed", "level"]).size()
    assert (seq == FRAMES_PER_SEQ).all()
    assert labels["frame0"].min() == 0 and labels["frame0"].max() == 99
    assert len(labels.groupby(["wave_seed", "level"])) == 15
    lines.append("序列检查通过：15 条序列（5 种子 × 3 档），每条 100 帧，frame0 ∈ [0,99]。")
    return lines


def table_counts(labels, manifest):
    rows = []
    total_labels = len(labels)
    for split in SPLIT_ORDER:
        for level in LEVELS + ["ALL"]:
            dm = manifest[manifest["split"] == split]
            dl = labels[labels["split"] == split]
            if level != "ALL":
                dm = dm[dm["level"] == level]
                dl = dl[dl["level"] == level]
            rows.append({
                "split": split,
                "level": level,
                "n_labels": len(dl),
                "n_observations": len(dm),
                "n_sequences": dl.groupby(["wave_seed", "level"]).ngroups,
                "n_wave_seeds": dl["wave_seed"].nunique(),
                "n_frames_per_sequence": int(dl.groupby(["wave_seed", "level"])["frame0"].count().min()) if len(dl) else 0,
                "frame0_min": int(dl["frame0"].min()) if len(dl) else "",
                "frame0_max": int(dl["frame0"].max()) if len(dl) else "",
                "time_s_min": float(dl["time_s"].min()) if len(dl) else "",
                "time_s_max": float(dl["time_s"].max()) if len(dl) else "",
                "label_share": len(dl) / total_labels,
            })
    return pd.DataFrame(rows)


def table_power_centroid(labels):
    rows = []
    for split in SPLIT_ORDER:
        for level in LEVELS + ["ALL"]:
            d = labels[labels["split"] == split]
            if level != "ALL":
                d = d[d["level"] == level]
            w = d["window_power_w"]
            rows.append({
                "split": split,
                "level": level,
                "n_labels": len(d),
                "window_power_w_min": float(w.min()),
                "window_power_w_mean": float(w.mean()),
                "window_power_w_max": float(w.max()),
                "window_power_w_std": float(w.std(ddof=0)),
                "window_power_rel_range": float((w.max() - w.min()) / w.mean()),
                "centroid_col_mean": float(d["truth_col0"].mean()),
                "centroid_col_std": float(d["truth_col0"].std(ddof=0)),
                "centroid_col_min": float(d["truth_col0"].min()),
                "centroid_col_max": float(d["truth_col0"].max()),
                "centroid_row_mean": float(d["truth_row0"].mean()),
                "centroid_row_std": float(d["truth_row0"].std(ddof=0)),
                "centroid_row_min": float(d["truth_row0"].min()),
                "centroid_row_max": float(d["truth_row0"].max()),
            })
    return pd.DataFrame(rows)


def table_correlation(labels):
    rows = []
    for split in SPLIT_ORDER:
        for level in LEVELS:
            for seed, d in labels[(labels["split"] == split) & (labels["level"] == level)].groupby("wave_seed"):
                d = d.sort_values("frame0")
                xy = d[["truth_col0", "truth_row0"]].to_numpy()
                step = np.linalg.norm(np.diff(xy, axis=0), axis=1)
                v = np.diff(xy, axis=0)  # 速度向量（帧位移）
                cos = np.sum(v[:-1] * v[1:], axis=1) / (
                    np.linalg.norm(v[:-1], axis=1) * np.linalg.norm(v[1:], axis=1))
                row = {
                    "split": split,
                    "level": level,
                    "wave_seed": int(seed),
                    "n_frames": len(xy),
                    "step_px_mean": float(step.mean()),
                    "step_px_median": float(np.median(step)),
                    "step_px_p95": float(np.percentile(step, 95)),
                    "step_px_max": float(step.max()),
                    "step_um_mean": float(to_um(step.mean())),
                    "centroid_col_mean": float(xy[:, 0].mean()),
                    "centroid_row_mean": float(xy[:, 1].mean()),
                    "centroid_std_px": float(np.sqrt(xy[:, 0].var() + xy[:, 1].var())),
                    "velocity_corr_lag1": float(cos.mean()),
                    "acf_integral_time_frames": effective_sample_size(xy)[1],
                    "n_eff_centroid_mean": effective_sample_size(xy)[0],
                }
                for lag in LAGS:
                    row["pos_autocorr_lag%d" % lag] = pos_autocorr(xy, lag)
                rows.append(row)
    return pd.DataFrame(rows)


def table_crosslevel_crossseed(labels):
    rows = []
    # 同 (种子, 帧号) 跨档质心距离
    piv = labels.pivot_table(index=["wave_seed", "frame0"], columns="level",
                             values=["truth_col0", "truth_row0"])
    for a, b in [(0, 3), (0, 6), (3, 6)]:
        dc = piv[("truth_col0", a)] - piv[("truth_col0", b)]
        dr = piv[("truth_row0", a)] - piv[("truth_row0", b)]
        dist = np.sqrt(dc * dc + dr * dr)
        rows.append({
            "group": "same_seed_same_frame_across_levels",
            "pair": "L%d-L%d" % (a, b),
            "n_pairs": len(dist),
            "dist_px_mean": float(dist.mean()),
            "dist_px_median": float(np.median(dist)),
            "dist_px_p95": float(np.percentile(dist, 95)),
            "dist_px_max": float(dist.max()),
            "dist_um_mean": float(to_um(dist.mean())),
        })
    # 同帧号跨种子质心距离（level 0；不同种子的独立波动实现）
    seeds = sorted(labels["wave_seed"].unique())
    for i in range(len(seeds)):
        for j in range(i + 1, len(seeds)):
            A = labels[(labels["wave_seed"] == seeds[i]) & (labels["level"] == 0)].sort_values("frame0")
            B = labels[(labels["wave_seed"] == seeds[j]) & (labels["level"] == 0)].sort_values("frame0")
            xyA = A[["truth_col0", "truth_row0"]].to_numpy()
            xyB = B[["truth_col0", "truth_row0"]].to_numpy()
            aligned = np.linalg.norm(xyA - xyB, axis=1)  # 同帧号对齐
            D = np.linalg.norm(xyA[:, None, :] - xyB[None, :, :], axis=2)
            nearest = D.min(axis=1)
            mean_ab = np.linalg.norm(xyA.mean(0) - xyB.mean(0))
            rows.append({
                "group": "same_frame_across_seeds_level0",
                "pair": "%d-%d" % (seeds[i], seeds[j]),
                "n_pairs": len(aligned),
                "dist_px_mean": float(aligned.mean()),
                "dist_px_median": float(np.median(aligned)),
                "dist_px_p95": float(np.percentile(aligned, 95)),
                "dist_px_max": float(aligned.max()),
                "dist_um_mean": float(to_um(aligned.mean())),
                "nearest_over_sequence_px_mean": float(nearest.mean()),
                "mean_centroid_separation_px": float(mean_ab),
            })
    return pd.DataFrame(rows)


def assign_scenarios(labels, splits, rng_seed):
    """返回三种划分下每个标签的集合归属。

    frame_random : 逐帧随机，划分单元=单个标签行（种子×档×帧），按标签数 60/20/20。
    sequence_random : 逐序列随机，划分单元=种子×档序列（共 15 条），按序列数 9/3/3。
    by_wave_seed (现状) : 直接使用 labels.csv/splits.csv 的 split 列（按波动种子）。
    """
    out = {}
    out["by_wave_seed"] = labels["split"].to_numpy().copy()

    rng = np.random.default_rng(rng_seed)
    perm = rng.permutation(len(labels))
    assign = np.empty(len(labels), dtype=object)
    assign[perm[:900]] = "train"
    assign[perm[900:1200]] = "validation"
    assign[perm[1200:]] = "test"
    out["frame_random"] = assign

    units = labels[["wave_seed", "level"]].drop_duplicates().reset_index(drop=True)
    rng2 = np.random.default_rng(rng_seed + 1)
    uperm = rng2.permutation(len(units))
    uassign = {}
    for idx, pos in enumerate(uperm):
        uassign[(int(units.loc[idx, "wave_seed"]), int(units.loc[idx, "level"]))] = (
            "train" if pos < 9 else ("validation" if pos < 12 else "test"))
    out["sequence_random"] = np.array(
        [uassign[(int(r), int(l))] for r, l in zip(labels["wave_seed"], labels["level"])], dtype=object)
    return out


def nearest_metrics(qxy, train_xy):
    D = np.linalg.norm(qxy[:, None, :] - train_xy[None, :, :], axis=2)
    j = D.argmin(axis=1)
    return D[np.arange(len(qxy)), j], j


def leakage_table(labels, assign):
    """三种划分方式的泄漏指标：最近邻距离、同序列/同种子占比、近重复样本可用性、
    同序列 ±1 帧线性插值可用性和误差。所有距离单位为像素（1 px = 1/6 mm）。"""
    rows = []
    xy = labels[["truth_col0", "truth_row0"]].to_numpy()
    seed = labels["wave_seed"].to_numpy()
    level = labels["level"].to_numpy()
    frame0 = labels["frame0"].to_numpy()

    def dist_summary(d):
        return {
            "mean": float(d.mean()),
            "median": float(np.median(d)),
            "p95": float(np.percentile(d, 95)),
            "max": float(d.max()),
        }

    for scenario in ["frame_random", "sequence_random", "by_wave_seed"]:
        a = assign[scenario]
        tr = np.where(a == "train")[0]
        train_idx = {(int(seed[i]), int(level[i]), int(frame0[i])): i for i in tr}
        for role in ["validation", "test"]:
            q = np.where(a == role)[0]
            d_nn, idx = nearest_metrics(xy[q], xy[tr])
            n_seed = seed[tr][idx]
            n_level = level[tr][idx]
            n_f0 = frame0[tr][idx]
            same_seed = seed[q] == n_seed
            same_seed_level = same_seed & (level[q] == n_level)
            same_seed_diff_level = same_seed & (level[q] != n_level)
            df_abs = np.abs(frame0[q] - n_f0)

            near_dup = 0
            pair_dup = 0
            interp_err = []
            for k, i in enumerate(q):
                s, l, fr = int(seed[i]), int(level[i]), int(frame0[i])
                if any((s, l, fr + d) in train_idx for d in (-2, -1, 1, 2)):
                    near_dup += 1
                if any((s, ol, fr) in train_idx for ol in LEVELS if ol != l):
                    pair_dup += 1
                key_m1 = (s, l, fr - 1)
                key_p1 = (s, l, fr + 1)
                if key_m1 in train_idx and key_p1 in train_idx:
                    pred = 0.5 * (xy[train_idx[key_m1]] + xy[train_idx[key_p1]])
                    interp_err.append(float(np.linalg.norm(xy[i] - pred)))

            row = {
                "scenario": scenario,
                "role": role,
                "n_train_labels": len(tr),
                "n_train_sequences": len(set((int(s), int(l)) for s, l in zip(seed[tr], level[tr]))),
                "n_train_seeds": len(set(int(s) for s in seed[tr])),
                "n_query_labels": len(q),
                "n_query_sequences": len(set((int(s), int(l)) for s, l in zip(seed[q], level[q]))),
                "n_query_seeds": len(set(int(s) for s in seed[q])),
                "frac_query_near_dup_same_seq_level_2f": near_dup / len(q),
                "frac_query_same_seed_same_frame_other_level": pair_dup / len(q),
                "nn_dist_px_mean": dist_summary(d_nn)["mean"],
                "nn_dist_px_median": dist_summary(d_nn)["median"],
                "nn_dist_px_p95": dist_summary(d_nn)["p95"],
                "nn_dist_px_max": dist_summary(d_nn)["max"],
                "nn_rmse_px": float(np.sqrt((d_nn ** 2).mean())),
                "frac_nn_same_seed": float(same_seed.mean()),
                "frac_nn_same_seed_level": float(same_seed_level.mean()),
                "frac_nn_same_seed_diff_level": float(same_seed_diff_level.mean()),
                "frac_nn_absdf_le1": float((df_abs <= 1).mean()),
                "frac_nn_absdf_le2": float((df_abs <= NEAR_FRAME).mean()),
                "nn_dist_same_seed_px_mean": float(d_nn[same_seed].mean()) if same_seed.any() else "",
                "nn_dist_same_seed_level_px_mean": float(d_nn[same_seed_level].mean()) if same_seed_level.any() else "",
                "frac_interp_available_same_seed_level": len(interp_err) / len(q),
                "interp_err_px_mean": float(np.mean(interp_err)) if interp_err else "",
                "interp_err_px_max": float(np.max(interp_err)) if interp_err else "",
                "interp_err_um_mean": float(to_um(np.mean(interp_err))) if interp_err else "",
            }
            rows.append(row)
    return pd.DataFrame(rows)


def main():
    os.makedirs(OUT, exist_ok=True)
    labels, manifest, splits = load_data()
    log = []
    log += check_integrity(labels, manifest, splits)

    counts = table_counts(labels, manifest)
    power_centroid = table_power_centroid(labels)
    corr = table_correlation(labels)
    cross = table_crosslevel_crossseed(labels)
    assign = assign_scenarios(labels, splits, RNG_SEED)
    leak = leakage_table(labels, assign)

    meta_rows = []
    for f in ["labels.csv", "manifest.csv", "splits.csv", "README.md"]:
        p = os.path.join(DATA, f)
        meta_rows.append({"key": "input_sha256:" + f, "value": sha256_file(p),
                          "note": "输入文件 SHA256，用于追溯"})
        meta_rows.append({"key": "input_bytes:" + f, "value": str(os.path.getsize(p)), "note": ""})
    meta_rows += [
        {"key": "labels_rows", "value": str(len(labels)), "note": "1500 = 15 序列 × 100 帧"},
        {"key": "manifest_rows", "value": str(len(manifest)), "note": "4500 = 1500 标签 × 3 相机档"},
        {"key": "grid_px", "value": str(GRID), "note": "144×144，来自 README.md"},
        {"key": "window_m", "value": repr(WINDOW_M), "note": "24 mm 窗口，来自 README.md"},
        {"key": "pixel_pitch_mm", "value": "%.10f" % (PIXEL_M * 1e3), "note": "0.024 m / 144 px = 1/6 mm"},
        {"key": "pixel_pitch_um", "value": "%.6f" % (PIXEL_M * 1e6), "note": "1 px 对应的物理长度"},
        {"key": "fps", "value": repr(FPS), "note": "25 帧/秒，dt = 0.04 s"},
        {"key": "frames_per_sequence", "value": str(FRAMES_PER_SEQ), "note": ""},
        {"key": "levels", "value": "0;3;6", "note": "3 个低频谱级档"},
        {"key": "rng_seed_frame_random", "value": str(RNG_SEED), "note": "逐帧随机划分实验固定种子"},
        {"key": "rng_seed_sequence_random", "value": str(RNG_SEED + 1), "note": "逐序列随机划分实验固定种子"},
        {"key": "near_frame_threshold", "value": str(NEAR_FRAME), "note": "近邻帧判据 |Δframe0| ≤ 2"},
        {"key": "python", "value": platform.python_version(), "note": ""},
        {"key": "numpy", "value": np.__version__, "note": ""},
        {"key": "pandas", "value": pd.__version__, "note": ""},
        {"key": "script", "value": "work/bm_sim_split_analysis.py", "note": "本脚本，仅读取数据集，不写数据集"},
    ]
    meta = pd.DataFrame(meta_rows)

    counts.to_csv(os.path.join(OUT, "bm_sim_split_counts.csv"), index=False, encoding="utf-8-sig")
    power_centroid.to_csv(os.path.join(OUT, "bm_sim_split_power_centroid.csv"), index=False, encoding="utf-8-sig")
    corr.to_csv(os.path.join(OUT, "bm_sim_split_correlation.csv"), index=False, encoding="utf-8-sig")
    cross.to_csv(os.path.join(OUT, "bm_sim_split_crosslevel_crossseed.csv"), index=False, encoding="utf-8-sig")
    leak.to_csv(os.path.join(OUT, "bm_sim_split_leakage.csv"), index=False, encoding="utf-8-sig")
    meta.to_csv(os.path.join(OUT, "bm_sim_split_meta.csv"), index=False, encoding="utf-8-sig")

    log.append("")
    log.append("各集合标签/观测数：")
    for _, r in counts[counts["level"] == "ALL"].iterrows():
        log.append("  %-10s labels=%d observations=%d sequences=%d seeds=%d share=%.3f"
                   % (r["split"], r["n_labels"], r["n_observations"], r["n_sequences"],
                      r["n_wave_seeds"], r["label_share"]))
    log.append("")
    w = labels["window_power_w"]
    log.append("窗口功率 window_power_w：min=%.17g W mean=%.17g W max=%.17g W (相对极差 %.3e，唯一值 %d 个)"
               % (w.min(), w.mean(), w.max(), (w.max() - w.min()) / w.mean(), w.nunique()))
    log.append("")
    log.append("帧间相关（各序列均值，lag 单位=帧，fps=25）：")
    for lag in LAGS:
        col = "pos_autocorr_lag%d" % lag
        log.append("  lag %2d 位置自相关均值 %.4f（最小 %.4f，最大 %.4f）"
                   % (lag, corr[col].mean(), corr[col].min(), corr[col].max()))
    log.append("  相邻帧位移均值 %.3f–%.3f px（平均 %.3f px = %.1f µm）"
               % (corr["step_px_mean"].min(), corr["step_px_mean"].max(),
                  corr["step_px_mean"].mean(), corr["step_um_mean"].mean()))
    log.append("  序列内质心标准差 %.3f–%.3f px；速度方向相关 lag1 均值 %.4f"
               % (corr["centroid_std_px"].min(), corr["centroid_std_px"].max(),
                  corr["velocity_corr_lag1"].mean()))
    log.append("  质心均值的等效独立样本量（按相关时间 τ 积分）%.2f–%.2f，中位 %.2f（每序列 100 帧）"
               % (corr["n_eff_centroid_mean"].min(), corr["n_eff_centroid_mean"].max(),
                  corr["n_eff_centroid_mean"].median()))
    log.append("")
    log.append("泄漏指标（validation+test 合并口径，逐行见 bm_sim_split_leakage.csv）：")
    for sc in ["frame_random", "sequence_random", "by_wave_seed"]:
        sub = leak[leak["scenario"] == sc]
        ie = pd.to_numeric(sub["interp_err_px_mean"], errors="coerce")
        log.append("  %-15s 近重复(同档±2帧) %.3f；最近邻同种子 %.3f；同种子同档 %.3f；同种子异档 %.3f；"
                   "NN 距离 %.3f px；同档±2帧 %.3f；插值可用 %.3f；插值误差 %s px"
                   % (sc, sub["frac_query_near_dup_same_seq_level_2f"].mean(),
                      sub["frac_nn_same_seed"].mean(), sub["frac_nn_same_seed_level"].mean(),
                      sub["frac_nn_same_seed_diff_level"].mean(),
                      sub["nn_dist_px_mean"].mean(),
                      sub["frac_nn_absdf_le2"].mean(),
                      sub["frac_interp_available_same_seed_level"].mean(),
                      ("%.6f" % ie.mean()) if ie.notna().any() else "无"))
    log.append("")
    log.append("同帧跨档质心距离（px）：")
    for _, row in cross[cross["group"] == "same_seed_same_frame_across_levels"].iterrows():
        log.append("  %s 均值 %.3f 中位 %.3f p95 %.3f 最大 %.3f"
                   % (row["pair"], row["dist_px_mean"], row["dist_px_median"],
                      row["dist_px_p95"], row["dist_px_max"]))
    lvl0 = cross[cross["group"] == "same_frame_across_seeds_level0"]
    aligned_mean = lvl0["dist_px_mean"].mean()
    log.append("")
    log.append("同帧号跨种子（level 0，独立波动实现）质心距离：各对均值 %.3f px（范围 %.3f–%.3f px）；"
               "跨种子最近邻距离均值 %.3f px"
               % (aligned_mean, lvl0["dist_px_mean"].min(), lvl0["dist_px_mean"].max(),
                  lvl0["nearest_over_sequence_px_mean"].mean()))
    log.append("相邻帧位移（%.3f px）与同帧号跨种子距离之比约 %.1f 倍"
               % (corr["step_px_mean"].mean(), aligned_mean / corr["step_px_mean"].mean()))
    log.append("")
    log.append("输出文件（结果/）：")
    for fn in ["bm_sim_split_counts.csv", "bm_sim_split_power_centroid.csv",
               "bm_sim_split_correlation.csv", "bm_sim_split_crosslevel_crossseed.csv",
               "bm_sim_split_leakage.csv", "bm_sim_split_meta.csv", "bm_sim_split_run.log"]:
        log.append("  " + fn)
    text = "\n".join(log)
    with open(os.path.join(OUT, "bm_sim_split_run.log"), "w", encoding="utf-8") as f:
        f.write(text + "\n")
    print(text)


if __name__ == "__main__":
    main()