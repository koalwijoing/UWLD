"""R3-T 事后探索诊断（不参与判定；判定见 判定.json）。

1. L2 函数自检：对归档 legacy 638000 第 1 帧 681001–681004 应复现 93.76% / 34.93%。
2. 12 组按种子顺序分成 3 个 4 组块，逐块计算 L2，观察 4 组 L2 统计量本身的离散。
3. 分支分解：普通命中（两设计逐位相同）与条件连接各自的 L2；条件连接中仅一阶部分的 L2。
4. 配对差最大的父包及其事件类型；0.55 mm 落入次数与组总量偏度。
5. 由 逐组功率.csv 独立复算 3 mm TOST（不调用 r3t_analyze.py 的函数）。
"""
from pathlib import Path
import csv
import json
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RAW = HERE / "原始"
S6 = HERE.parent / "阶段六_逐路径动态CIR原型_20261130" / "原始"
N, HALF = 144, 0.012
u = (np.arange(N) + 0.5) * (2 * HALF / N) - HALF
reach = np.maximum(abs(u[:, None]), abs(u[None, :]))
MASKS = {"全窗": np.ones((N, N), bool), "中心": reach <= .003}


def map_from_events(E, keep):
    ev = E[(E[:, 18] == 1) & keep]
    ij = np.floor((ev[:, 4:6] + HALF) * (N / (2 * HALF))).astype(int)
    m = np.zeros((N, N))
    np.add.at(m, (ij[:, 1], ij[:, 0]), ev[:, 17])
    return m


def l2(stack, mask):
    mean = stack.mean(0)
    se = stack.std(0, ddof=1) / np.sqrt(len(stack))
    den = np.linalg.norm(mean[mask])
    return 100 * np.linalg.norm(se[mask]) / den if den > 0 else np.nan


def var_share(part, total, mask):
    """part 对 total 像素方差和的贡献 Σcov(part,total)/Σvar(total)。"""
    dp = part - part.mean(0)
    dt = total - total.mean(0)
    return float(np.sum((dp * dt)[:, mask]) / np.sum((dt ** 2)[:, mask]))


def run():
    d1 = json.loads((HERE / "第一段决定.json").read_text(encoding="utf-8"))
    tag = d1["tag"]
    seeds = list(d1["stage1_seeds"]) + list(d1["stage2_seeds"])
    out = {}
    # 1. 自检
    arch = [map_from_events(loadmat(S6 / f"legacy_638000_001_{s}.mat", variable_names=["events"])["events"],
                            True) for s in (681001, 681002, 681003, 681004)]
    arch = np.stack(arch)
    out["selfcheck_archived_legacy_L2"] = {k: l2(arch, m) for k, m in MASKS.items()}
    print("SELFCHECK archived legacy 681001-4 L2", {k: round(v, 2) for k, v in out["selfcheck_archived_legacy_L2"].items()})
    # 载入
    E = {d: [loadmat(RAW / f"{d}_{tag}_638000_001_{s}.mat", variable_names=["events"])["events"] for s in seeds]
         for d in ("legacy", "r3t")}
    rows = []
    for d in ("legacy", "r3t"):
        total = np.stack([map_from_events(e, True) for e in E[d]])
        ordinary = np.stack([map_from_events(e, e[:, 2] != 2) for e in E[d]])
        cond = np.stack([map_from_events(e, e[:, 2] == 2) for e in E[d]])
        cond1 = np.stack([map_from_events(e, (e[:, 2] == 2) & (e[:, 1] == 1)) for e in E[d]])
        for reg, m in MASKS.items():
            blocks = [l2(total[i:i + 4], m) for i in (0, 4, 8)]
            rows.append(dict(design=d, region=reg, L2_12_total=l2(total, m), L2_12_conditional=l2(cond, m),
                             L2_12_conditional_order1=l2(cond1, m),
                             ordinary_var_share=var_share(ordinary, total, m),
                             conditional_var_share=var_share(cond, total, m),
                             L2_block1=blocks[0], L2_block2=blocks[1], L2_block3=blocks[2],
                             ordinary_hits=int(sum(((e[:, 2] != 2) & (e[:, 18] == 1)).sum() for e in E[d])),
                             ordinary_hits_in_region=int(sum(((e[:, 2] != 2) & (e[:, 18] == 1) &
                                                              (np.maximum(abs(e[:, 4]), abs(e[:, 5])) <= (HALF if reg == "全窗" else .003))).sum()
                                                             for e in E[d]))))
    with (HERE / "探索_L2分解与分块.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    for r in rows:
        print("L2X", {k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()})
    # 4. 配对差最大的父包
    for j, (reg, col) in enumerate((("window", 18), ("R3mm", 19), ("R055mm", 20))):
        diffs = []
        for g, s in enumerate(seeds):
            a = np.zeros(8192)
            b = np.zeros(8192)
            ea, eb = E["legacy"][g], E["r3t"][g]
            np.add.at(a, ea[ea[:, col] == 1, 0].astype(int) - 1, ea[ea[:, col] == 1, 17])
            np.add.at(b, eb[eb[:, col] == 1, 0].astype(int) - 1, eb[eb[:, col] == 1, 17])
            for k in range(8192):
                if a[k] or b[k]:
                    diffs.append((b[k] - a[k], s, k + 1, a[k], b[k]))
        diffs.sort(key=lambda x: -x[0] ** 2)
        tot = sum(x[0] ** 2 for x in diffs)
        print("TOPDIFF", reg, "top1 share %.3f" % (diffs[0][0] ** 2 / tot))
        for x in diffs[:3]:
            s, par = x[1], x[2]
            g = seeds.index(s)
            for d in ("legacy", "r3t"):
                e = E[d][g]
                sel = (e[:, 0] == par) & (e[:, col] == 1)
                desc = ["order%d/branch%d/%.3gW" % (r[1], r[2], r[17]) for r in e[sel][np.argsort(-e[sel][:, 17])][:3]]
                print("   seed", s, "parent", par, d, "sum=%.4g W" % (x[3] if d == "legacy" else x[4]), desc)
    # 0.55 mm 落入次数与组总量偏度
    for d in ("legacy", "r3t"):
        cnt = [int(((e[:, 2] == 2) & (e[:, 20] == 1)).sum()) for e in E[d]]
        tot = np.array([e[e[:, 20] == 1, 17].sum() for e in E[d]])
        print("R055", d, "conditional hits per group mean %.1f [%d,%d]" % (np.mean(cnt), min(cnt), max(cnt)),
              "group total skew %.2f" % stats.skew(tot), "median/mean %.3f" % (np.median(tot) / tot.mean()))
    # 5. 独立复算 TOST
    g = list(csv.DictReader((HERE / "逐组功率.csv").open(encoding="utf-8-sig")))
    a = np.array([float(r["legacy_3mm_W"]) for r in g])
    b = np.array([float(r["r3t_3mm_W"]) for r in g])
    n = len(a)
    lo_c, up_c = b - 0.95 * a, 1.05 * a - b
    tl = lo_c.mean() / (lo_c.std(ddof=1) / np.sqrt(n))
    tu = up_c.mean() / (up_c.std(ddof=1) / np.sqrt(n))
    print("TOST_RECHECK n=%d t_lower=%.4f t_upper=%.4f t_crit=%.4f pass=%s" % (n, tl, tu, stats.t.ppf(.95, n - 1),
                                                                             tl > stats.t.ppf(.95, n - 1) and tu > stats.t.ppf(.95, n - 1)))
    # 比值法区间（Fieller 型近似，对数比值的配对 t）作敏感性
    r = np.log(b / a)
    hw = stats.t.ppf(.95, n - 1) * r.std(ddof=1) / np.sqrt(n)
    print("LOGRATIO 90%% CI of R3T/legacy (3 mm): [%.4f, %.4f]" % (np.exp(r.mean() - hw), np.exp(r.mean() + hw)))
    # 留一组敏感性
    worst = []
    for k in range(n):
        idx = [i for i in range(n) if i != k]
        lc, uc = lo_c[idx], up_c[idx]
        worst.append(min(lc.mean() / (lc.std(ddof=1) / np.sqrt(n - 1)), uc.mean() / (uc.std(ddof=1) / np.sqrt(n - 1))))
    print("LEAVE1OUT min(t_lower,t_upper) over 12 drops: %.3f (t_crit,df=10 = %.3f)" % (min(worst), stats.t.ppf(.95, n - 2)))
    (HERE / "探索_摘要.json").write_text(json.dumps(out, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    run()
