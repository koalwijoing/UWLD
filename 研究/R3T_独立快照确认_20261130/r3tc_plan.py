"""R3-T 独立快照确认：运行前功率核查（冻结前执行一次，不参与判定）。

只读取已归档的阶段六 legacy 原始数据（每个快照 4 组，MC 681001–681004），不接触任何新快照上的 R3-T 结果。
配对差只来自末段条件连接（普通命中两设计逐位相同），因此用 legacy 条件连接的逐父包离散预测各快照配对差 σ：
    σ_diff(快照) ≈ k · σ_cond,legacy(快照)，k = 开发快照实测 σ_diff / 同一数据的 σ_cond,legacy。
k 由 R3-T 末段消融的 12 组开发快照数据标定。输出 运行前功率核查.csv。
"""
from pathlib import Path
import csv
import json
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
S6 = RESEARCH / "阶段六_逐路径动态CIR原型_20261130" / "原始"
R3T = RESEARCH / "R3T_末段消融_20261130"
NP = 8192
COL = {"window": 18, "R3mm": 19, "R055mm": 20}   # 事件第 19/20/21 列（0 起为 18/19/20）


def per_parent(events, col, branch=None):
    keep = events[:, col] == 1
    if branch is not None:
        keep &= events[:, 2] == branch
    x = np.zeros(NP)
    np.add.at(x, events[keep, 0].astype(int) - 1, events[keep, 17])
    return x


def tost_power(n, mu_l, sd_l, mu_u, sd_u, alpha=0.05):
    df = n - 1
    tc = stats.t.ppf(1 - alpha, df)
    return max(0.0, 1 - stats.nct.cdf(tc, df, mu_l * np.sqrt(n) / sd_l) - stats.nct.cdf(tc, df, mu_u * np.sqrt(n) / sd_u))


def rel_sd(parts, total_mean):
    """逐父包标准差折算为组总量相对标准差（%）：sqrt(NP)·sd(x)/E[组总量]。"""
    return 100 * np.sqrt(NP) * np.concatenate(parts).std(ddof=1) / total_mean


def main():
    rows = []
    # 开发快照标定：R3-T 末段消融 12 组
    d1 = json.loads((R3T / "第一段决定.json").read_text(encoding="utf-8"))
    tag = d1["tag"]
    seeds = list(d1["stage1_seeds"]) + list(d1["stage2_seeds"])
    L = [loadmat(R3T / "原始" / f"legacy_{tag}_638000_001_{s}.mat", variable_names=["events"])["events"] for s in seeds]
    R = [loadmat(R3T / "原始" / f"r3t_{tag}_638000_001_{s}.mat", variable_names=["events"])["events"] for s in seeds]
    m = np.mean([per_parent(e, COL["R3mm"]).sum() for e in L])
    sd_cond = rel_sd([per_parent(e, COL["R3mm"], 2) for e in L], m)
    sd_diff = rel_sd([per_parent(b, COL["R3mm"]) - per_parent(a, COL["R3mm"]) for a, b in zip(L, R)], m)
    k = sd_diff / sd_cond
    n_ord_dev = int(sum(((e[:, 2] != 2) & (e[:, COL["R3mm"]] == 1)).sum() for e in L))
    print("CALIB ordinary 3mm hits in 12 dev groups:", n_ord_dev)
    print("CALIB dev 638000/1 (R3T 12 groups): legacy 3mm %.4e W, sd_cond_legacy %.3f%%, sd_diff %.3f%%, k=%.4f"
          % (m, sd_cond, sd_diff, k))
    # 各快照：阶段六归档 legacy 4 组
    for wave in (638000, 638001, 638002):
        for frame in (1, 2, 51):
            E = [loadmat(S6 / f"legacy_{wave}_{frame:03d}_{s}.mat", variable_names=["events"])["events"]
                 for s in (681001, 681002, 681003, 681004)]
            tot = np.array([per_parent(e, COL["R3mm"]).sum() for e in E])
            mean = tot.mean()
            sc = rel_sd([per_parent(e, COL["R3mm"], 2) for e in E], mean)
            sa = rel_sd([per_parent(e, COL["R3mm"]) for e in E], mean)
            pred = k * sc
            # 按 TOST 两对比量的 σ 近似取 σ_diff（开发快照 s_L、s_U 与 σ_diff 相差 <4%）
            p0 = tost_power(12, 5.0, pred, 5.0, pred)
            p064 = tost_power(12, 5.0 - 0.64, pred, 5.0 + 0.64, pred)
            n_ord = int(sum(((e[:, 2] != 2) & (e[:, COL["R3mm"]] == 1)).sum() for e in E))
            rows.append(dict(wave_seed=wave, frame=frame, role="开发快照" if wave == 638000 and frame == 1 else
                             ("开发种子其他帧" if wave == 638000 else "本轮确认快照"),
                             legacy_3mm_mean_W=float(mean), legacy_group_sd_pct_4groups=float(100 * tot.std(ddof=1) / mean),
                             ordinary_3mm_hits_4groups=n_ord,
                             legacy_parent_sd_all_pct=float(sa), legacy_parent_sd_conditional_pct=float(sc),
                             predicted_sd_diff_pct=float(pred), power_n12_true0=float(p0), power_n12_true_minus064=float(p064)))
    with (HERE / "运行前功率核查.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    for r in rows:
        print("PLAN", {kk: ("%.4g" % v if isinstance(v, float) else v) for kk, v in r.items()})
    target = [r for r in rows if r["role"] == "本轮确认快照"]
    print("ALL-SIX power (true 0): %.4f ; (true -0.64%%): %.4f"
          % (np.prod([r["power_n12_true0"] for r in target]), np.prod([r["power_n12_true_minus064"] for r in target])))


if __name__ == "__main__":
    main()
