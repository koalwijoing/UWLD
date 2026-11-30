"""R2-C 分析（按 冻结协议.json 执行）。

用法：
  python r2c_analyze.py regress  冻结前：把 原始/regress_C.mat 与阶段五 相机定位逐帧.csv（98,496 行）、阶段四 相机定位逐项.csv
                                 （32,832 行）逐条比对，并读取回归日志中的相机图与慢衰落回放核对结果，写 回归核对.json。
  python r2c_analyze.py dryrun   冻结前：在临时目录用回归的 C 结果冒充 D0、B、C，演练 final 全流程（比值应恒为 1，判“可忽略”），
                                 并核对缺文件拒绝与重复运行拒绝。
  python r2c_analyze.py final    正式：三种工况与链路回放齐全、SHA-256 与写入时日志一致后判定一次，写 判定.json 与各 CSV。
"""
from pathlib import Path
import csv
import hashlib
import json
import re
import shutil
import sys
import tempfile
import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
S4 = RESEARCH / "阶段四配对功率矩独立验收_20261130"
S5 = RESEARCH / "阶段五_物理标定与接收链_20261130"
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
CAM = PROTO["camera"]
CONDS = ("D0", "B", "C")
SEEDS = (638000, 638001, 638002)
META = ["camera_id", "grid", "wave_seed", "frame", "t_s", "power_mw", "exposure_s", "background_level", "repeat",
        "correction", "method", "truth_x_mm", "truth_y_mm"]
N_IMAGES, N_RECORDS = CAM["images_per_condition"], CAM["images_per_condition"] * 12


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def read_csv(p):
    with Path(p).open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def write_csv(path, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with Path(path).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(clean(rows))


def clean(o):
    if isinstance(o, dict):
        return {k: clean(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)):
        return [clean(v) for v in o]
    if isinstance(o, np.ndarray):
        return clean(o.tolist())
    if isinstance(o, np.bool_):
        return bool(o)
    if isinstance(o, (np.floating, np.integer)):
        return o.item()
    return o


def load_records(path):
    d = loadmat(path, variable_names=["R", "columns"])
    names = [str(x[0]) if x.size else "" for x in d["columns"].ravel()]
    R = np.asarray(d["R"], float)
    assert R.shape == (N_RECORDS, len(names)), (path, R.shape)
    return {n: R[:, i] for i, n in enumerate(names)}


# ---------------------------------------------------------------- 冻结前回归
def regress():
    rec = load_records(HERE / "原始" / "regress_C.mat")
    key = lambda cid, c, m: (int(cid), int(c), int(m))
    mine = {key(a, b, c): i for i, (a, b, c) in enumerate(zip(rec["camera_id"], rec["correction"], rec["method"]))}
    assert len(mine) == N_RECORDS
    out = {}
    # 阶段五：全部 98,496 行
    ref5 = read_csv(S5 / "结果" / "相机定位逐帧.csv")
    assert len(ref5) == N_RECORDS
    worst_err, worst_xy, worst_truth, flag_bad, unmatched = 0.0, 0.0, 0.0, 0, 0
    for r in ref5:
        i = mine.get(key(float(r["camera_id"]), float(r["correction"]), float(r["method"])))
        if i is None:
            unmatched += 1
            continue
        e_ref, e = float(r["error_um"]), rec["error_um"][i]
        if np.isnan(e_ref) != np.isnan(e):
            flag_bad += 1
        elif not np.isnan(e):
            worst_err = max(worst_err, abs(e - e_ref))
        for a, b in (("one_pixel", "one_pixel"), ("in_roi", "in_roi"), ("finite", "finite")):
            if int(float(r[a])) != int(rec[b][i]):
                flag_bad += 1
        for a in ("x_mm", "y_mm"):
            if not (np.isnan(float(r[a])) and np.isnan(rec[a][i])):
                worst_xy = max(worst_xy, abs(float(r[a]) - rec[a][i]))
        for a in ("truth_x_mm", "truth_y_mm"):
            worst_truth = max(worst_truth, abs(float(r[a]) - rec[a][i]))
    out["stage5"] = dict(rows=len(ref5), unmatched=unmatched, max_error_diff_um=worst_err,
                         max_xy_diff_mm=worst_xy, max_truth_diff_mm=worst_truth, flag_mismatches=flag_bad,
                         passed=bool(unmatched == 0 and flag_bad == 0 and worst_err <= CAM["regression"]["localization_tol_um"]))
    # 阶段四：中值扣除 32,832 行
    ref4 = read_csv(S4 / "结果" / "相机定位逐项.csv")
    worst4, bad4 = 0.0, 0
    for r in ref4:
        i = mine[key(float(r["camera_id"]), 1, float(r["method"]))]
        e_ref, e = float(r["error_um"]), rec["error_um"][i]
        if np.isnan(e_ref) != np.isnan(e):
            bad4 += 1
        elif not np.isnan(e):
            worst4 = max(worst4, abs(e - e_ref))
        if int(float(r["success_one_camera_pixel"])) != int(rec["one_pixel"][i]) or int(float(r["valid"])) != int(rec["finite"][i]):
            bad4 += 1
    out["stage4"] = dict(rows=len(ref4), max_error_diff_um=worst4, flag_mismatches=bad4,
                         passed=bool(len(ref4) == N_IMAGES * 4 and bad4 == 0 and worst4 <= CAM["regression"]["localization_tol_um"]))
    # MATLAB 日志中的相机图与慢衰落回放核对
    logfile = sorted((HERE / "日志").glob("运行_regress*.log"))[-1]      # 最近一次回归（用冻结版驱动）
    log = logfile.read_text(encoding="utf-8", errors="replace")
    grids = re.findall(r"R2C REGRESS camera grid=(\d) frames=(\d+) raw_identical=(\d) meta_identical=(\d)", log)
    link = re.findall(r"R2C REGRESS link rows_identical=(\d) summary_identical=(\d)", log)
    times = re.findall(r"R2C TIME camera_regress cpu=([\d.]+) s wall=([\d.]+) s", log)
    out["camera_raw"] = [dict(grid=int(g), frames=int(n), raw_identical=r == "1", meta_identical=m == "1") for g, n, r, m in grids]
    out["link"] = dict(rows_identical=bool(link and link[0][0] == "1"), summary_identical=bool(link and link[0][1] == "1"))
    out["timing_camera_one_condition"] = dict(cpu_s=float(times[0][0]), wall_s=float(times[0][1])) if times else None
    out["regress_log"] = logfile.name
    out["regress_C_sha256"] = sha(HERE / "原始" / "regress_C.mat")
    out["passed"] = bool(out["stage5"]["passed"] and out["stage4"]["passed"] and len(grids) == 2 and
                         all(g["raw_identical"] and g["meta_identical"] for g in out["camera_raw"]) and
                         out["link"]["rows_identical"] and out["link"]["summary_identical"])
    (HERE / "回归核对.json").write_text(json.dumps(clean(out), ensure_ascii=False, indent=1), encoding="utf-8")
    print("REGRESS", json.dumps(clean(out), ensure_ascii=False))
    return out["passed"]


# ---------------------------------------------------------------- 判定
def logged_hashes(d):
    pat = re.compile(r"^R2C SHA(?:\(existing\))? (\S+) ([0-9a-f]{64})\s*$")
    seen = {}
    for log in sorted((d / "日志").glob("*.log")):
        for line in log.read_text(encoding="utf-8", errors="replace").splitlines():
            m = pat.match(line)
            if m:
                seen.setdefault(m[1], set()).add(m[2])
    return seen


def cell_arrays(recs):
    """把记录排成 [格, 帧间隔, 重复] 的数组；格 = (种子, 倍率, 功率, 曝光, 背景, 扣除, 方法)。"""
    c = recs["C"]
    keys = np.stack([c[k] for k in ("wave_seed", "grid", "power_mw", "exposure_s", "background_level", "correction", "method")], 1)
    uniq, cell = np.unique(keys, axis=0, return_inverse=True)
    cell = cell.ravel()
    f = c["frame"].astype(int) - 1
    rep = c["repeat"].astype(int) - 1
    assert len(uniq) == 1296 and f.max() == 18 and rep.max() == 3
    out = {}
    for cond, r in recs.items():
        E = np.full((len(uniq), 19, 4), np.nan)
        S = np.zeros((len(uniq), 19, 4))
        V = np.zeros((len(uniq), 19, 4))
        E[cell, f, rep] = r["error_um"]
        S[cell, f, rep] = r["one_pixel"]
        V[cell, f, rep] = r["finite"]
        out[cond] = (E, S, V)
    return uniq, out


def rmse(E, axis):
    with np.errstate(invalid="ignore"):
        return np.sqrt(np.nanmean(E ** 2, axis=axis))


def final(d=HERE, mock=False):
    """mock=True 只用于演练：L1 的 B 也读 C，使演练不接触真实的 B/C 比较。"""
    d = Path(d)
    if (d / "判定.json").exists():
        sys.exit("判定.json 已存在：按协议 final 只运行一次。")
    need = [d / "原始" / f"camera_{c}.mat" for c in CONDS] + \
           [d / "结果" / f"慢衰落OOK_{c}{k}.csv" for c in ("C", "B") for k in ("逐帧", "汇总")] + [d / "回归核对.json"]
    missing = [str(p.name) for p in need if not p.is_file()]
    if missing or list((d / "原始").glob("*.partial")):
        print("INCOMPLETE", missing, "：按协议不读取任何比较数据。")
        sys.exit(2)
    reg = json.loads((d / "回归核对.json").read_text(encoding="utf-8"))
    logged = logged_hashes(d)
    sha_bad, sha_rows = [], []
    for p in need[:-1]:
        h = sha(p)
        if logged.get(p.name) != {h}:
            sha_bad.append(p.name)
        sha_rows.append([str(p.relative_to(d)).replace("\\", "/"), p.stat().st_size, h.upper(),
                         "local only; raw MAT not committed" if p.suffix == ".mat" else "committed"])
    with (d / "原始数据位置与SHA256.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL)
        w.writerow(["file", "bytes", "sha256", "note"])
        w.writerows(sha_rows)
    runlog = "\n".join(p.read_text(encoding="utf-8", errors="replace") for p in sorted((d / "日志").glob("运行_run*.log")))
    link_c_ok = bool(re.search(r"R2C LINK C rows_identical=1 summary_identical=1", runlog))
    fingerprint_ok = bool(re.search(r"R2C FINGERPRINT \d+ files identical", runlog))
    recs = {c: load_records(d / "原始" / f"camera_{c}.mat") for c in CONDS}
    meta_same = all(np.array_equal(recs[c][k], recs["C"][k]) for c in CONDS for k in META)
    integrity_ok = bool(reg.get("passed") and not sha_bad and link_c_ok and fingerprint_ok and meta_same)

    # ---- 相机臂
    uniq, arr = cell_arrays(recs)
    names = ("wave_seed", "grid", "power_mw", "exposure_s", "background_level", "correction", "method")
    cells = [dict(zip(names, (int(u[0]), int(u[1]), int(u[2]), float(u[3]), int(u[4]), int(u[5]), int(u[6])))) for u in uniq]
    all_rows = []
    for i, c in enumerate(cells):
        row = dict(c)
        for cond in CONDS:
            E, S, V = arr[cond]
            row[f"rmse_um_{cond}"] = float(rmse(E[i], None))
            row[f"success_pct_{cond}"] = 100 * float(S[i].mean())
            row[f"valid_pct_{cond}"] = 100 * float(V[i].mean())
        b = row["rmse_um_B"]
        row["ratio_C_B"] = row["rmse_um_C"] / b if b > 0 else np.nan
        row["ratio_D0_B"] = row["rmse_um_D0"] / b if b > 0 else np.nan
        row["success_diff_C_B_pp"] = row["success_pct_C"] - row["success_pct_B"]
        row["success_diff_D0_B_pp"] = row["success_pct_D0"] - row["success_pct_B"]
        all_rows.append(row)
    pc = CAM["primary_cells"]
    primary_idx = [i for i, c in enumerate(cells) if c["method"] == pc["method"] and c["correction"] == pc["correction"]
                   and c["background_level"] == pc["background_level"] and abs(c["exposure_s"] - pc["exposure_s"]) < 1e-12
                   and c["power_mw"] in pc["power_mw"] and c["grid"] in pc["grid"] and c["wave_seed"] in pc["wave_seeds"]]
    assert len(primary_idx) == pc["count"]
    bs = CAM["bootstrap"]
    idx = np.random.default_rng(bs["seed"]).integers(0, 19, size=(bs["replicates"], 19))
    lo_m, hi_m = CAM["decision"]["ratio_margin"]
    sm = CAM["decision"]["success_margin_pp"]
    bonf = 0.05 / pc["count"]
    prim = []
    for i in primary_idx:
        out = dict(cells[i])
        for test in ("C", "D0"):
            Eb, Sb, _ = arr["B"]
            Et, St, _ = arr[test]
            rb = rmse(Eb[i][idx], (1, 2))
            rt = rmse(Et[i][idx], (1, 2))
            ratio = rt / rb
            sd = 100 * (St[i][idx].mean((1, 2)) - Sb[i][idx].mean((1, 2)))
            point = float(rmse(Et[i], None) / rmse(Eb[i], None))
            sdp = 100 * float(St[i].mean() - Sb[i].mean())
            q = lambda a, p: float(np.percentile(a, p))
            out.update({f"rmse_um_B": float(rmse(Eb[i], None)), f"rmse_um_{test}": float(rmse(Et[i], None)),
                        f"ratio_{test}_B": point,
                        f"ratio_{test}_B_ci90": [q(ratio, 5), q(ratio, 95)],
                        f"ratio_{test}_B_bonf": [q(ratio, 100 * bonf / 2), q(ratio, 100 * (1 - bonf / 2))],
                        f"success_diff_{test}_B_pp": sdp,
                        f"success_diff_{test}_B_ci90": [q(sd, 5), q(sd, 95)],
                        f"success_diff_{test}_B_bonf": [q(sd, 100 * bonf / 2), q(sd, 100 * (1 - bonf / 2))]})
        r90, s90 = out["ratio_C_B_ci90"], out["success_diff_C_B_ci90"]
        rb_, sb_ = out["ratio_C_B_bonf"], out["success_diff_C_B_bonf"]
        out["within_margin"] = bool(lo_m <= r90[0] and r90[1] <= hi_m and -sm <= s90[0] and s90[1] <= sm)
        out["outside_margin"] = bool(rb_[0] > hi_m or rb_[1] < lo_m or sb_[0] > sm or sb_[1] < -sm)
        prim.append(out)
    if all(p["within_margin"] for p in prim):
        camera = "negligible"
    elif any(p["outside_margin"] for p in prim):
        camera = "not_negligible"
    else:
        camera = "inconclusive"
    # 5B 守门复查（只报告）：灰度质心，评价种子，候选扣除 2、3 对中值扣除 1
    guards, guard_rows = {}, []
    for cond in CONDS:
        E, S, _ = arr[cond]
        lut = {tuple(v for k, v in c.items()): i for i, c in enumerate(cells)}
        for cand in (2, 3):
            counts = {"weak": 0, "mid": 0}
            for seed in pc["wave_seeds"]:
                for g in (1, 2):
                    for pw in (1, 5):
                        for ex in (0.0005, 0.004, 0.02):
                            for bgl, kind in ((1, "weak"), (2, "mid")):
                                i1 = lut[(seed, g, pw, ex, bgl, 1, 2)]
                                ic = lut[(seed, g, pw, ex, bgl, cand, 2)]
                                a, b = E[i1].ravel(), E[ic].ravel()
                                common = np.isfinite(a) & np.isfinite(b)
                                ratio = float(np.mean(b[common] ** 2) / np.mean(a[common] ** 2)) if common.any() else np.nan
                                delta = 100 * float(S[ic].mean() - S[i1].mean())
                                ok = (delta >= -2) if kind == "weak" else bool(ratio < 1 and delta > 0)
                                counts[kind] += int(ok)
                                guard_rows.append(dict(condition=cond, candidate=cand, wave_seed=seed, grid=g, power_mw=pw,
                                                       exposure_s=ex, background_level=bgl, mse_ratio=ratio,
                                                       one_pixel_delta_pp=delta, guard_pass=bool(ok)))
            guards[f"{cond}_candidate{cand}"] = dict(weak_pass_of_24=counts["weak"], mid_pass_of_24=counts["mid"])

    # ---- 链路臂
    l1 = []
    for seed in SEEDS:
        rows = read_csv(S4 / "100帧独立扩展" / "结果" / f"序列{seed}_ABC功率与形态.csv")
        by = {(r["case"], int(r["frame"])): r for r in rows}
        for fr in range(1, 101):
            for col, rad in (("R3_W", 0.003), ("R055_W", 0.00055)):
                pb, pcv = float(by[("C" if mock else "B", fr)][col]), float(by[("C", fr)][col])
                l1.append(dict(seed=seed, frame=fr, radius_m=rad, P_B_W=pb, P_C_W=pcv, L1_db=20 * np.log10(pcv / pb)))
    l2b = {(round(float(r["radius_m"]), 6), int(r["seed"]), int(r["frame"])): r for r in read_csv(d / "结果" / "慢衰落OOK_B逐帧.csv")}
    l2c = {(round(float(r["radius_m"]), 6), int(r["seed"]), int(r["frame"])): r for r in read_csv(d / "结果" / "慢衰落OOK_C逐帧.csv")}
    assert len(l2b) == len(l2c) == 600 and set(l2b) == set(l2c)
    for row in l1:
        k = (round(row["radius_m"], 6), row["seed"], row["frame"])
        mb, mc = float(l2b[k]["decision_margin_db"]), float(l2c[k]["decision_margin_db"])
        bb, bc = float(l2b[k]["conditional_ber"]), float(l2c[k]["conditional_ber"])
        row.update(margin_B_db=mb, margin_C_db=mc, L2_dmargin_db=mc - mb, ber_B=bb, ber_C=bc,
                   ber_ratio_C_B=bc / bb if bb > 0 else np.nan)
    thr = PROTO["link"]["threshold_db"]
    link_sum = {}
    for rad in (0.003, 0.00055):
        q = [r for r in l1 if r["radius_m"] == rad]
        link_sum[str(rad)] = dict(frames=len(q), max_abs_L1_db=max(abs(r["L1_db"]) for r in q),
                                  max_abs_L2_db=max(abs(r["L2_dmargin_db"]) for r in q),
                                  mean_ber_B=float(np.mean([r["ber_B"] for r in q])),
                                  mean_ber_C=float(np.mean([r["ber_C"] for r in q])))
    worst = max(max(v["max_abs_L1_db"], v["max_abs_L2_db"]) for v in link_sum.values())
    link = "negligible" if (worst < thr and link_c_ok and reg.get("passed")) else ("not_negligible" if worst >= thr else "regression_fail")
    L4 = PROTO["link"]["L4"]
    need_rel = 10 ** (thr / 20) - 1
    l4 = {k: dict(scatter_share=L4[k]["scatter_w"] / L4[k]["total_w"],
                  deviation_multiple_for_1dB=need_rel / (L4[k]["scatter_w"] / L4[k]["total_w"])) for k in ("R3", "R055")}
    cir = read_csv(S5 / "结果" / "5m静态CIR与BER.csv")
    l3 = {r["radius_m"]: float(r["scattered_power_p99_delay_s"]) for r in cir}

    if not integrity_ok:
        verdict = "integrity_fail"
    elif link != "negligible":
        verdict = "link_contradiction"
    elif camera == "negligible":
        verdict = "negligible"
    elif camera == "not_negligible":
        verdict = "camera_not_negligible"
    else:
        verdict = "camera_inconclusive"
    result = dict(verdict=verdict, camera=camera, link=link, integrity_ok=integrity_ok,
                  integrity=dict(regression_passed=bool(reg.get("passed")), sha_mismatch_or_unlogged=sha_bad,
                                 link_C_identical_in_run=link_c_ok, fingerprint_checked=fingerprint_ok, metadata_identical=meta_same),
                  primary_cells=prim, decision_rule=CAM["decision"], guards_5B=guards,
                  link_summary=link_sum, link_L3_p99_delay_s=l3, link_L4_10m=l4,
                  note="判定按逐格与逐帧结果，不合并种子；D0/B、5B 守门复查只报告。")
    write_csv(d / "相机主判定格.csv", [dict({k: v for k, v in p.items() if not isinstance(v, list)},
                                       **{k + "_lo": v[0] for k, v in p.items() if isinstance(v, list)},
                                       **{k + "_hi": v[1] for k, v in p.items() if isinstance(v, list)}) for p in prim])
    write_csv(d / "相机全部格.csv", all_rows)
    write_csv(d / "5B守门复查.csv", guard_rows)
    write_csv(d / "链路逐帧.csv", l1)
    (d / "判定.json").write_text(json.dumps(clean(result), ensure_ascii=False, indent=1), encoding="utf-8")
    print("VERDICT", verdict, "camera", camera, "link", link, "integrity_ok", integrity_ok)
    for p in prim:
        print("PRIMARY seed=%d grid=%d %dmW ratio_C_B=%.4f ci90=[%.4f, %.4f] bonf=[%.4f, %.4f] dsucc=%.2fpp ci90=[%.2f, %.2f] "
              "ratio_D0_B=%.4f within=%s outside=%s" % (p["wave_seed"], p["grid"], p["power_mw"], p["ratio_C_B"],
              *p["ratio_C_B_ci90"], *p["ratio_C_B_bonf"], p["success_diff_C_B_pp"], *p["success_diff_C_B_ci90"],
              p["ratio_D0_B"], p["within_margin"], p["outside_margin"]))
    print("GUARDS", guards)
    print("LINK", clean(link_sum), "L4", clean(l4))
    return result


# ---------------------------------------------------------------- 演练
def dryrun():
    src = HERE / "原始" / "regress_C.mat"
    tmp = Path(tempfile.mkdtemp(prefix="r2c_dryrun_"))
    d = tmp / HERE.name
    for sub in ("原始", "结果", "日志"):
        (d / sub).mkdir(parents=True)
    lines = ["R2C FINGERPRINT 0 files identical to pre-run record", "R2C LINK C rows_identical=1 summary_identical=1"]
    for c in CONDS:
        shutil.copy2(src, d / "原始" / f"camera_{c}.mat")
        lines.append(f"R2C SHA camera_{c}.mat {sha(d / '原始' / f'camera_{c}.mat')}")
    for c in ("C", "B"):
        for k in ("逐帧", "汇总"):
            shutil.copy2(HERE / "结果" / f"回归_C{k}.csv", d / "结果" / f"慢衰落OOK_{c}{k}.csv")
            lines.append(f"R2C SHA 慢衰落OOK_{c}{k}.csv {sha(d / '结果' / f'慢衰落OOK_{c}{k}.csv')}")
    (d / "日志" / "运行_run.log").write_text("\n".join(lines) + "\n", encoding="utf-8")
    shutil.copy2(HERE / "回归核对.json", d / "回归核对.json")
    held = d / "原始" / "camera_B.mat"
    held.rename(held.with_suffix(".held"))
    try:
        final(d, mock=True)
        incomplete = "not refused"
    except SystemExit as e:
        incomplete = f"refused (exit {e.code})"
    held.with_suffix(".held").rename(held)
    res = final(d, mock=True)
    ratios = [p["ratio_C_B"] for p in res["primary_cells"]] + [x for p in res["primary_cells"] for x in p["ratio_C_B_ci90"]]
    try:
        final(d, mock=True)
        rerun = "not refused"
    except SystemExit as e:
        rerun = f"refused ({e.code})"
    ok = (incomplete.startswith("refused") and rerun.startswith("refused") and res["verdict"] == "negligible"
          and all(r == 1.0 for r in ratios) and res["link"] == "negligible")
    print("DRYRUN incomplete:", incomplete, "| rerun:", rerun, "| verdict:", res["verdict"], "| ratios all 1:",
          all(r == 1.0 for r in ratios), "| outputs:", sorted(p.name for p in d.iterdir()))
    print("DRYRUN", "PASS" if ok else "FAIL", "tmp:", tmp)
    shutil.rmtree(tmp)
    return ok


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "regress":
        sys.exit(0 if regress() else 1)
    elif mode == "dryrun":
        sys.exit(0 if dryrun() else 1)
    elif mode == "final":
        final()
    else:
        sys.exit(__doc__)
