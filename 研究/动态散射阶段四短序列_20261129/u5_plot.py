"""Generate comparison figures and localization summaries from the archived sequence."""
import csv
from collections import defaultdict
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

ROOT = Path(__file__).resolve().parent / "结果"
SEEDS = (638000, 638001, 638002)
METHODS = ("最大位置", "灰度加权", "阈值质心", "二维椭圆高斯")
COLORS = ("#40546b", "#166a8f", "#ba5640")


def rows(file):
    with (ROOT / file).open(encoding="utf-8-sig", newline="") as source:
        return list(csv.DictReader(source))


def column(items, key):
    return np.array([float(row[key]) for row in items])


def summarize_localization():
    data = defaultdict(list)
    for r in rows("传统定位逐帧.csv"):
        data[r["configuration"], int(r["power_mw"]), r["method"]].append(r)
    summary = []
    for (case, power, method), group in data.items():
        assert len(group) == 60
        error = column(group, "error_px")
        steps, error_steps = [], []
        for seed in SEEDS:
            seq = sorted((r for r in group if int(r["wave_seed"]) == seed),
                         key=lambda r: float(r["t_s"]))
            assert len(seq) == 20
            estimate = np.column_stack((column(seq, "x_mm"), column(seq, "y_mm"))) * 12
            error_xy = np.column_stack((column(seq, "dx_px"), column(seq, "dy_px")))
            steps.extend(np.linalg.norm(np.diff(estimate, axis=0), axis=1))
            error_steps.extend(np.linalg.norm(np.diff(error_xy, axis=0), axis=1))
        summary.append(dict(configuration=case, power_mw=power, method=method,
                            total=len(group), valid=int(np.isfinite(error).sum()),
                            rmse_px=np.sqrt(np.nanmean(error**2)), max_error_px=np.nanmax(error),
                            success_count=sum(int(r["success"]) for r in group),
                            estimate_step_rms_px=np.sqrt(np.nanmean(np.square(steps))),
                            error_step_rms_px=np.sqrt(np.nanmean(np.square(error_steps))),
                            median_runtime_ms=1e3*np.median(column(group, "seconds"))))
    with (ROOT / "传统定位汇总.csv").open("w", encoding="utf-8-sig", newline="") as dest:
        w = csv.DictWriter(dest, fieldnames=summary[0])
        w.writeheader()
        w.writerows(summary)
    return summary


def figures(summary):
    plt.rcParams.update({"font.family": ["Microsoft YaHei", "DejaVu Sans"],
                         "axes.unicode_minus": False, "figure.dpi": 110,
                         "axes.spines.top": False, "axes.spines.right": False})
    power = rows("ABC逐帧功率与形态.csv")
    width = rows("宽度误差溯源与配对矩诊断.csv")
    fig, axs = plt.subplots(2, 2, figsize=(12, 7.6), layout="constrained")
    selection = "638001"
    for ax, name, radius in zip(axs[0], ("power_R3_W", "power_R055_W"), ("3 mm", "0.55 mm")):
        curves = []
        for c in "ABC":
            subset = [r for r in power if r["wave_seed"] == selection and r["case"] == c]
            curves.append((column(subset, "t_s"), column(subset, name)*1e6))
        baseline = curves[0][1][0]
        for c, color, style, (t, p) in zip("ABC", COLORS, ("-", "-", "--"), curves):
            ax.plot(t, (p-baseline)*1e3, color=color, ls=style, label=c, linewidth=2)
        ax.set(title=f"半径 {radius} 的孔径功率", xlabel="信道时间 (s)",
               ylabel="相对 A 的功率差 (nW)")
        ax.legend(ncol=3, frameon=False)
    ax = axs[1, 0]
    subset = [r for r in width if r["wave_seed"] == selection]
    t = column(subset, "t_s")
    ax.plot(t, column(subset, "direct_y_rse_pct"), color=COLORS[2], label="全窗直接估计")
    ax.plot(t, column(subset, "cv_moment_y_rse_pct"), color=COLORS[1], label="配对二阶矩诊断")
    ax.axhline(2, color=COLORS[0], ls="--", label="2% 验收线")
    ax.set(title="全窗 y 向二阶矩宽度", ylabel="相对标准误 (%)", xlabel="信道时间 (s)")
    ax.legend(frameon=False, loc="center right")
    ax = axs[1, 1]
    selected = [next(r for r in summary if r["configuration"] == "C" and r["power_mw"] == 1
                     and r["method"] == method) for method in METHODS]
    bars = ax.barh(list(METHODS), [r["rmse_px"] for r in selected], color=COLORS[1])
    ax.bar_label(bars, fmt="%.3f", padding=4)
    ax.invert_yaxis()
    ax.set(title="C 工况传统定位（3 个波动种子）", xlabel="径向 RMSE (计算像素)")
    ax.set_xlim(0, max(r["rmse_px"] for r in selected)*1.25)
    fig.suptitle("5 m 动态联合光场短序列 · 1 mW", fontsize=17, fontweight="bold")
    fig.savefig(ROOT / "功率时序及定位基线.png", dpi=185)
    plt.close(fig)
    diff = rows("C与B的3mm差额.csv")
    fig, axs = plt.subplots(3, 1, figsize=(10, 7.6), layout="constrained", sharex=True, sharey=True)
    for seed, color, ax in zip(SEEDS, COLORS, axs):
        seq = [r for r in diff if r["seed"] == str(seed)]
        t = column(seq, "t_s")
        low, high = column(seq, "simultaneous_lo_nW"), column(seq, "simultaneous_hi_nW")
        val = column(seq, "difference_nW")
        resolved = np.array([r["simultaneous_resolved"] == "True" for r in seq])
        ax.fill_between(t, low, high, color=color, alpha=.19, label="近似 95% 同时区间")
        ax.plot(t, val, color=color, label="配对功率差")
        ax.scatter(t[resolved], val[resolved], facecolor=color, edgecolors="white", zorder=3)
        ax.axhline(0, color="#677685", lw=.8, ls="--")
        ax.set(ylabel="功率差 (nW)", title=f"波动种子 {seed}", xlim=(0,.76))
    axs[0].legend(loc="upper right", frameon=False, ncol=2)
    axs[-1].set_xlabel("信道时间 (s)")
    fig.suptitle("3 mm 孔径 · 动态与静态散射的配对功率差 C−B", fontsize=16, fontweight="bold")
    fig.savefig(ROOT / "动态与静态散射的配对功率差.png", dpi=185)
    plt.close(fig)


if __name__ == "__main__":
    figures(summarize_localization())

