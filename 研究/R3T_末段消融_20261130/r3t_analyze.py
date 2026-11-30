"""R3-T 末段消融分析（按 冻结协议.json 执行）。

用法：python r3t_analyze.py stage1   只重估 3 mm 对比量的标准差，决定总组数 N，写 第一段决定.json；
                                       按协议不计算均值差、区间或等效结论。
      python r3t_analyze.py final    对全部 N 组做主终点 TOST、次要区间、L2 与效率、完整性复核，写判定。
原始 MAT 在写入清单后逐个核对 SHA256；清单不存在的文件拒绝读取。
"""
from pathlib import Path
import csv
import hashlib
import json
import sys
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RAW = HERE / "原始"
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
N_PARENT = 8192
REGIONS = ("window", "R3mm", "R055mm")
MARGIN = PROTO["primary_endpoint"]["margin"]
ALPHA = PROTO["primary_endpoint"]["alpha_one_sided"]


def tag():
    rows = list(csv.DictReader((HERE / "运行前源码指纹.csv").open(encoding="utf-8-sig")))
    digest = hashlib.sha256("|".join(r["sha256"] for r in rows).encode("utf-8")).hexdigest()
    return digest[:16]


def update_manifest():
    files = sorted(RAW.glob("*.mat"))
    path = HERE / "原始数据位置与SHA256.csv"
    with path.open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL)
        w.writerow(["file", "bytes", "sha256", "note"])
        for p in files:
            w.writerow([p.name, p.stat().st_size, hashlib.sha256(p.read_bytes()).hexdigest().upper(),
                        "local only; raw MAT not committed"])
    return {r["file"]: r["sha256"].lower() for r in csv.DictReader(path.open(encoding="utf-8-sig"))}


def load_group(index, design, seed, t):
    name = f"{design}_{t}_638000_001_{seed}.mat"
    p = RAW / name
    assert name in index, name
    assert hashlib.sha256(p.read_bytes()).hexdigest() == index[name], name
    return loadmat(p, variable_names=["events", "map_w", "score_w", "cpu_s", "wall_s", "closure_rel",
                                      "order", "status", "position_m", "direction", "length_m"])


def tost_power(n, mu_l, sd_l, mu_u, sd_u, alpha=ALPHA):
    df = n - 1
    tc = stats.t.ppf(1 - alpha, df)
    return max(0.0, 1 - stats.nct.cdf(tc, df, mu_l * np.sqrt(n) / sd_l) - stats.nct.cdf(tc, df, mu_u * np.sqrt(n) / sd_u))


def min_n(target, mu_l, sd_l, mu_u, sd_u, nmax=5000):
    for n in range(3, nmax + 1):
        if tost_power(n, mu_l, sd_l, mu_u, sd_u) >= target:
            return n
    return None


def integrity(a, b):
    same = all(np.array_equal(a[k], b[k]) for k in ("order", "status", "position_m", "direction", "length_m"))
    ea, eb = a["events"], b["events"]
    oa, ob = ea[ea[:, 2] != 2], eb[eb[:, 2] != 2]
    same_ord = oa.shape == ob.shape and np.array_equal(np.nan_to_num(oa, nan=-1e300), np.nan_to_num(ob, nan=-1e300))
    return same, same_ord, oa.shape[0]


def collect(seeds):
    t = tag()
    index = update_manifest()
    data = {"legacy": [], "r3t": []}
    checks = []
    for s in seeds:
        a = load_group(index, "legacy", s, t)
        b = load_group(index, "r3t", s, t)
        same, same_ord, n_ord = integrity(a, b)
        checks.append(dict(seed=s, final_state_identical=same, ordinary_identical=same_ord, ordinary_events=n_ord,
                           closure_legacy=float(a["closure_rel"].ravel()[0]), closure_r3t=float(b["closure_rel"].ravel()[0])))
        data["legacy"].append(a)
        data["r3t"].append(b)
    return t, data, checks


def totals(groups):
    return np.stack([np.asarray(g["score_w"], float).sum(0) for g in groups])


def stage1():
    seeds = PROTO["mc_seeds_stage1"]
    t, data, checks = collect(seeds)
    ok = all(c["final_state_identical"] and c["ordinary_identical"] for c in checks)
    A, B = totals(data["legacy"]), totals(data["r3t"])
    a, b = A[:, 1], B[:, 1]
    m = a.mean()
    s_l = np.std(b - (1 - MARGIN) * a, ddof=1)
    s_u = np.std((1 + MARGIN) * a - b, ddof=1)
    rule = PROTO["sample_size_rule"]
    n_req = min_n(rule["target_power"], MARGIN * m, s_l, MARGIN * m, s_u)
    N = min(48, max(rule["stage1_groups"], n_req if n_req is not None else 48))
    pool = PROTO["mc_seeds_stage2_pool"]
    decision = dict(tag=t, integrity_ok=ok, stage1_seeds=seeds, s_L_rel_pct=100 * s_l / m, s_U_rel_pct=100 * s_u / m,
                    n_required=n_req, N_final=N, stage2_seeds=pool[:N - len(seeds)],
                    note="按协议，第一段只用于重估标准差；未计算均值差、区间与等效结论。")
    (HERE / "第一段决定.json").write_text(json.dumps(decision, ensure_ascii=False, indent=1), encoding="utf-8")
    print("STAGE1 integrity_ok", ok, "s_L %.3f%% s_U %.3f%%" % (decision["s_L_rel_pct"], decision["s_U_rel_pct"]),
          "n_req", n_req, "N", N, "stage2_seeds", len(decision["stage2_seeds"]))
    for c in checks:
        print("CHECK", c)


def l2(maps, mask):
    arr = np.stack([np.asarray(m, float).reshape(144, 2, 144, 2).sum(axis=(1, 3)) for m in maps])
    mean = arr.mean(0)
    se = arr.std(0, ddof=1) / np.sqrt(len(arr))
    return 100 * np.linalg.norm(se[mask]) / np.linalg.norm(mean[mask])


def final():
    d1 = json.loads((HERE / "第一段决定.json").read_text(encoding="utf-8"))
    seeds = list(d1["stage1_seeds"]) + list(d1["stage2_seeds"])
    assert len(seeds) == d1["N_final"]
    t, data, checks = collect(seeds)
    ok = all(c["final_state_identical"] and c["ordinary_identical"] for c in checks)
    A, B = totals(data["legacy"]), totals(data["r3t"])
    n = len(seeds)
    t95, t975 = stats.t.ppf(1 - ALPHA, n - 1), stats.t.ppf(0.975, n - 1)
    res = []
    for j, reg in enumerate(REGIONS):
        a, b = A[:, j], B[:, j]
        d = b - a
        m = a.mean()
        se = d.std(ddof=1) / np.sqrt(n)
        lo, hi = d.mean() - t975 * se, d.mean() + t975 * se
        Lc, Uc = b - (1 - MARGIN) * a, (1 + MARGIN) * a - b
        tl = Lc.mean() / (Lc.std(ddof=1) / np.sqrt(n))
        tu = Uc.mean() / (Uc.std(ddof=1) / np.sqrt(n))
        res.append(dict(region=reg, groups=n, legacy_W=m, r3t_W=b.mean(), diff_pct=100 * d.mean() / m,
                        ci95_lo_pct=100 * lo / m, ci95_hi_pct=100 * hi / m,
                        ci90_lo_pct=100 * (d.mean() - t95 * se) / m, ci90_hi_pct=100 * (d.mean() + t95 * se) / m,
                        sd_diff_group_pct=100 * d.std(ddof=1) / m, corr_group=np.corrcoef(a, b)[0, 1],
                        sd_legacy_group_pct=100 * a.std(ddof=1) / m, sd_r3t_group_pct=100 * b.std(ddof=1) / m,
                        t_lower=tl, t_upper=tu, t_crit=t95,
                        tost_pass=bool(tl > t95 and tu > t95) if reg == "R3mm" else None,
                        ci95_contains_zero=bool(lo <= 0 <= hi)))
    # 逐父包重尾诊断
    for j, r in enumerate(res):
        pa = np.concatenate([np.asarray(g["score_w"], float)[:, j] for g in data["legacy"]])
        pb = np.concatenate([np.asarray(g["score_w"], float)[:, j] for g in data["r3t"]])
        dd = pb - pa
        sq = np.sort(dd ** 2)[::-1]
        r.update(sd_diff_parent_pct=100 * np.sqrt(N_PARENT) * dd.std(ddof=1) / r["legacy_W"],
                 parent_kurtosis=float(stats.kurtosis(dd, fisher=False)),
                 top1_share=float(sq[0] / sq.sum()), top10_share=float(sq[:10].sum() / sq.sum()))
    # L2 与等 CPU 效率
    u = -12 + (np.arange(144) + 0.5) * (24 / 144)
    X, Y = np.meshgrid(u, u)
    masks = {"全窗": np.ones((144, 144), bool), "中心": (np.abs(X) <= 3) & (np.abs(Y) <= 3)}
    cpu_a = np.array([float(g["cpu_s"].ravel()[0]) for g in data["legacy"]])
    cpu_b = np.array([float(g["cpu_s"].ravel()[0]) for g in data["r3t"]])
    wall_a = np.array([float(g["wall_s"].ravel()[0]) for g in data["legacy"]])
    wall_b = np.array([float(g["wall_s"].ravel()[0]) for g in data["r3t"]])
    eff = []
    for name, mask in masks.items():
        la = l2([g["map_w"] for g in data["legacy"]], mask)
        lb = l2([g["map_w"] for g in data["r3t"]], mask)
        eff.append(dict(region=name, groups=n, L2_legacy_pct=la, L2_r3t_pct=lb,
                        L2_legacy_4group_equiv_pct=la * np.sqrt(n / 4), L2_r3t_4group_equiv_pct=lb * np.sqrt(n / 4),
                        cpu_ratio=cpu_b.mean() / cpu_a.mean(),
                        equal_cpu_variance_ratio=(lb / la) ** 2 * cpu_b.mean() / cpu_a.mean()))
    cpu = dict(legacy_cpu_mean_s=cpu_a.mean(), legacy_cpu_sd_s=cpu_a.std(ddof=1), r3t_cpu_mean_s=cpu_b.mean(),
               r3t_cpu_sd_s=cpu_b.std(ddof=1), legacy_wall_mean_s=wall_a.mean(), r3t_wall_mean_s=wall_b.mean(),
               cpu_ratio=cpu_b.mean() / cpu_a.mean())
    # 判定
    shift = any(not r["ci95_contains_zero"] for r in res)
    primary = [r for r in res if r["region"] == "R3mm"][0]
    if not ok:
        verdict = "integrity_fail"
    elif shift:
        verdict = "mean_shift"
    elif primary["tost_pass"]:
        verdict = "pass"
    else:
        verdict = "insufficient"
    out = dict(tag=t, groups=n, seeds=seeds, integrity_ok=ok, verdict=verdict, primary=primary,
               secondary=[r for r in res if r["region"] != "R3mm"], efficiency=eff, cpu=cpu, checks=checks,
               stage1=d1)

    def clean(o):
        if isinstance(o, dict):
            return {k: clean(v) for k, v in o.items()}
        if isinstance(o, list):
            return [clean(v) for v in o]
        if isinstance(o, (np.floating, np.integer)):
            return o.item()
        if isinstance(o, np.bool_):
            return bool(o)
        return o
    (HERE / "判定.json").write_text(json.dumps(clean(out), ensure_ascii=False, indent=1), encoding="utf-8")

    def write(name, rows):
        with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(clean(rows))
    write("主终点与区间.csv", res)
    write("L2与效率.csv", eff)
    write("完整性核对.csv", checks)
    write("逐组功率.csv", [dict(seed=s, legacy_window_W=A[i, 0], r3t_window_W=B[i, 0], legacy_3mm_W=A[i, 1],
                                r3t_3mm_W=B[i, 1], legacy_055mm_W=A[i, 2], r3t_055mm_W=B[i, 2],
                                legacy_cpu_s=cpu_a[i], r3t_cpu_s=cpu_b[i]) for i, s in enumerate(seeds)])
    print("VERDICT", verdict, "integrity_ok", ok, "groups", n)
    for r in res:
        print("RESULT", {k: (round(v, 5) if isinstance(v, float) else v) for k, v in r.items()})
    for e in eff:
        print("L2", {k: (round(v, 4) if isinstance(v, float) else v) for k, v in e.items()})
    print("CPU", {k: round(v, 4) for k, v in cpu.items()})


if __name__ == "__main__":
    {"stage1": stage1, "final": final}[sys.argv[1]]()
