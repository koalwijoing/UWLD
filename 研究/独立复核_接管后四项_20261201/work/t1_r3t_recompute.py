"""独立复核 T1：R3-T 独立快照确认，从 144 个原始 MAT 重算（只读；不调用 r3tc_analyze.py / r3tc_explore.py）。

自行实现：
- 完整性：父包末态与普通命中逐位相同（按字节比较）、事件→score_w 与事件→288² 分箱的记账、closure_rel。
- 主终点：逐快照 3 mm 组总量的配对差、未调整 90/95% 与 Bonferroni 区间、按 L/U 构造的 TOST t 与 p；
  另用 Fieller 法求配对比值 μ_R3T/μ_legacy 的 90% 区间（与 TOST 等价的区间形式，作为不同实现的交叉核对）。
- 敏感性：对数比值 90% 区间、留一组最小 t、逐父包方差、峰度、最大 1/10 个父包占比、逐父包方差下的 TOST。
- 次要量：144² 全窗/中心 L2、CPU 比、等 CPU 方差比；普通命中落入 3 mm 的条数与权重；S3 全窗与 S4 3 mm 的阶次分解。
- 0.55 mm 所需组数（TOST 功率，非中心 t 精确计算）。
输出：../01_R3T_重算核对表.csv、../日志/T1_r3t.log（由调用方重定向）。
"""
from pathlib import Path
import csv
import json
import math
import numpy as np
from scipy.io import loadmat
from scipy import stats

OUT = Path(__file__).resolve().parents[1]
RES = OUT.parent
D = RES / "R3T_独立快照确认_20261130"
RAW = D / "原始"
PROTO = json.loads((D / "冻结协议.json").read_text(encoding="utf-8"))
VERDICT = json.loads((D / "判定.json").read_text(encoding="utf-8"))
TAG = "6d2d24457bf3be00"
NP = 8192
GRID, WIN = 288, 0.024
REG = ("window", "R3mm", "R055mm")
ROWS = []


def add(item, reported, recomputed, tol, ok=None, note=""):
    if ok is None:
        try:
            ok = abs(float(recomputed) - float(reported)) <= tol
        except (TypeError, ValueError):
            ok = str(recomputed) == str(reported)
    ROWS.append(dict(item=item, reported=reported, recomputed=recomputed, tolerance=tol,
                     result="一致" if ok else "不一致", note=note))
    print(("OK  " if ok else "BAD ") + f"{item}: reported={reported} recomputed={recomputed} {note}")
    return ok


def read_csv(p):
    with open(p, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def load(design, s, seed):
    p = RAW / f"{design}_{TAG}_{s['wave_seed']}_{s['frame']:03d}_{seed}.mat"
    g = loadmat(p)
    assert int(g["wave_seed"].ravel()[0]) == s["wave_seed"] and int(g["frame"].ravel()[0]) == s["frame"]
    assert int(g["mc_seed"].ravel()[0]) == seed and str(g["design"][0]) == design and str(g["tag"][0]) == TAG
    assert str(g["snapshot"][0]) == s["id"]
    return g


def same_bytes(x, y):
    x, y = np.asarray(x), np.asarray(y)
    return x.shape == y.shape and x.dtype == y.dtype and x.tobytes() == y.tobytes()


def bookkeeping(g):
    E = np.asarray(g["events"], float)
    sw = np.asarray(g["score_w"], float)
    par = E[:, 0].astype(np.int64) - 1
    worst = 0.0
    tot = []
    for r in range(3):
        w = E[:, 17] * E[:, 18 + r]
        per = np.zeros(NP)
        np.add.at(per, par, w)
        worst = max(worst, float(np.abs(per - sw[:, r]).max()))
        tot.append(w.sum())
    inwin = E[:, 18] > 0
    dx = WIN / GRID
    ix = np.clip(np.floor((E[inwin, 4] + WIN / 2) / dx).astype(np.int64), 0, GRID - 1)
    iy = np.clip(np.floor((E[inwin, 5] + WIN / 2) / dx).astype(np.int64), 0, GRID - 1)
    m = np.zeros((GRID, GRID))
    np.add.at(m, (iy, ix), E[inwin, 17])
    worst = max(worst, float(np.abs(m - np.asarray(g["map_w"], float)).max()))
    return worst, np.array(tot)


def per_parent(g, col, sel=None):
    E = np.asarray(g["events"], float)
    k = E[:, 18 + col] > 0
    if sel is not None:
        k &= sel(E)
    x = np.zeros(NP)
    np.add.at(x, E[k, 0].astype(np.int64) - 1, E[k, 17])
    return x


def fieller(a, b, tq):
    """配对样本比值 ρ = μ_b/μ_a 的 Fieller 区间：{ρ : (b̄−ρā)² ≤ tq²·Var(b−ρa)/n}。"""
    n = len(a)
    ma, mb = a.mean(), b.mean()
    S = np.cov(np.vstack([a, b]), ddof=1)
    saa, sab, sbb = S[0, 0], S[0, 1], S[1, 1]
    k = tq ** 2 / n
    A = ma ** 2 - k * saa
    B = -2 * (ma * mb - k * sab)
    C = mb ** 2 - k * sbb
    disc = B * B - 4 * A * C
    assert A > 0 and disc > 0
    r = np.sort(np.roots([A, B, C]).real)
    return r[0], r[1]


def l2(maps, mask):
    arr = np.stack([np.asarray(m, float).reshape(144, 2, 144, 2).sum(axis=(1, 3)) for m in maps])
    se = arr.std(0, ddof=1) / math.sqrt(len(arr))
    return 100 * math.sqrt((se[mask] ** 2).sum()) / math.sqrt((arr.mean(0)[mask] ** 2).sum())


def tost_power(n, sd_rel, true_rel=0.0, margin=0.05, alpha=0.05):
    """配对 TOST 的精确功率（差的单位为 legacy 均值的比例；按差的正态近似与非中心 t）。"""
    df = n - 1
    tc = stats.t.ppf(1 - alpha, df)
    se = sd_rel / math.sqrt(n)
    # P(t_L > tc 且 t_U > tc)；用二元非中心 t 的数值积分：对样本 sd 积分
    s = np.linspace(1e-6, 6, 4001)  # s/σ 的网格
    dens = stats.chi.pdf(s * math.sqrt(df), df) * math.sqrt(df)
    # 给定 s，均值 m ~ N(true, se²)，通过条件为 true−? ：m − (−margin) > tc·se·s 且 margin − m > tc·se·s
    lo = -margin + tc * se * s
    hi = margin - tc * se * s
    p = np.clip(stats.norm.cdf((hi - true_rel) / se) - stats.norm.cdf((lo - true_rel) / se), 0, None)
    return float(np.trapezoid(p * dens, s))


def main():
    t95 = stats.t.ppf(0.95, 11)
    t975 = stats.t.ppf(0.975, 11)
    tb = stats.t.ppf(1 - 0.05 / 36, 11)
    add("Bonferroni 区间 t（df=11，双侧 1−0.05/18）", 3.8335, round(tb, 4), 5e-5)
    add("TOST 临界值 t0.95,11", 1.796, round(t95, 4), 5e-4)
    rep_groups = {(r["snapshot"], int(r["seed"])): r for r in read_csv(D / "逐组功率.csv")}
    rep_reg = {(r["snapshot"], r["region"]): r for r in read_csv(D / "逐快照结果.csv")}
    rep_eff = {(r["snapshot"], r["region"]): r for r in read_csv(D / "L2与效率.csv")}
    rep_int = {(r["snapshot"], int(r["seed"])): r for r in read_csv(D / "完整性核对.csv")}
    report = {  # 报告 §3 主表（舍入值）
        "S1": (6.5404e-7, 6.4986e-7, -0.64, -2.77, 1.50, 3.64, 4.75, 1.9e-3, 3.0e-4),
        "S2": (6.2658e-7, 6.2529e-7, -0.21, -1.95, 1.54, 5.13, 5.16, 1.7e-4, 1.6e-4),
        "S3": (6.4398e-7, 6.4461e-7, 0.10, -1.39, 1.59, 6.16, 5.83, 3.5e-5, 5.7e-5),
        "S4": (6.4363e-7, 6.5573e-7, 1.88, 0.63, 3.13, 9.86, 4.39, 4.3e-7, 5.4e-4),
        "S5": (6.5360e-7, 6.5008e-7, -0.54, -1.72, 0.65, 7.39, 7.56, 6.9e-6, 5.6e-6),
        "S6": (6.1912e-7, 6.2228e-7, 0.51, -1.41, 2.43, 5.28, 4.11, 1.3e-4, 8.6e-4),
    }
    sens_rep = {  # 报告 §3 敏感性表
        "S1": (0.972, 1.014, 3.21, 4.12, 2.80, 0.84, 66, 0.5, 3.4, 5.48, 6.76),
        "S2": (0.981, 1.016, 4.59, 3.36, 2.94, 0.72, 105, 2.1, 4.7, 5.77, 5.97),
        "S3": (0.986, 1.016, 5.25, 2.88, 2.89, 0.88, 122, 2.4, 5.3, 6.20, 5.72),
        "S4": (1.006, 1.032, 3.91, 2.41, 2.85, 0.95, 67, 0.4, 3.1, 8.47, 3.70),
        "S5": (0.984, 1.007, 6.70, 2.29, 2.84, 0.97, 76, 0.6, 3.8, 5.52, 6.55),
        "S6": (0.986, 1.025, 3.64, 3.70, 2.97, 0.50, 73, 1.1, 3.7, 6.54, 5.11),
    }
    sec_rep = {  # 报告 §4 全窗、0.55 mm（差、95%、Bonferroni）
        "S1": ((-0.15, -1.70, 1.41, -2.86, 2.56), (-0.26, -7.22, 6.70, -12.38, 11.86)),
        "S2": ((-0.44, -1.88, 1.00, -2.95, 2.07), (2.91, -4.83, 10.65, -10.58, 16.40)),
        "S3": ((-0.61, -1.13, -0.09, -1.52, 0.30), (0.91, -7.53, 9.35, -13.79, 15.61)),
        "S4": ((0.18, -1.20, 1.55, -2.21, 2.57), (3.27, -5.66, 12.21, -12.29, 18.84)),
        "S5": ((-0.05, -1.28, 1.19, -2.20, 2.10), (1.40, -5.67, 8.46, -10.91, 13.70)),
        "S6": ((-0.03, -0.93, 0.86, -1.60, 1.53), (-2.18, -10.43, 6.07, -16.54, 12.18)),
    }
    bonf3_rep = {"S1": (-5.20, 3.92), "S2": (-3.92, 3.51), "S3": (-3.08, 3.28), "S4": (-0.79, 4.55),
                 "S5": (-3.07, 1.99), "S6": (-3.58, 4.60)}
    l2_rep = {"S1": (86.82, 86.55, 43.79, 43.66, 150.4, 75.8, 1.004, 0.998, 0.998),
              "S2": (87.83, 86.59, 22.81, 20.90, 152.1, 39.5, 0.983, 0.955, 0.825),
              "S3": (86.95, 86.54, 55.26, 54.80, 150.6, 95.7, 0.997, 0.988, 0.981),
              "S4": (82.13, 81.17, 54.01, 53.34, 142.3, 93.6, 1.001, 0.977, 0.976),
              "S5": (86.56, 85.94, 54.08, 54.14, 149.9, 93.7, 1.028, 1.014, 1.030),
              "S6": (86.32, 85.45, 45.79, 44.72, 149.5, 79.3, 0.972, 0.952, 0.927)}
    u = -12 + (np.arange(144) + 0.5) * (24 / 144)
    XX, YY = np.meshgrid(u, u)
    masks = {"全窗": np.ones((144, 144), bool), "中心": (np.abs(XX) <= 3) & (np.abs(YY) <= 3)}

    all_ok = True
    tot_ord = 0
    bk_max, cl_lo, cl_hi = 0.0, 0.0, -1.0
    pass_count = 0
    bonf_all_contain = True
    unadj = []
    cpu_leg, cpu_r3t, ratios_cpu = [], [], []
    eta_all = {"全窗": [], "中心": []}
    sd055_group, sd055_parent = [], []
    ord3 = {}
    for s in PROTO["snapshots"]:
        sid = s["id"]
        leg, r3 = [], []
        for seed in s["mc_seeds"]:
            leg.append(load("legacy", s, seed))
            r3.append(load("r3t", s, seed))
        n = len(leg)
        # ---- 完整性
        ok_state = ok_ord = True
        n_ord, ord_in3 = 0, []
        for seed, a, b in zip(s["mc_seeds"], leg, r3):
            st = all(same_bytes(a[k], b[k]) for k in ("order", "status", "position_m", "direction", "length_m"))
            Ea, Eb = np.asarray(a["events"]), np.asarray(b["events"])
            oa, ob = Ea[Ea[:, 2] != 2], Eb[Eb[:, 2] != 2]
            so = same_bytes(oa, ob)
            ok_state &= st
            ok_ord &= so
            n_ord += oa.shape[0]
            in3 = oa[oa[:, 19] > 0]
            ord_in3 += [float(w) for w in in3[:, 17]]
            bka, ta = bookkeeping(a)
            bkb, tb_ = bookkeeping(b)
            bk_max = max(bk_max, bka, bkb)
            for g in (a, b):
                c = float(g["closure_rel"].ravel()[0])
                cl_lo = min(cl_lo, c)
                cl_hi = max(cl_hi, c)
            ri = rep_int[(sid, seed)]
            assert int(ri["ordinary_events"]) == oa.shape[0]
            # 组总量：事件求和与 score_w 求和相同
            assert np.allclose(ta, np.asarray(a["score_w"]).sum(0), rtol=1e-12, atol=0)
        tot_ord += n_ord
        all_ok &= add(f"{sid} 父包末态逐位相同（12 组）", "True", str(ok_state), "", ok_state)
        all_ok &= add(f"{sid} 普通命中逐位相同（12 组，共 {n_ord} 条）", "True", str(ok_ord), "", ok_ord)
        A = np.stack([np.asarray(g["score_w"], float).sum(0) for g in leg])
        B = np.stack([np.asarray(g["score_w"], float).sum(0) for g in r3])
        # 与 逐组功率.csv 逐组比对
        worst = 0.0
        for i, seed in enumerate(s["mc_seeds"]):
            rg = rep_groups[(sid, seed)]
            for j, (cl, cr) in enumerate((("legacy_window_W", "r3t_window_W"), ("legacy_3mm_W", "r3t_3mm_W"),
                                          ("legacy_055mm_W", "r3t_055mm_W"))):
                worst = max(worst, abs(A[i, j] / float(rg[cl]) - 1), abs(B[i, j] / float(rg[cr]) - 1))
        add(f"{sid} 逐组功率.csv 72 个组总量（相对差最大）", 0, f"{worst:.2e}", 1e-12)
        # ---- 主终点与次要区域
        for j, reg in enumerate(REG):
            a, b = A[:, j], B[:, j]
            d = b - a
            m = a.mean()
            se = d.std(ddof=1) / math.sqrt(n)
            rel = 100 * d.mean() / m
            ci90 = (100 * (d.mean() - t95 * se) / m, 100 * (d.mean() + t95 * se) / m)
            ci95 = (100 * (d.mean() - t975 * se) / m, 100 * (d.mean() + t975 * se) / m)
            bon = (100 * (d.mean() - tb * se) / m, 100 * (d.mean() + tb * se) / m)
            Lc, Uc = b - 0.95 * a, 1.05 * a - b
            tl = Lc.mean() / (Lc.std(ddof=1) / math.sqrt(n))
            tu = Uc.mean() / (Uc.std(ddof=1) / math.sqrt(n))
            pl, pu = stats.t.sf(tl, n - 1), stats.t.sf(tu, n - 1)
            rr = rep_reg[(sid, reg)]
            for key, val in (("diff_pct", rel), ("ci95_lo_pct", ci95[0]), ("ci95_hi_pct", ci95[1]),
                             ("bonf_lo_pct", bon[0]), ("bonf_hi_pct", bon[1]), ("t_lower", tl), ("t_upper", tu),
                             ("ci90_lo_pct", ci90[0]), ("ci90_hi_pct", ci90[1])):
                if abs(val - float(rr[key])) > 1e-9 * max(1, abs(val)):
                    all_ok = False
                    print("BAD csv", sid, reg, key, val, rr[key])
            contains = bon[0] <= 0 <= bon[1]
            bonf_all_contain &= contains
            if not (ci95[0] <= 0 <= ci95[1]):
                unadj.append(f"{sid} {reg} {rel:+.2f}%")
            if reg == "R3mm":
                rp = report[sid]
                add(f"{sid} 3 mm legacy 12 组均值 (W)", rp[0], f"{m:.5g}", 5e-11)
                add(f"{sid} 3 mm R3-T 12 组均值 (W)", rp[1], f"{b.mean():.5g}", 5e-11)
                add(f"{sid} 3 mm 配对差 (%)", rp[2], round(rel, 2), 0.005)
                add(f"{sid} 3 mm 90% 区间下限 (%)", rp[3], round(ci90[0], 2), 0.005)
                add(f"{sid} 3 mm 90% 区间上限 (%)", rp[4], round(ci90[1], 2), 0.005)
                add(f"{sid} TOST t 下", rp[5], round(tl, 2), 0.005)
                add(f"{sid} TOST t 上", rp[6], round(tu, 2), 0.005)
                add(f"{sid} TOST p 下", rp[7], f"{pl:.2g}", rp[7] * 0.051)
                add(f"{sid} TOST p 上", rp[8], f"{pu:.2g}", rp[8] * 0.051)
                passed = tl > t95 and tu > t95
                pass_count += passed
                f_lo, f_hi = fieller(a, b, t95)
                add(f"{sid} Fieller 90% 比值区间 ⊂ [0.95, 1.05]（与 TOST 判定一致）", "通过" if passed else "未通过",
                    f"[{f_lo:.4f}, {f_hi:.4f}]", "", (0.95 < f_lo and f_hi < 1.05) == passed)
                add(f"{sid} 3 mm Bonferroni 区间下限 (%)", bonf3_rep[sid][0], round(bon[0], 2), 0.005)
                add(f"{sid} 3 mm Bonferroni 区间上限 (%)", bonf3_rep[sid][1], round(bon[1], 2), 0.005)
                # 敏感性
                sr = sens_rep[sid]
                lr = np.log(b / a)
                hw = t95 * lr.std(ddof=1) / math.sqrt(n)
                add(f"{sid} 对数比值 90% 区间下限", sr[0], round(math.exp(lr.mean() - hw), 3), 0.0005)
                add(f"{sid} 对数比值 90% 区间上限", sr[1], round(math.exp(lr.mean() + hw), 3), 0.0005)
                loo = []
                for k in range(n):
                    idx = np.arange(n) != k
                    lc, uc = Lc[idx], Uc[idx]
                    loo.append(min(lc.mean() / (lc.std(ddof=1) / math.sqrt(n - 1)),
                                   uc.mean() / (uc.std(ddof=1) / math.sqrt(n - 1))))
                add(f"{sid} 留一组最小 t（临界 t0.95,10={stats.t.ppf(0.95, 10):.3f}）", sr[2], round(min(loo), 2), 0.005)
                add(f"{sid} 组间 σ_diff (%)", sr[3], round(100 * d.std(ddof=1) / m, 2), 0.005)
                pa = np.concatenate([per_parent(g, 1) for g in leg])
                pb = np.concatenate([per_parent(g, 1) for g in r3])
                dd = pb - pa
                add(f"{sid} 逐父包 σ_diff (%)", sr[4], round(100 * math.sqrt(NP) * dd.std(ddof=1) / m, 2), 0.005)
                add(f"{sid} 组总量相关", sr[5], round(np.corrcoef(a, b)[0, 1], 2), 0.005)
                kurt = float(np.mean((dd - dd.mean()) ** 4) / np.mean((dd - dd.mean()) ** 2) ** 2)
                add(f"{sid} 逐父包峰度（Pearson）", sr[6], round(kurt), 0.5)
                sq = np.sort(dd ** 2)[::-1]
                add(f"{sid} 最大 1 个父包占差方差 (%)", sr[7], round(100 * sq[0] / sq.sum(), 1), 0.05)
                add(f"{sid} 最大 10 个父包占差方差 (%)", sr[8], round(100 * sq[:10].sum() / sq.sum(), 1), 0.05)
                lp, up = pb - 0.95 * pa, 1.05 * pa - pb
                tlp = lp.sum() / n / (math.sqrt(NP) * lp.std(ddof=1) / math.sqrt(n))
                tup = up.sum() / n / (math.sqrt(NP) * up.std(ddof=1) / math.sqrt(n))
                add(f"{sid} 逐父包方差下 TOST t 下", sr[9], round(tlp, 2), 0.005)
                add(f"{sid} 逐父包方差下 TOST t 上", sr[10], round(tup, 2), 0.005)
                n_in3 = len(ord_in3)
                ord3[sid] = (n_in3, ord_in3, m)
            else:
                k = 0 if reg == "window" else 1
                sv = sec_rep[sid][k]
                lab = "全窗" if reg == "window" else "0.55 mm"
                for name, rv, cv in (("差", sv[0], rel), ("95% 下", sv[1], ci95[0]), ("95% 上", sv[2], ci95[1]),
                                     ("Bonferroni 下", sv[3], bon[0]), ("Bonferroni 上", sv[4], bon[1])):
                    add(f"{sid} {lab} {name} (%)", rv, round(cv, 2), 0.005)
                if reg == "R055mm":
                    sd055_group.append(100 * d.std(ddof=1) / m)
                    pa = np.concatenate([per_parent(g, 2) for g in leg])
                    pb = np.concatenate([per_parent(g, 2) for g in r3])
                    sd055_parent.append(100 * math.sqrt(NP) * (pb - pa).std(ddof=1) / m)
                if reg == "window" and sid == "S3":
                    pa = np.concatenate([per_parent(g, 0) for g in leg])
                    pb = np.concatenate([per_parent(g, 0) for g in r3])
                    dd = pb - pa
                    sp = math.sqrt(NP) * dd.std(ddof=1) / math.sqrt(n)
                    add("S3 全窗 逐父包方差折算 σ_diff (%)", 2.05, round(100 * math.sqrt(NP) * dd.std(ddof=1) / m, 2), 0.005)
                    kurt = float(np.mean((dd - dd.mean()) ** 4) / np.mean((dd - dd.mean()) ** 2) ** 2)
                    add("S3 全窗 逐父包峰度", 320, round(kurt), 0.5)
                    add("S3 全窗 逐父包 95% 区间下限 (%)", -1.77, round(100 * (d.mean() - 1.96 * sp) / m, 2), 0.005)
                    add("S3 全窗 逐父包 95% 区间上限 (%)", 0.55, round(100 * (d.mean() + 1.96 * sp) / m, 2), 0.005)
                    add("S3 全窗 逐父包 z", -1.03, round(d.mean() / sp, 2), 0.005)
        if sid == "S4":
            pa = np.concatenate([per_parent(g, 1) for g in leg])
            pb = np.concatenate([per_parent(g, 1) for g in r3])
            dd = pb - pa
            m = A[:, 1].mean()
            sp = math.sqrt(NP) * dd.std(ddof=1) / math.sqrt(n)
            add("S4 3 mm 逐父包 95% 区间下限 (%)", 0.27, round(100 * (dd.sum() / n - 1.96 * sp) / m, 2), 0.005)
            add("S4 3 mm 逐父包 95% 区间上限 (%)", 3.49, round(100 * (dd.sum() / n + 1.96 * sp) / m, 2), 0.005)
            z = dd.sum() / n / sp
            add("S4 3 mm 逐父包 z", 2.29, round(z, 2), 0.005, note=f"双侧 p={2 * stats.norm.sf(abs(z)):.3f}")
            for lab, sel, rv in (("一阶", lambda E: (E[:, 2] == 2) & (E[:, 1] == 1), 1.86),
                                 ("二阶及以上", lambda E: (E[:, 2] == 2) & (E[:, 1] >= 2), 0.02)):
                qa = np.concatenate([per_parent(g, 1, sel) for g in leg])
                qb = np.concatenate([per_parent(g, 1, sel) for g in r3])
                add(f"S4 3 mm 配对差中 {lab} 条件连接部分 (%)", rv, round(100 * (qb - qa).sum() / n / m, 2), 0.005)
        # ---- L2 与效率
        ca = np.array([float(g["cpu_s"].ravel()[0]) for g in leg])
        cb = np.array([float(g["cpu_s"].ravel()[0]) for g in r3])
        cpu_leg.append(ca.mean())
        cpu_r3t.append(cb.mean())
        cr = cb.mean() / ca.mean()
        ratios_cpu.append(cr)
        lr_ = l2_rep[sid]
        vals = {}
        for name, mask in masks.items():
            la = l2([g["map_w"] for g in leg], mask)
            lb = l2([g["map_w"] for g in r3], mask)
            vals[name] = (la, lb, la * math.sqrt(n / 4), (lb / la) ** 2 * cr)
            eta_all[name].append((lb / la) ** 2 * cr)
        for name, rv, cv in (("全窗 L2 legacy (%)", lr_[0], vals["全窗"][0]), ("全窗 L2 R3-T (%)", lr_[1], vals["全窗"][1]),
                             ("中心 L2 legacy (%)", lr_[2], vals["中心"][0]), ("中心 L2 R3-T (%)", lr_[3], vals["中心"][1]),
                             ("全窗 L2 折算 4 组 (%)", lr_[4], vals["全窗"][2]), ("中心 L2 折算 4 组 (%)", lr_[5], vals["中心"][2])):
            add(f"{sid} {name}", rv, round(cv, 2 if "折算" not in name else 1), 0.005 if "折算" not in name else 0.05)
        add(f"{sid} CPU 比 R3-T/legacy", lr_[6], round(cr, 3), 0.0005)
        add(f"{sid} 等 CPU 方差比 全窗", lr_[7], round(vals["全窗"][3], 3), 0.0005)
        add(f"{sid} 等 CPU 方差比 中心", lr_[8], round(vals["中心"][3], 3), 0.0005)
        del leg, r3

    add("6 个快照 TOST 全部通过", 6, pass_count, 0)
    add("18 个 Bonferroni 区间都含 0", "True", str(bonf_all_contain), "", bonf_all_contain)
    add("未调整 95% 区间不含 0 的格子", "S3 全窗 −0.61%；S4 3 mm +1.88%", "；".join(unadj), "",
        len(unadj) == 2 and unadj[0].startswith("S3 window") and unadj[1].startswith("S4 R3mm"))
    add("普通命中总条数（72 组）", 126, tot_ord, 0)
    add("记账最大差 (W) ≤ 5.3e-23", 5.29e-23, f"{bk_max:.3g}", 0, bk_max <= 5.3e-23)
    add("closure_rel 范围", "−5.7e-15 至 −2.3e-15", f"{cl_lo:.2g} 至 {cl_hi:.2g}", "",
        -5.7e-15 <= cl_lo and cl_hi <= -2.3e-15 + 5e-17)
    add("CPU 每组均值 legacy 范围 (s)", "2.41–2.83", f"{min(cpu_leg):.2f}–{max(cpu_leg):.2f}", "",
        f"{min(cpu_leg):.2f}–{max(cpu_leg):.2f}" == "2.41–2.83")
    add("CPU 每组均值 R3-T 范围 (s)", "2.37–2.91", f"{min(cpu_r3t):.2f}–{max(cpu_r3t):.2f}", "",
        f"{min(cpu_r3t):.2f}–{max(cpu_r3t):.2f}" == "2.37–2.91")
    add("等 CPU 方差比 全窗 范围", "0.95–1.01", f"{min(eta_all['全窗']):.2f}–{max(eta_all['全窗']):.2f}", "",
        f"{min(eta_all['全窗']):.2f}–{max(eta_all['全窗']):.2f}" == "0.95–1.01")
    add("等 CPU 方差比 中心 范围", "0.83–1.03", f"{min(eta_all['中心']):.2f}–{max(eta_all['中心']):.2f}", "",
        f"{min(eta_all['中心']):.2f}–{max(eta_all['中心']):.2f}" == "0.83–1.03")
    # 普通命中落入 3 mm
    got = {sid: v[0] for sid, v in ord3.items()}
    add("普通命中落入 3 mm 的快照与条数", "S1、S3、S4、S5 各 1 条", str(got), "",
        got == {"S1": 1, "S2": 0, "S3": 1, "S4": 1, "S5": 1, "S6": 0})
    ws = [w for v in ord3.values() for w in v[1]]
    shares = [100 * w / 12 / v[2] for v in ord3.values() for w in v[1]]
    add("落入 3 mm 的普通命中权重 (W) 与占该快照 12 组均值 (%)", "1.24e-7 W，约 1.6%",
        f"{min(ws):.3g}–{max(ws):.3g} W，{min(shares):.2f}–{max(shares):.2f}%", "",
        abs(min(ws) - 1.24e-7) < 0.01e-7 and abs(max(ws) - 1.24e-7) < 0.01e-7 and 1.5 <= min(shares) and max(shares) <= 1.7)
    # 0.55 mm 所需组数
    add("0.55 mm 组间 σ 范围 (%)", "10.95–14.07", f"{min(sd055_group):.2f}–{max(sd055_group):.2f}", "",
        f"{min(sd055_group):.2f}–{max(sd055_group):.2f}" == "10.95–14.07")
    add("0.55 mm 逐父包 σ 范围 (%)", "11.24–12.25", f"{min(sd055_parent):.2f}–{max(sd055_parent):.2f}", "",
        f"{min(sd055_parent):.2f}–{max(sd055_parent):.2f}" == "11.24–12.25")

    def need(sd, power):
        for nn in range(4, 400):
            if tost_power(nn, sd / 100) >= power:
                return nn
    n80 = (need(min(sd055_parent), 0.8), need(max(sd055_parent), 0.8))
    n90 = (need(min(sd055_parent), 0.9), need(max(sd055_parent), 0.9))
    n80g = need(max(sd055_group), 0.8)
    add("0.55 mm ±5% TOST 功率 80% 所需组数（逐父包 σ）", "45–53", f"{n80[0]}–{n80[1]}", "",
        abs(n80[0] - 45) <= 2 and abs(n80[1] - 53) <= 2, "精确非中心 t（对样本 sd 积分），真差 0")
    add("0.55 mm ±5% TOST 功率 90% 所需组数（逐父包 σ）", "57–67", f"{n90[0]}–{n90[1]}", "",
        abs(n90[0] - 57) <= 2 and abs(n90[1] - 67) <= 2)
    add("0.55 mm 按组间 σ 上限 80% 功率所需组数", "约 70", f"{n80g}", "", abs(n80g - 70) <= 5)
    # 判定.json 摘要
    add("判定.json verdict", "pass", VERDICT["verdict"], "", VERDICT["verdict"] == "pass" and pass_count == 6 and all_ok)
    with open(OUT / "01_R3T_重算核对表.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(ROWS[0].keys()))
        w.writeheader()
        w.writerows(ROWS)
    nbad = sum(r["result"] != "一致" for r in ROWS)
    print(f"T1 DONE rows={len(ROWS)} not_ok={nbad} csv_fields_all_match={all_ok}")


if __name__ == "__main__":
    main()
