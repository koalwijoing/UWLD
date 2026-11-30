"""R3 接管检查：基于现有 4 组配对 MC 的功率等效统计、样本量与 CPU 预算（只读）。

数据：阶段六 legacy 与 R3 v2（缓存标签 78db505fe7d5507e）在 638000 第 1 帧的 4 个配对 MC 组。
每个 MAT 逐个核对 SHA256。功率按光子级（score_w：真实曲线落点，方窗/精确圆孔）计算，
同时给出 288 像素中心掩膜口径（与 R3 补修报告的 r3_v2_frame1_analyze.py 相同）作对照。
组内 8192 个父包独立同分布，因此除组间 3 自由度估计外，另用逐父包方差估计组总量方差。
"""
from pathlib import Path
import csv
import hashlib
import json
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RES = HERE.parent
S6 = RES / "阶段六_逐路径动态CIR原型_20261130"
R3 = RES / "动态散射_R3_估计器验证"
TAG = "78db505fe7d5507e"
SEEDS = (681001, 681002, 681003, 681004)
N_PARENT = 8192
REGIONS = ("window", "R3mm", "R055mm")
MARGIN = 0.05
ALPHA = 0.05


def manifest(path, key_prefix=""):
    with path.open(encoding="utf-8-sig", newline="") as f:
        return {key_prefix + r["file"].replace("\\", "/"): r["sha256"].lower() for r in csv.DictReader(f)}


def verified_load(path, index, key, names):
    h = hashlib.sha256(path.read_bytes()).hexdigest()
    assert h == index[key], (path, h, index[key])
    return loadmat(path, variable_names=names)


def pixel_masks():
    grid = 288
    dx = 24.0 / grid
    c = -12.0 + (np.arange(grid) + 0.5) * dx
    X, Y = np.meshgrid(c, c)
    return (X * X + Y * Y) <= 9.0, (X * X + Y * Y) <= 0.55 ** 2


def load_design(kind, frame=1, wave=638000):
    idx6 = manifest(S6 / "SHA256.csv")
    idx3 = manifest(R3 / "原始数据位置与SHA256.csv")
    m3, m055 = pixel_masks()
    groups = []
    for seed in SEEDS:
        if kind == "legacy":
            name = f"legacy_{wave}_{frame:03d}_{seed}.mat"
            d = verified_load(S6 / "原始" / name, idx6, "原始/" + name, ["score_w", "map_w", "cpu_s"])
        elif kind == "r3v2":
            name = f"r3v2_{TAG}_{wave}_{frame:03d}_{seed}.mat"
            d = verified_load(R3 / "原始" / name, idx3, name, ["score_w", "map_w", "cpu_s", "closure_rel"])
        else:
            name = f"r3_{wave}_{frame:03d}_{seed}.mat"
            d = verified_load(R3 / "原始" / name, idx3, name, ["score_w", "map_w", "cpu_s", "closure_rel"])
        s = np.asarray(d["score_w"], float)
        assert s.shape == (N_PARENT, 3), s.shape
        mp = np.asarray(d["map_w"], float)
        groups.append(dict(name=name, parent=s, total=s.sum(0),
                           pixel=np.array([mp.sum(), mp[m3].sum(), mp[m055].sum()]),
                           cpu=float(np.asarray(d["cpu_s"]).ravel()[0])))
    return groups


def tost_power(n, mu_l, sd_l, mu_u, sd_u, alpha=ALPHA):
    """配对 TOST（两个单侧 t 检验）功率下界，非中心 t 近似。sd_* 为单组总量的标准差。"""
    df = n - 1
    t = stats.t.ppf(1 - alpha, df)
    b1 = stats.nct.cdf(t, df, mu_l * np.sqrt(n) / sd_l)
    b2 = stats.nct.cdf(t, df, mu_u * np.sqrt(n) / sd_u)
    return max(0.0, 1 - b1 - b2)


def min_n(target, mu_l, sd_l, mu_u, sd_u, nmax=20000):
    if mu_l <= 0 or mu_u <= 0:
        return None
    for n in range(3, nmax + 1):
        if tost_power(n, mu_l, sd_l, mu_u, sd_u) >= target:
            return n
    return None


def run():
    leg = load_design("legacy")
    new = load_design("r3v2")
    A = np.stack([g["total"] for g in leg])          # 4×3，W
    B = np.stack([g["total"] for g in new])
    Ap = np.stack([g["pixel"] for g in leg])
    Bp = np.stack([g["pixel"] for g in new])
    cpu_leg = np.array([g["cpu"] for g in leg])
    cpu_new = np.array([g["cpu"] for g in new])
    n = len(SEEDS)
    t975, t95 = stats.t.ppf(0.975, n - 1), stats.t.ppf(0.95, n - 1)
    rows, size_rows = [], []
    # 逐父包配对差（同父包编号共享前缀随机流）
    Pa = np.concatenate([g["parent"] for g in leg])   # 32768×3
    Pb = np.concatenate([g["parent"] for g in new])
    rng = np.random.default_rng(20261130)
    for j, reg in enumerate(REGIONS):
        a, b = A[:, j], B[:, j]
        d = b - a
        mean_a = a.mean()
        se_d = d.std(ddof=1) / np.sqrt(n)
        ci = (d.mean() - t975 * se_d, d.mean() + t975 * se_d)
        lower, upper = b - (1 - MARGIN) * a, (1 + MARGIN) * a - b
        tost90 = min(lower.mean() - t95 * lower.std(ddof=1) / np.sqrt(n),
                     upper.mean() - t95 * upper.std(ddof=1) / np.sqrt(n)) > 0
        # 组间（3 自由度）标准差
        sd_l_g, sd_u_g = lower.std(ddof=1), upper.std(ddof=1)
        sd_d_g = d.std(ddof=1)
        # 逐父包：组总量方差 = N·Var(父包)
        pa, pb = Pa[:, j], Pb[:, j]
        pd_ = pb - pa
        pl, pu = pb - (1 - MARGIN) * pa, (1 + MARGIN) * pa - pb
        sd_d_p = np.sqrt(N_PARENT) * pd_.std(ddof=1)
        sd_l_p = np.sqrt(N_PARENT) * pl.std(ddof=1)
        sd_u_p = np.sqrt(N_PARENT) * pu.std(ddof=1)
        sd_a_p = np.sqrt(N_PARENT) * pa.std(ddof=1)
        sd_b_p = np.sqrt(N_PARENT) * pb.std(ddof=1)
        rho_p = np.corrcoef(pa, pb)[0, 1]
        # 父包自助法：组总量差标准差的 95% 区间与重尾诊断
        boot = np.empty(2000)
        for k in range(boot.size):
            ix = rng.integers(0, pd_.size, pd_.size)
            boot[k] = np.sqrt(N_PARENT) * pd_[ix].std(ddof=1)
        sq = np.sort(pd_ ** 2)[::-1]
        top10 = sq[:10].sum() / sq.sum()
        top1 = sq[0] / sq.sum()
        kurt = stats.kurtosis(pd_, fisher=False)
        # 组间 SD 的卡方上界（3 自由度）
        f80 = np.sqrt((n - 1) / stats.chi2.ppf(0.20, n - 1))
        f95 = np.sqrt((n - 1) / stats.chi2.ppf(0.05, n - 1))
        rows.append(dict(
            region=reg, legacy_W=mean_a, r3v2_W=b.mean(), diff_W=d.mean(), diff_pct=100 * d.mean() / mean_a,
            ci95_lo_pct=100 * ci[0] / mean_a, ci95_hi_pct=100 * ci[1] / mean_a,
            tost90_pass_5pct=bool(tost90),
            sd_legacy_group_pct=100 * a.std(ddof=1) / mean_a, sd_r3v2_group_pct=100 * b.std(ddof=1) / mean_a,
            corr_group=np.corrcoef(a, b)[0, 1], sd_diff_group_pct=100 * sd_d_g / mean_a,
            sd_diff_group_ucl80_pct=100 * f80 * sd_d_g / mean_a, sd_diff_group_ucl95_pct=100 * f95 * sd_d_g / mean_a,
            sd_legacy_parent_pct=100 * sd_a_p / mean_a, sd_r3v2_parent_pct=100 * sd_b_p / mean_a,
            corr_parent=rho_p, sd_diff_parent_pct=100 * sd_d_p / mean_a,
            sd_diff_parent_boot95_lo_pct=100 * np.quantile(boot, .025) / mean_a,
            sd_diff_parent_boot95_hi_pct=100 * np.quantile(boot, .975) / mean_a,
            parent_kurtosis=kurt, top1_parent_var_share=top1, top10_parent_var_share=top10,
            pixel_legacy_W=Ap[:, j].mean(), pixel_r3v2_W=Bp[:, j].mean(),
            pixel_vs_photon_legacy_pct=100 * (Ap[:, j].mean() / mean_a - 1)))
        # 样本量：δ=0 与 δ=观测值；σ 取组间点估计 / 组间 80%、95% 上界 / 逐父包点估计 / 逐父包自助 97.5% 上界
        sigma_sets = {
            "group_point": (sd_l_g, sd_u_g),
            "group_ucl80": (f80 * sd_l_g, f80 * sd_u_g),
            "group_ucl95": (f95 * sd_l_g, f95 * sd_u_g),
            "parent_point": (sd_l_p, sd_u_p),
            "parent_boot_hi": (sd_l_p * np.quantile(boot, .975) / sd_d_p, sd_u_p * np.quantile(boot, .975) / sd_d_p),
        }
        for delta_name, delta in (("delta0", 0.0), ("delta_obs", d.mean())):
            mu_b = mean_a
            mu_c = mu_b + delta
            mu_l, mu_u = mu_c - (1 - MARGIN) * mu_b, (1 + MARGIN) * mu_b - mu_c
            for sname, (sl, su) in sigma_sets.items():
                for target in (0.8, 0.9):
                    m = min_n(target, mu_l, sl, mu_u, su)
                    size_rows.append(dict(region=reg, delta=delta_name, delta_pct=100 * delta / mu_b,
                                          sigma_source=sname, sigma_diff_pct=100 * (sl + su) / 2 / mu_b,
                                          power=target, n_groups=m,
                                          power_at_8=tost_power(8, mu_l, sl, mu_u, su),
                                          power_at_16=tost_power(16, mu_l, sl, mu_u, su)))
    # 帧/种子相关性：同一 MC 种子跨快照的 legacy 组总量（证明 MC 噪声被共享，不能当独立样本）
    corr_rows = []
    idx6 = manifest(S6 / "SHA256.csv")
    tot = {}
    for wave in (638000, 638001, 638002):
        for frame in (1, 2, 51):
            vals = []
            for seed in SEEDS:
                name = f"legacy_{wave}_{frame:03d}_{seed}.mat"
                d = verified_load(S6 / "原始" / name, idx6, "原始/" + name, ["score_w"])
                vals.append(np.asarray(d["score_w"], float).sum(0))
            tot[(wave, frame)] = np.array(vals)
    base = tot[(638000, 1)]
    for key, v in tot.items():
        for j, reg in enumerate(REGIONS):
            corr_rows.append(dict(wave=key[0], frame=key[1], region=reg,
                                  corr_with_638000_f1=np.corrcoef(base[:, j], v[:, j])[0, 1],
                                  group_sd_pct=100 * v[:, j].std(ddof=1) / v[:, j].mean(),
                                  mean_W=v[:, j].mean()))
    # 输出
    def write(name, data):
        with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=list(data[0]))
            w.writeheader()
            w.writerows(data)
    write("功率配对统计.csv", rows)
    write("样本量估算.csv", size_rows)
    write("帧种子相关性.csv", corr_rows)
    cpu = dict(legacy_mean_s=cpu_leg.mean(), legacy_sd_s=cpu_leg.std(ddof=1),
               r3v2_mean_s=cpu_new.mean(), r3v2_sd_s=cpu_new.std(ddof=1),
               ratio=cpu_new.mean() / cpu_leg.mean(), paired_group_s=cpu_leg.mean() + cpu_new.mean())
    (HERE / "CPU计时.json").write_text(json.dumps(cpu, indent=1, ensure_ascii=False), encoding="utf-8")
    np.set_printoptions(linewidth=200)
    print("CPU", cpu)
    for r in rows:
        print({k: (round(v, 6) if isinstance(v, float) else v) for k, v in r.items()})
    for r in size_rows:
        if r["power"] == 0.8:
            print(r["region"], r["delta"], r["sigma_source"], "sigma%%=%.2f" % r["sigma_diff_pct"],
                  "n80=", r["n_groups"], "P(n=8)=%.3f P(n=16)=%.3f" % (r["power_at_8"], r["power_at_16"]))
    for r in corr_rows:
        if r["region"] == "R3mm":
            print(r)
    extra(leg, new, write)


def per_parent_order1(kind, region_col):
    """逐父包：只含一阶条件连接（分支 2、阶次 1）的功率。region_col 取 events 列 19/20/21（1 基）。"""
    idx6 = manifest(S6 / "SHA256.csv")
    idx3 = manifest(R3 / "原始数据位置与SHA256.csv")
    out = []
    for seed in SEEDS:
        if kind == "legacy":
            name = f"legacy_638000_001_{seed}.mat"
            d = verified_load(S6 / "原始" / name, idx6, "原始/" + name, ["events"])
        else:
            name = f"r3v2_{TAG}_638000_001_{seed}.mat"
            d = verified_load(R3 / "原始" / name, idx3, name, ["events"])
        E = np.asarray(d["events"], float)
        sel = (E[:, 2] == 2) & (E[:, 1] == 1) & (E[:, region_col - 1] == 1)
        s = np.zeros(N_PARENT)
        np.add.at(s, E[sel, 0].astype(int) - 1, E[sel, 17])
        out.append(s)
    return np.stack(out)   # 4×N


def extra(leg, new, write):
    # (a) 组内逐父包方差与组间离散的一致性
    rows = []
    for j, reg in enumerate(REGIONS):
        for kind, groups in (("legacy", leg), ("r3v2", new)):
            T = np.array([g["total"][j] for g in groups])
            within = np.array([np.sqrt(N_PARENT) * g["parent"][:, j].std(ddof=1) for g in groups])
            rows.append(dict(region=reg, design=kind, mean_W=T.mean(),
                             between_group_sd_pct=100 * T.std(ddof=1) / T.mean(),
                             within_parent_sd_pct_min=100 * within.min() / T.mean(),
                             within_parent_sd_pct_max=100 * within.max() / T.mean(),
                             ratio_between_over_within=T.std(ddof=1) / np.sqrt(np.mean(within ** 2))))
    write("组间与逐父包方差一致性.csv", rows)
    for r in rows:
        print("CONSIST", {k: (round(v, 5) if isinstance(v, float) else v) for k, v in r.items()})
    # (b) β=0 消融的配对差代理：一阶条件连接的碰撞点、入射方向、入段权重在两种设计中逐位相同，
    #     差别只来自末段方向提议。用它估计“只换末段提议”时的配对差标准差。
    prox = []
    for j, (reg, col) in enumerate(zip(REGIONS, (19, 20, 21))):
        a = per_parent_order1("legacy", col)
        b = per_parent_order1("r3v2", col)
        mean_a_all = np.mean([g["total"][j] for g in leg])
        d = (b - a).ravel()
        sd_total = np.sqrt(N_PARENT) * d.std(ddof=1)
        grp = (b - a).sum(1)
        sq = np.sort(d ** 2)[::-1]
        mu_l, mu_u = MARGIN * mean_a_all, MARGIN * mean_a_all
        n80 = min_n(0.8, mu_l, sd_total, mu_u, sd_total)
        n90 = min_n(0.9, mu_l, sd_total, mu_u, sd_total)
        sd_g = grp.std(ddof=1)
        f80 = np.sqrt(3 / stats.chi2.ppf(0.20, 3))
        f95 = np.sqrt(3 / stats.chi2.ppf(0.05, 3))
        dlt = grp.mean()
        n_g = {nm: min_n(0.8, mu_l, s, mu_u, s) for nm, s in
               (("g_point", sd_g), ("g_ucl80", f80 * sd_g), ("g_ucl95", f95 * sd_g))}
        n_obs = min_n(0.8, (dlt + MARGIN * mean_a_all), sd_total, (MARGIN * mean_a_all - dlt), sd_total)
        prox.append(dict(region=reg, order1_share_legacy=a.sum() / (4 * mean_a_all),
                         order1_mean_diff_pct=100 * grp.mean() / mean_a_all,
                         order1_group_diff_sd_pct=100 * grp.std(ddof=1) / mean_a_all,
                         order1_parent_diff_sd_pct=100 * sd_total / mean_a_all,
                         corr_parent=np.corrcoef(a.ravel(), b.ravel())[0, 1],
                         top1_share=sq[0] / sq.sum(), top10_share=sq[:10].sum() / sq.sum(),
                         n80_delta0=n80, n90_delta0=n90, n80_delta_obs_parent=n_obs,
                         n80_group_point=n_g["g_point"], n80_group_ucl80=n_g["g_ucl80"], n80_group_ucl95=n_g["g_ucl95"],
                         power_at_8=tost_power(8, mu_l, sd_total, mu_u, sd_total),
                         power_at_16=tost_power(16, mu_l, sd_total, mu_u, sd_total)))
    write("消融代理_一阶末段.csv", prox)
    for r in prox:
        print("PROXY", {k: (round(v, 5) if isinstance(v, float) else v) for k, v in r.items()})
    # (c) R3 v2 账本期望闭合（4 组）
    cl = []
    idx3 = manifest(R3 / "原始数据位置与SHA256.csv")
    for seed in SEEDS:
        name = f"r3v2_{TAG}_638000_001_{seed}.mat"
        cl.append(float(verified_load(R3 / "原始" / name, idx3, name, ["closure_rel"])["closure_rel"].ravel()[0]))
    cl = np.array(cl)
    hw = stats.t.ppf(0.975, 3) * cl.std(ddof=1) / 2
    print("CLOSURE r3v2 per-group %", np.round(100 * cl, 4), "mean %.4f%% ±%.4f pp (95%%)" % (100 * cl.mean(), 100 * hw))


if __name__ == "__main__":
    run()
