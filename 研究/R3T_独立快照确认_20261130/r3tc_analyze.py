"""R3-T 独立快照确认分析（按 冻结协议.json 执行）。

用法：python r3tc_analyze.py selftest   冻结前自检：用同一套逐快照计算处理 R3-T 末段消融的开发快照 12 组，
                                         须复现其 判定.json；不读取本轮任何数据。
      python r3tc_analyze.py final      144 个原始 MAT 全部存在、SHA-256 与写入时日志一致后，逐快照判定，
                                         写 判定.json 与各 CSV。缺任何文件即退出，不读取功率数据。只运行一次。
"""
from pathlib import Path
import csv
import hashlib
import json
import re
import sys
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
RAW = HERE / "原始"
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
N_PARENT = 8192
GRID, WINDOW = 288, 0.024
REGIONS = ("window", "R3mm", "R055mm")
MARGIN = PROTO["primary_endpoint"]["margin"]
ALPHA = PROTO["primary_endpoint"]["alpha_one_sided"]
N_INTERVALS = len(PROTO["snapshots"]) * len(REGIONS)          # Bonferroni 区间数 18
BONF_LEVEL = 1 - 0.05 / N_INTERVALS
VARS = ["events", "map_w", "score_w", "cpu_s", "wall_s", "closure_rel",
        "order", "status", "position_m", "direction", "length_m"]
U144 = -12 + (np.arange(144) + 0.5) * (24 / 144)
X144, Y144 = np.meshgrid(U144, U144)
MASKS = {"全窗": np.ones((144, 144), bool), "中心": (np.abs(X144) <= 3) & (np.abs(Y144) <= 3)}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def tag_of(path):
    rows = list(csv.DictReader(path.open(encoding="utf-8-sig")))
    return hashlib.sha256("|".join(r["sha256"] for r in rows).encode("utf-8")).hexdigest()[:16], len(rows)


def scalar(x):
    return float(np.asarray(x, float).ravel()[0])


def load(path):
    return loadmat(path, variable_names=VARS)


def integrity(a, b):
    """两设计末态与普通命中是否逐位相同；两设计记账与闭账。"""
    same = all(np.array_equal(a[k], b[k]) for k in ("order", "status", "position_m", "direction", "length_m"))
    ea, eb = a["events"], b["events"]
    oa, ob = ea[ea[:, 2] != 2], eb[eb[:, 2] != 2]
    same_ord = oa.shape == ob.shape and np.array_equal(np.nan_to_num(oa, nan=-1e300), np.nan_to_num(ob, nan=-1e300))
    bk = max(bookkeeping(a), bookkeeping(b))
    cl = (scalar(a["closure_rel"]), scalar(b["closure_rel"]))
    ok = bool(same and same_ord and bk < 1e-17 and max(abs(cl[0]), abs(cl[1])) < 1e-10)
    return dict(final_state_identical=bool(same), ordinary_identical=bool(same_ord), ordinary_events=int(oa.shape[0]),
                bookkeeping_max_W=bk, closure_legacy=cl[0], closure_r3t=cl[1], ok=ok)


def bookkeeping(g):
    """事件按区域累加与 score_w、入窗事件按 288² 分箱与 map_w 的最大差（W），分箱与 r3tc_run.m 相同。"""
    E = np.asarray(g["events"], float)
    sw = np.asarray(g["score_w"], float)
    worst = 0.0
    parent = E[:, 0].astype(int) - 1
    for r in range(3):
        remade = np.bincount(parent, weights=E[:, 17] * E[:, 18 + r], minlength=N_PARENT)
        worst = max(worst, float(np.max(np.abs(remade - sw[:, r]))))
    m = E[:, 18] > 0
    dx = WINDOW / GRID
    ix = np.minimum(GRID, np.floor((E[m, 4] + WINDOW / 2) / dx).astype(int) + 1) - 1
    iy = np.minimum(GRID, np.floor((E[m, 5] + WINDOW / 2) / dx).astype(int) + 1) - 1
    remade = np.zeros((GRID, GRID))
    np.add.at(remade, (iy, ix), E[m, 17])
    return max(worst, float(np.max(np.abs(remade - np.asarray(g["map_w"], float)))))


def l2(maps, mask):
    arr = np.stack([np.asarray(m, float).reshape(144, 2, 144, 2).sum(axis=(1, 3)) for m in maps])
    mean = arr.mean(0)
    se = arr.std(0, ddof=1) / np.sqrt(len(arr))
    return 100 * np.linalg.norm(se[mask]) / np.linalg.norm(mean[mask])


def analyze_snapshot(leg, r3t):
    """一个快照的全部统计量。leg、r3t 为按种子顺序排列的组列表。"""
    n = len(leg)
    A = np.stack([np.asarray(g["score_w"], float).sum(0) for g in leg])
    B = np.stack([np.asarray(g["score_w"], float).sum(0) for g in r3t])
    t95 = stats.t.ppf(1 - ALPHA, n - 1)
    t975 = stats.t.ppf(0.975, n - 1)
    tb = stats.t.ppf(1 - 0.05 / (2 * N_INTERVALS), n - 1)
    rows = []
    for j, reg in enumerate(REGIONS):
        a, b = A[:, j], B[:, j]
        d = b - a
        m = a.mean()
        se = d.std(ddof=1) / np.sqrt(n)
        Lc, Uc = b - (1 - MARGIN) * a, (1 + MARGIN) * a - b
        tl = Lc.mean() / (Lc.std(ddof=1) / np.sqrt(n))
        tu = Uc.mean() / (Uc.std(ddof=1) / np.sqrt(n))
        lo, hi = d.mean() - t975 * se, d.mean() + t975 * se
        blo, bhi = d.mean() - tb * se, d.mean() + tb * se
        pa = np.concatenate([np.asarray(g["score_w"], float)[:, j] for g in leg])
        pb = np.concatenate([np.asarray(g["score_w"], float)[:, j] for g in r3t])
        dd = pb - pa
        sq = np.sort(dd ** 2)[::-1]
        row = dict(region=reg, groups=n, legacy_W=m, r3t_W=b.mean(), diff_pct=100 * d.mean() / m,
                   ci90_lo_pct=100 * (d.mean() - t95 * se) / m, ci90_hi_pct=100 * (d.mean() + t95 * se) / m,
                   ci95_lo_pct=100 * lo / m, ci95_hi_pct=100 * hi / m,
                   bonf_lo_pct=100 * blo / m, bonf_hi_pct=100 * bhi / m, bonf_level=BONF_LEVEL, bonf_t=tb,
                   sd_diff_group_pct=100 * d.std(ddof=1) / m,
                   sd_diff_parent_pct=100 * np.sqrt(N_PARENT) * dd.std(ddof=1) / m,
                   corr_group=np.corrcoef(a, b)[0, 1],
                   sd_legacy_group_pct=100 * a.std(ddof=1) / m, sd_r3t_group_pct=100 * b.std(ddof=1) / m,
                   t_lower=tl, t_upper=tu, t_crit=t95,
                   p_lower=1 - stats.t.cdf(tl, n - 1), p_upper=1 - stats.t.cdf(tu, n - 1),
                   tost_pass=bool(tl > t95 and tu > t95) if reg == "R3mm" else None,
                   ci95_contains_zero=bool(lo <= 0 <= hi), bonf_contains_zero=bool(blo <= 0 <= bhi),
                   parent_kurtosis=float(stats.kurtosis(dd, fisher=False)),
                   top1_share=float(sq[0] / sq.sum()), top10_share=float(sq[:10].sum() / sq.sum()))
        if reg == "R3mm":
            r = np.log(b / a)
            hw = t95 * r.std(ddof=1) / np.sqrt(n)
            worst = []
            for k in range(n):
                idx = [i for i in range(n) if i != k]
                lc, uc = Lc[idx], Uc[idx]
                worst.append(min(lc.mean() / (lc.std(ddof=1) / np.sqrt(n - 1)),
                                 uc.mean() / (uc.std(ddof=1) / np.sqrt(n - 1))))
            row.update(logratio90_lo=float(np.exp(r.mean() - hw)), logratio90_hi=float(np.exp(r.mean() + hw)),
                       leave1out_min_t=float(min(worst)), leave1out_t_crit=float(stats.t.ppf(1 - ALPHA, n - 2)))
        rows.append(row)
    cpu_a = np.array([scalar(g["cpu_s"]) for g in leg])
    cpu_b = np.array([scalar(g["cpu_s"]) for g in r3t])
    wall_a = np.array([scalar(g["wall_s"]) for g in leg])
    wall_b = np.array([scalar(g["wall_s"]) for g in r3t])
    eff = []
    for name, mask in MASKS.items():
        la = l2([g["map_w"] for g in leg], mask)
        lb = l2([g["map_w"] for g in r3t], mask)
        eff.append(dict(region=name, groups=n, L2_legacy_pct=la, L2_r3t_pct=lb,
                        L2_legacy_4group_equiv_pct=la * np.sqrt(n / 4), L2_r3t_4group_equiv_pct=lb * np.sqrt(n / 4),
                        cpu_ratio=cpu_b.mean() / cpu_a.mean(),
                        equal_cpu_variance_ratio=(lb / la) ** 2 * cpu_b.mean() / cpu_a.mean()))
    cpu = dict(legacy_cpu_mean_s=cpu_a.mean(), legacy_cpu_sd_s=cpu_a.std(ddof=1), r3t_cpu_mean_s=cpu_b.mean(),
               r3t_cpu_sd_s=cpu_b.std(ddof=1), legacy_wall_mean_s=wall_a.mean(), r3t_wall_mean_s=wall_b.mean(),
               cpu_ratio=cpu_b.mean() / cpu_a.mean())
    return dict(regions=rows, efficiency=eff, cpu=cpu, A=A, B=B, cpu_a=cpu_a, cpu_b=cpu_b)


def clean(o):
    if isinstance(o, dict):
        return {k: clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [clean(v) for v in o]
    if isinstance(o, np.ndarray):
        return clean(o.tolist())
    if isinstance(o, (np.floating, np.integer)):
        return o.item()
    if isinstance(o, np.bool_):
        return bool(o)
    return o


def write_csv(name, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))   # 各行键的有序并集（3 mm 行多敏感性列）
    with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(clean(rows))


def selftest():
    """在 R3-T 末段消融开发快照数据上复现其 判定.json（冻结前运行，不读取本轮数据）。"""
    r3t_dir = RESEARCH / "R3T_末段消融_20261130"
    ref = json.loads((r3t_dir / "判定.json").read_text(encoding="utf-8"))
    index = {r["file"]: r["sha256"].lower()
             for r in csv.DictReader((r3t_dir / "原始数据位置与SHA256.csv").open(encoding="utf-8-sig"))}
    t, seeds = ref["tag"], ref["seeds"]
    groups = {}
    for d in ("legacy", "r3t"):
        groups[d] = []
        for s in seeds:
            name = f"{d}_{t}_638000_001_{s}.mat"
            p = r3t_dir / "原始" / name
            assert sha(p) == index[name], name
            groups[d].append(load(p))
    checks = [integrity(a, b) for a, b in zip(groups["legacy"], groups["r3t"])]
    out = analyze_snapshot(groups["legacy"], groups["r3t"])
    worst, compared = 0.0, 0

    def cmp(mine, theirs, label):
        nonlocal worst, compared
        for k, v in theirs.items():
            if isinstance(v, bool) or v is None or not isinstance(v, (int, float)):
                if k in mine and isinstance(v, bool):
                    assert bool(mine[k]) == v, (label, k)
                continue
            rel = abs(mine[k] - v) / max(abs(v), 1e-300)
            worst = max(worst, rel)
            compared += 1
            if rel > 1e-9:
                print("SELFTEST MISMATCH", label, k, mine[k], v)
    regs = {r["region"]: r for r in out["regions"]}
    cmp(regs["R3mm"], ref["primary"], "primary")
    for s in ref["secondary"]:
        cmp(regs[s["region"]], s, "secondary/" + s["region"])
    for e_mine, e_ref in zip(out["efficiency"], ref["efficiency"]):
        assert e_mine["region"] == e_ref["region"]
        cmp(e_mine, e_ref, "efficiency/" + e_ref["region"])
    cmp(out["cpu"], ref["cpu"], "cpu")
    p = regs["R3mm"]
    print("SELFTEST compared %d numeric fields, worst relative difference %.3g" % (compared, worst))
    print("SELFTEST integrity: all ok=%s, bookkeeping max %.3g W, closure max |%.3g|, ordinary events %d"
          % (all(c["ok"] for c in checks), max(c["bookkeeping_max_W"] for c in checks),
             max(max(abs(c["closure_legacy"]), abs(c["closure_r3t"])) for c in checks),
             sum(c["ordinary_events"] for c in checks)))
    print("SELFTEST 3mm diff %.4f%% TOST t=%.3f/%.3f pass=%s logratio90 [%.4f, %.4f] leave1out min t %.3f; "
          "Bonferroni %.4f%% interval [%.3f%%, %.3f%%]"
          % (p["diff_pct"], p["t_lower"], p["t_upper"], p["tost_pass"], p["logratio90_lo"], p["logratio90_hi"],
             p["leave1out_min_t"], 100 * BONF_LEVEL, p["bonf_lo_pct"], p["bonf_hi_pct"]))
    ok = worst <= 1e-9 and compared > 40 and all(c["ok"] for c in checks) and ref["verdict"] == "pass" and p["tost_pass"]
    print("SELFTEST", "PASS" if ok else "FAIL")
    return ok


def logged_hashes():
    pat = re.compile(r"^R3TC SHA(?:\(existing\))? (\S+\.mat) ([0-9a-f]{64})\s*$")
    seen = {}
    for log in sorted((HERE / "日志").glob("*.log")):
        for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
            m = pat.match(line)
            if m:
                seen.setdefault(m[1], set()).add(m[2])
    return seen


def final():
    if (HERE / "判定.json").exists():
        sys.exit("判定.json 已存在：按协议 final 只运行一次。")
    tag, n_fp = tag_of(HERE / "运行前源码指纹.csv")
    assert n_fp == PROTO["source_fingerprint"]["entries"]
    snaps = PROTO["snapshots"]
    expected = {(s["id"], d, seed): f"{d}_{tag}_{s['wave_seed']}_{s['frame']:03d}_{seed}.mat"
                for s in snaps for seed in s["mc_seeds"] for d in ("legacy", "r3t")}
    missing = [n for n in expected.values() if not (RAW / n).is_file()]
    partial = sorted(p.name for p in RAW.glob("*.partial"))
    if missing or partial:
        print("INCOMPLETE missing=%d partial=%d：按协议不读取任何功率数据。" % (len(missing), len(partial)))
        sys.exit(2)
    extra = sorted(p.name for p in RAW.glob("*.mat") if p.name not in set(expected.values()))
    # 原始文件 SHA-256：须与写入时日志一致
    logged = logged_hashes()
    sha_rows, sha_bad = [], []
    for name in sorted(expected.values()):
        h = sha(RAW / name)
        if logged.get(name) != {h}:
            sha_bad.append(name)
        sha_rows.append([name, (RAW / name).stat().st_size, h.upper(), "local only; raw MAT not committed"])
    with (HERE / "原始数据位置与SHA256.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL)
        w.writerow(["file", "bytes", "sha256", "note"])
        w.writerows(sha_rows)
    # 冻结场核对
    fields = list(csv.DictReader((HERE / "冻结场核对.csv").open(encoding="utf-8-sig")))
    field_ok = {s["id"]: False for s in snaps}
    for r in fields:
        if float(r["B_err_W"]) < 1e-18 and float(r["ball_err_W"]) < 1e-18:
            field_ok[r["snapshot"]] = True
    field_ok_all = all(field_ok.values()) and all(float(r["B_err_W"]) < 1e-18 and float(r["ball_err_W"]) < 1e-18
                                                  for r in fields)
    per_snap, checks, groups_rows, region_rows, eff_rows = [], [], [], [], []
    for s in snaps:
        leg = [load(RAW / expected[(s["id"], "legacy", seed)]) for seed in s["mc_seeds"]]
        r3t = [load(RAW / expected[(s["id"], "r3t", seed)]) for seed in s["mc_seeds"]]
        for seed, a, b in zip(s["mc_seeds"], leg, r3t):
            c = integrity(a, b)
            checks.append(dict(snapshot=s["id"], wave_seed=s["wave_seed"], frame=s["frame"], seed=seed, **c))
        out = analyze_snapshot(leg, r3t)
        for i, seed in enumerate(s["mc_seeds"]):
            groups_rows.append(dict(snapshot=s["id"], wave_seed=s["wave_seed"], frame=s["frame"], seed=seed,
                                    legacy_window_W=out["A"][i, 0], r3t_window_W=out["B"][i, 0],
                                    legacy_3mm_W=out["A"][i, 1], r3t_3mm_W=out["B"][i, 1],
                                    legacy_055mm_W=out["A"][i, 2], r3t_055mm_W=out["B"][i, 2],
                                    legacy_cpu_s=out["cpu_a"][i], r3t_cpu_s=out["cpu_b"][i]))
        for r in out["regions"]:
            region_rows.append(dict(snapshot=s["id"], wave_seed=s["wave_seed"], frame=s["frame"], **r))
        cpu_cols = {k: v for k, v in out["cpu"].items() if k != "cpu_ratio"}   # cpu_ratio 已在 efficiency 中
        for e in out["efficiency"]:
            eff_rows.append(dict(snapshot=s["id"], wave_seed=s["wave_seed"], frame=s["frame"], **e, **cpu_cols))
        prim = [r for r in out["regions"] if r["region"] == "R3mm"][0]
        label = "通过" if prim["tost_pass"] else ("未通过：区间含 0，精度不足" if prim["ci95_contains_zero"]
                                                else "未通过：配对差 95% 区间不含 0")
        per_snap.append(dict(snapshot=s["id"], wave_seed=s["wave_seed"], frame=s["frame"], t_s=s["t_s"],
                             tost_pass=prim["tost_pass"], label=label, diff_3mm_pct=prim["diff_pct"],
                             ci90_lo_pct=prim["ci90_lo_pct"], ci90_hi_pct=prim["ci90_hi_pct"],
                             t_lower=prim["t_lower"], t_upper=prim["t_upper"], t_crit=prim["t_crit"],
                             field_ok=field_ok[s["id"]]))
    integrity_ok = bool(all(c["ok"] for c in checks) and field_ok_all and not sha_bad)
    shift = [dict(snapshot=r["snapshot"], region=r["region"], bonf_lo_pct=r["bonf_lo_pct"], bonf_hi_pct=r["bonf_hi_pct"])
             for r in region_rows if not r["bonf_contains_zero"]]
    unadjusted = [dict(snapshot=r["snapshot"], region=r["region"]) for r in region_rows if not r["ci95_contains_zero"]]
    if not integrity_ok:
        verdict = "integrity_fail"
    elif shift:
        verdict = "mean_shift"
    elif not all(p["tost_pass"] for p in per_snap):
        verdict = "fail"
    else:
        verdict = "pass"
    result = dict(tag=tag, verdict=verdict, verdict_priority=PROTO["verdict_priority"],
                  snapshots_passed=sum(p["tost_pass"] for p in per_snap), snapshots=len(per_snap),
                  per_snapshot=per_snap, integrity_ok=integrity_ok,
                  integrity=dict(groups_ok=sum(c["ok"] for c in checks), groups=len(checks),
                                 bookkeeping_max_W=max(c["bookkeeping_max_W"] for c in checks),
                                 closure_max_abs=max(max(abs(c["closure_legacy"]), abs(c["closure_r3t"])) for c in checks),
                                 ordinary_events=sum(c["ordinary_events"] for c in checks),
                                 field_rows=len(fields), field_ok_all=field_ok_all,
                                 raw_files=len(expected), sha_mismatch_or_unlogged=sha_bad, extra_raw_files=extra),
                  mean_shift_bonferroni=dict(level=BONF_LEVEL, intervals=N_INTERVALS, flagged=shift),
                  unadjusted_95_excluding_zero=unadjusted,
                  note="判定只看逐快照结果，未合并快照；未调整 95% 区间只报告，不触发停止。")
    write_csv("逐快照结果.csv", region_rows)
    write_csv("L2与效率.csv", eff_rows)
    write_csv("完整性核对.csv", checks)
    write_csv("逐组功率.csv", groups_rows)
    (HERE / "判定.json").write_text(json.dumps(clean(result), ensure_ascii=False, indent=1), encoding="utf-8")
    print("VERDICT", verdict, "snapshots passed %d/%d" % (result["snapshots_passed"], len(per_snap)),
          "integrity_ok", integrity_ok, "mean_shift_flags", len(shift), "unadjusted95_flags", len(unadjusted))
    print("INTEGRITY", clean(result["integrity"]))
    for p in per_snap:
        print("SNAP", {k: (round(float(v), 4) if isinstance(v, float) else v) for k, v in clean(p).items()})
    for r in region_rows:
        print("REGION", r["snapshot"], r["region"], "diff %.3f%% ci95 [%.3f, %.3f] bonf [%.3f, %.3f] sd_g %.2f%% corr %.3f"
              % (r["diff_pct"], r["ci95_lo_pct"], r["ci95_hi_pct"], r["bonf_lo_pct"], r["bonf_hi_pct"],
                 r["sd_diff_group_pct"], r["corr_group"]))
    for e in eff_rows:
        print("L2", e["snapshot"], e["region"], "legacy %.2f%% r3t %.2f%% eta %.3f cpu_ratio %.3f"
              % (e["L2_legacy_pct"], e["L2_r3t_pct"], e["equal_cpu_variance_ratio"], e["cpu_ratio"]))


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "selftest":
        sys.exit(0 if selftest() else 1)
    elif mode == "final":
        final()
    else:
        sys.exit(__doc__)
