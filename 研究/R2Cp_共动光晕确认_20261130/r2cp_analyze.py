"""R2-C′ 分析（按 冻结协议.json 执行）。

用法：
  python r2cp_analyze.py dryrun   冻结前：临时目录内以 R2-C camera_C.mat 冒充 B′，演练 final 全流程
                                  （C/B′ 与区间恒为 1、成功图数差为 0，判“足够”），并核对缺文件拒绝与重复运行拒绝。
  python r2cp_analyze.py final    正式：B′ 与 R2-C 的 C、B、D0 记录齐全且 SHA-256 核对通过后判定一次，写 判定.json 与各 CSV。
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
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
CAM = PROTO["camera"]
REF = {k: RESEARCH / v for k, v in PROTO["inputs"]["r2c_records"].items()}
MANIFEST = RESEARCH / PROTO["inputs"]["r2c_raw_manifest"]
CONDS = ("Bp", "C", "B", "D0")
META = ["camera_id", "grid", "wave_seed", "frame", "t_s", "power_mw", "exposure_s", "background_level", "repeat",
        "correction", "method", "truth_x_mm", "truth_y_mm"]
N_IMAGES, N_RECORDS = CAM["images_per_condition"], CAM["records_per_condition"]


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def read_csv(p):
    with Path(p).open(encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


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


def write_csv(path, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with Path(path).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(clean(rows))


def load_records(path):
    d = loadmat(path, variable_names=["R", "columns"])
    names = [str(x[0]) if x.size else "" for x in d["columns"].ravel()]
    R = np.asarray(d["R"], float)
    assert R.shape == (N_RECORDS, len(names)), (path, R.shape)
    return {n: R[:, i] for i, n in enumerate(names)}


def cell_arrays(recs):
    """把记录排成 [格, 帧间隔, 重复] 的数组；格 = (种子, 倍率, 功率, 曝光, 背景, 扣除, 方法)。与 R2-C 相同。"""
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

def ratio_ci(Et, Eb, i, idx, bonf):
    """RMSE 比 Et/Eb：点估计、90% 与 Bonferroni 百分位区间（按帧间隔配对重抽样）。"""
    r = rmse(Et[i][idx], (1, 2)) / rmse(Eb[i][idx], (1, 2))
    q = lambda p: float(np.percentile(r, p))
    point = float(rmse(Et[i], None) / rmse(Eb[i], None))
    return point, [q(5), q(95)], [q(100 * bonf / 2), q(100 * (1 - bonf / 2))]


def final(d=HERE):
    d = Path(d)
    if (d / "判定.json").exists():
        sys.exit("判定.json 已存在：按协议 final 只运行一次。")
    bp = d / "原始" / "camera_Bp.mat"
    need = [bp, d / "回归核对.json"] + list(REF.values())
    missing = [p.name for p in need if not p.is_file()]
    if missing or list((d / "原始").glob("*.partial")):
        print("INCOMPLETE", missing, "：按协议不读取任何比较数据。")
        sys.exit(2)
    reg = json.loads((d / "回归核对.json").read_text(encoding="utf-8"))
    runlog = "\n".join(p.read_text(encoding="utf-8", errors="replace") for p in sorted((d / "日志").glob("运行_run*.log")))
    logged = set(re.findall(r"^R2CP SHA camera_Bp\.mat ([0-9a-f]{64})\s*$", runlog, re.M))
    h_bp = sha(bp)
    fingerprint_ok = bool(re.search(r"^R2C FINGERPRINT \d+ files identical", runlog, re.M))
    construct_ok = bool(re.search(r"^R2CP CONSTRUCT .*checks_passed=1\s*$", runlog, re.M))
    man = {r["file"]: r["sha256"].lower() for r in read_csv(MANIFEST)}
    ref_sha = {k: sha(p) for k, p in REF.items()}
    ref_bad = [k for k, p in REF.items() if man.get(f"原始/{p.name}") != ref_sha[k]]
    sha_ok = logged == {h_bp} and not ref_bad
    with (d / "原始数据位置与SHA256.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL)
        w.writerow(["file", "bytes", "sha256", "note"])
        w.writerow(["原始/camera_Bp.mat", bp.stat().st_size, h_bp.upper(), "local only; raw MAT not committed"])
        for k, p in REF.items():
            w.writerow([str(p.relative_to(RESEARCH)).replace("\\", "/"), p.stat().st_size, ref_sha[k].upper(),
                        "R2-C 原始数据（本地，不入库）；与 R2-C 原始数据位置与SHA256.csv 一致" if k not in ref_bad else "与 R2-C 清单不一致"])
    recs = {"Bp": load_records(bp), **{k: load_records(p) for k, p in REF.items()}}
    meta_same = all(np.array_equal(recs[c][k], recs["C"][k]) for c in CONDS for k in META)
    integrity_ok = bool(reg.get("passed") and sha_ok and fingerprint_ok and construct_ok and meta_same)

    uniq, arr = cell_arrays(recs)
    names = ("wave_seed", "grid", "power_mw", "exposure_s", "background_level", "correction", "method")
    cells = [dict(zip(names, (int(u[0]), int(u[1]), int(u[2]), float(u[3]), int(u[4]), int(u[5]), int(u[6])))) for u in uniq]
    all_rows = []
    for i, c in enumerate(cells):
        row = dict(c)
        for cond in CONDS:
            E, S, V = arr[cond]
            row[f"rmse_um_{cond}"] = float(rmse(E[i], None))
            row[f"success_images_{cond}"] = int(S[i].sum())
            row[f"valid_pct_{cond}"] = 100 * float(V[i].mean())
        for a, b in (("C", "Bp"), ("Bp", "B"), ("Bp", "D0")):
            row[f"ratio_{a}_{b}"] = row[f"rmse_um_{a}"] / row[f"rmse_um_{b}"] if row[f"rmse_um_{b}"] > 0 else np.nan
        row["success_images_diff_C_Bp"] = row["success_images_C"] - row["success_images_Bp"]
        all_rows.append(row)

    pc = CAM["primary_cells"]
    sel = lambda seeds: [i for i, c in enumerate(cells) if c["method"] == pc["method"] and c["correction"] == pc["correction"]
                         and c["background_level"] == pc["background_level"] and abs(c["exposure_s"] - pc["exposure_s"]) < 1e-12
                         and c["power_mw"] in pc["power_mw"] and c["grid"] in pc["grid"] and c["wave_seed"] in seeds]
    primary_idx, dev_idx = sel(pc["wave_seeds"]), sel([CAM["dev_seed"]])
    assert len(primary_idx) == pc["count"] and len(dev_idx) == pc["count"] // len(pc["wave_seeds"])
    bs = CAM["bootstrap"]
    idx = np.random.default_rng(bs["seed"]).integers(0, 19, size=(bs["replicates"], 19))
    dec = CAM["decision"]
    lo_m, hi_m = dec["ratio_margin"]
    guard = dec["success_guard_images"]
    bonf = 0.05 / pc["count"]

    def cell_result(i):
        out = dict(cells[i])
        E = {c: arr[c][0] for c in CONDS}
        out["rmse_um"] = {c: float(rmse(E[c][i], None)) for c in CONDS}
        p, c90, cb = ratio_ci(E["C"], E["Bp"], i, idx, bonf)
        out.update(ratio_C_Bp=p, ratio_C_Bp_ci90=c90, ratio_C_Bp_bonf=cb)
        for ref in ("B", "D0"):
            p2, c2, _ = ratio_ci(E["Bp"], E[ref], i, idx, bonf)
            out[f"ratio_Bp_{ref}"], out[f"ratio_Bp_{ref}_ci90"] = p2, c2
        nC, nB = int(arr["C"][1][i].sum()), int(arr["Bp"][1][i].sum())
        out.update(success_images_C=nC, success_images_Bp=nB, success_images_of=int(arr["C"][1][i].size),
                   success_count_diff=nC - nB, success_guard_pass=bool(abs(nC - nB) <= guard))
        out["within_margin"] = bool(lo_m <= c90[0] and c90[1] <= hi_m)
        out["outside_margin"] = bool(cb[0] > hi_m or cb[1] < lo_m)
        return out

    prim = [cell_result(i) for i in primary_idx]
    dev = [cell_result(i) for i in dev_idx]
    if all(p["within_margin"] and p["success_guard_pass"] for p in prim):
        camera = "sufficient"
    elif any(p["outside_margin"] for p in prim):
        camera = "insufficient"
    else:
        camera = "inconclusive"
    verdict = camera if integrity_ok else "integrity_fail"

    ev = [r["ratio_C_Bp"] for r, c in zip(all_rows, cells) if c["wave_seed"] in pc["wave_seeds"] and np.isfinite(r["ratio_C_Bp"])]
    ev_summary = dict(cells=len(ev), median=float(np.median(ev)), q05=float(np.percentile(ev, 5)), q95=float(np.percentile(ev, 95)),
                      beyond_5pct=int(sum(abs(v - 1) > 0.05 for v in ev)))

    guards, guard_rows = {}, []
    lut = {tuple(v for v in c.values()): i for i, c in enumerate(cells)}
    for cond in ("D0", "B", "C", "Bp"):
        E, S, _ = arr[cond]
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

    result = dict(verdict=verdict, camera=camera, integrity_ok=integrity_ok,
                  integrity=dict(regression_passed=bool(reg.get("passed")), bp_sha_logged=logged == {h_bp},
                                 r2c_records_sha_mismatch=ref_bad, fingerprint_checked=fingerprint_ok,
                                 construct_checks_logged=construct_ok, metadata_identical=meta_same),
                  primary_cells=prim, decision_rule=dec, report_only=dict(dev_seed_cells=dev, eval_864_C_over_Bp=ev_summary,
                                                                            guards_5B=guards),
                  note="判定按逐格结果，不合并种子；Bp/B、Bp/D0、864 格分布、638000 与 5B 守门复查只报告。")
    flat = lambda p: dict({k: v for k, v in p.items() if not isinstance(v, (list, dict))},
                          **{f"rmse_um_{c}": v for c, v in p["rmse_um"].items()},
                          **{k + "_lo": v[0] for k, v in p.items() if isinstance(v, list)},
                          **{k + "_hi": v[1] for k, v in p.items() if isinstance(v, list)})
    write_csv(d / "相机主判定格.csv", [dict(flat(p), role="primary") for p in prim] + [dict(flat(p), role="dev_report_only") for p in dev])
    write_csv(d / "相机全部格.csv", all_rows)
    write_csv(d / "5B守门复查.csv", guard_rows)
    (d / "判定.json").write_text(json.dumps(clean(result), ensure_ascii=False, indent=1), encoding="utf-8")
    print("VERDICT", verdict, "camera", camera, "integrity_ok", integrity_ok)
    for p in prim:
        print("PRIMARY seed=%d grid=%d %dmW C/Bp=%.4f ci90=[%.4f, %.4f] bonf=[%.4f, %.4f] succ C/Bp=%d/%d of %d guard=%s "
              "Bp/B=%.4f Bp/D0=%.4f within=%s outside=%s" % (p["wave_seed"], p["grid"], p["power_mw"], p["ratio_C_Bp"],
              *p["ratio_C_Bp_ci90"], *p["ratio_C_Bp_bonf"], p["success_images_C"], p["success_images_Bp"],
              p["success_images_of"], p["success_guard_pass"], p["ratio_Bp_B"], p["ratio_Bp_D0"], p["within_margin"],
              p["outside_margin"]))
    print("EVAL864", ev_summary)
    print("GUARDS", guards)
    return result


# ---------------------------------------------------------------- 演练
def dryrun():
    tmp = Path(tempfile.mkdtemp(prefix="r2cp_dryrun_"))
    d = tmp / HERE.name
    for sub in ("原始", "日志"):
        (d / sub).mkdir(parents=True)
    shutil.copy2(REF["C"], d / "原始" / "camera_Bp.mat")          # 以 C 冒充 B′：比较恒为 1，不接触任何真实的 B′
    h = sha(d / "原始" / "camera_Bp.mat")
    (d / "日志" / "运行_run.log").write_text(
        "R2C FINGERPRINT 0 files identical to pre-run record\n"
        "R2CP CONSTRUCT frames=60 shift_um min=0 median=0 max=0 halo_power_rel_change_max=0 halo_min=0 checks_passed=1\n"
        f"R2CP SHA camera_Bp.mat {h}\n", encoding="utf-8")
    (d / "回归核对.json").write_text(json.dumps({"passed": True}), encoding="utf-8")
    held = d / "原始" / "camera_Bp.mat"
    held.rename(held.with_suffix(".held"))
    try:
        final(d)
        incomplete = "not refused"
    except SystemExit as e:
        incomplete = f"refused (exit {e.code})"
    held.with_suffix(".held").rename(held)
    res = final(d)
    ratios = [x for p in res["primary_cells"] for x in [p["ratio_C_Bp"], *p["ratio_C_Bp_ci90"], *p["ratio_C_Bp_bonf"]]]
    try:
        final(d)
        rerun = "not refused"
    except SystemExit as e:
        rerun = f"refused ({e.code})"
    ok = (incomplete.startswith("refused") and rerun.startswith("refused") and res["verdict"] == "sufficient"
          and res["integrity_ok"] and all(r == 1.0 for r in ratios)
          and all(p["success_count_diff"] == 0 for p in res["primary_cells"]))
    print("DRYRUN incomplete:", incomplete, "| rerun:", rerun, "| verdict:", res["verdict"], "| ratios all 1:",
          all(r == 1.0 for r in ratios), "| outputs:", sorted(p.name for p in d.iterdir()))
    print("DRYRUN", "PASS" if ok else "FAIL", "tmp:", tmp)
    shutil.rmtree(tmp)
    return ok


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode == "dryrun":
        sys.exit(0 if dryrun() else 1)
    elif mode == "final":
        final()
    else:
        sys.exit(__doc__)
