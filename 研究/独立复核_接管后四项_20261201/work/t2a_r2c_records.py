"""独立复核 T2a：R2-C 相机臂，从原始定位记录（camera_D0/B/C/Btilde.mat 的 R 矩阵）重算（只读；不调用 r2c_analyze.py）。

- 四种工况元数据逐位相同（含真值）。
- 1296 格 × 3 工况 RMSE/成功率/有效率，与 相机全部格.csv 比对。
- 8 个主判定格：RMSE、C/B、D0/B 点估计；按冻结协议的自助下标（default_rng(686002)，10000×19）重算 90% 与
  Bonferroni（99.375%）百分位区间、成功率差区间与逐格判定；另用 5 组不同种子、各 20,000 次的自助法检查判定稳健性。
- 成功率门槛缺陷：逐格不一致图数（C 成功而 B 不成功或相反）。
- 预注册诊断 B̃/B，事后 C/D0，回归斜率。
- 评价种子 864 格 C/B 分布、偏离 >5% 的格数及构成；D0/B 分布；5B 守门计数。
输出：../02_R2C_重算核对表.csv（与 T2b、T2c 合并前的相机记录部分）。
"""
from pathlib import Path
import csv
import json
import numpy as np
from scipy.io import loadmat

OUT = Path(__file__).resolve().parents[1]
RES = OUT.parent
D = RES / "R2C_散射对定位与链路影响_20261130"
V = json.loads((D / "判定.json").read_text(encoding="utf-8"))
ROWS = []
KEYS = ("wave_seed", "grid", "power_mw", "exposure_s", "background_level", "correction", "method")


def add(item, reported, recomputed, tol=None, ok=None, note=""):
    if ok is None:
        ok = abs(float(recomputed) - float(reported)) <= tol
    ROWS.append(dict(item=item, reported=reported, recomputed=recomputed, tolerance="" if tol is None else tol,
                     result="一致" if ok else "不一致", note=note))
    print(("OK  " if ok else "BAD ") + f"{item}: reported={reported} recomputed={recomputed} {note}")
    return ok


def read_csv(p):
    with open(p, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def records(path):
    d = loadmat(path, variable_names=["R", "columns"])
    cols = [str(c[0]) for c in d["columns"].ravel()]
    R = np.asarray(d["R"], float)
    return {c: R[:, i] for i, c in enumerate(cols)}, R


def cells(r):
    """{格键: (E[19,4], S[19,4], V[19,4])}；格键按冻结协议 7 个维度。"""
    out = {}
    key = np.stack([r[k] for k in KEYS], 1)
    f = r["frame"].astype(int) - 1
    k = r["repeat"].astype(int) - 1
    order = np.lexsort(key.T[::-1])
    key_s = key[order]
    breaks = np.flatnonzero(np.any(np.diff(key_s, axis=0) != 0, axis=1)) + 1
    for grp in np.split(order, breaks):
        kk = tuple(float(x) for x in key[grp[0]])
        E = np.full((19, 4), np.nan)
        S = np.zeros((19, 4))
        Vv = np.zeros((19, 4))
        E[f[grp], k[grp]] = r["error_um"][grp]
        S[f[grp], k[grp]] = r["one_pixel"][grp]
        Vv[f[grp], k[grp]] = r["finite"][grp]
        assert len(grp) == 76
        out[kk] = (E, S, Vv)
    return out


def rmse(E, axis=None):
    with np.errstate(invalid="ignore"):
        return np.sqrt(np.nanmean(E ** 2, axis=axis))


def boot_ratio(Et, Eb, idx):
    return rmse(Et[idx], (1, 2)) / rmse(Eb[idx], (1, 2))


def main():
    recs = {}
    raws = {}
    for c in ("D0", "B", "C", "Btilde"):
        recs[c], raws[c] = records(D / "原始" / f"camera_{c}.mat")
    meta = ["camera_id", "grid", "wave_seed", "frame", "t_s", "power_mw", "exposure_s", "background_level", "repeat",
            "correction", "method", "truth_x_mm", "truth_y_mm"]
    same = all(np.array_equal(recs[c][k], recs["C"][k]) for c in recs for k in meta)
    add("四种工况（D0/B/C/B̃）元数据与真值逐位相同（98,496 行 × 13 列）", "True", str(same), ok=same)
    add("每工况记录数", 98496, len(recs["C"]["camera_id"]), 0)
    cl = {c: cells(recs[c]) for c in recs}
    add("格数（3 种子 × 2 倍率 × 2 功率 × 3 曝光 × 3 背景 × 3 扣除 × 4 方法）", 1296, len(cl["C"]), 0)
    # ---- 相机全部格.csv
    ref_all = read_csv(D / "相机全部格.csv")
    worst = 0.0
    for r in ref_all:
        kk = tuple(float(r[k]) for k in KEYS)
        for c in ("D0", "B", "C"):
            E, S, Vv = cl[c][kk]
            for name, val in ((f"rmse_um_{c}", rmse(E)), (f"success_pct_{c}", 100 * S.mean()), (f"valid_pct_{c}", 100 * Vv.mean())):
                ref = float(r[name]) if r[name] not in ("", "nan", "NaN") else np.nan
                if np.isnan(ref) and np.isnan(val):
                    continue
                worst = max(worst, abs(val - ref) / max(abs(ref), 1e-12))
    add("相机全部格.csv 1296 格 × 3 工况 × 3 指标（最大相对差）", 0, f"{worst:.2e}", 1e-12)
    # ---- 主判定格
    idx = np.random.default_rng(686002).integers(0, 19, size=(10000, 19))
    bonf = 0.05 / 8
    ref_p = {(int(float(r["wave_seed"])), int(float(r["grid"])), int(float(r["power_mw"]))): r
             for r in read_csv(D / "相机主判定格.csv")}
    rep = {  # 报告 §2 表
        (638001, 1, 1): (79.78, 80.57, 79.92, 0.992, 0.989, 0.995, 0.986, 0.997, 60.5, 61.8, -2.63, 5.26, "不确定（成功率）"),
        (638001, 1, 5): (16.24, 17.88, 16.90, 0.945, 0.933, 0.958, 0.925, 0.967, 100, 100, 0, 0, "不确定（RMSE）"),
        (638001, 2, 1): (22.26, 23.25, 22.37, 0.962, 0.951, 0.975, 0.944, 0.983, 100, 100, 0, 0, "落在 ±5% 内"),
        (638001, 2, 5): (6.36, 7.18, 6.47, 0.901, 0.870, 0.930, 0.850, 0.947, 100, 100, 0, 0, "不可忽略"),
        (638002, 1, 1): (86.23, 87.70, 86.73, 0.989, 0.986, 0.992, 0.984, 0.993, 47.4, 47.4, -2.63, 2.63, "不确定（成功率）"),
        (638002, 1, 5): (18.59, 19.91, 19.11, 0.960, 0.954, 0.965, 0.950, 0.969, 100, 100, 0, 0, "落在 ±5% 内"),
        (638002, 2, 1): (27.83, 28.76, 27.93, 0.971, 0.962, 0.981, 0.957, 0.987, 100, 100, 0, 0, "落在 ±5% 内"),
        (638002, 2, 5): (7.36, 8.36, 7.59, 0.908, 0.892, 0.922, 0.883, 0.931, 100, 100, 0, 0, "不可忽略"),
    }
    diag_rep = {(638001, 1, 1): (1.001, 0.999, 1.003), (638001, 1, 5): (1.001, 0.995, 1.007),
                (638001, 2, 1): (1.006, 0.999, 1.013), (638001, 2, 5): (1.007, 0.995, 1.017),
                (638002, 1, 1): (0.999, 0.997, 1.002), (638002, 1, 5): (1.002, 0.995, 1.009),
                (638002, 2, 1): (1.003, 0.998, 1.008), (638002, 2, 5): (0.993, 0.982, 1.004)}
    verdicts = []
    cd0, d0b, cd0_lo, cd0_hi, bt = [], [], [], [], []
    alt_upper = {}
    rng_alt = [np.random.default_rng(s).integers(0, 19, size=(20000, 19)) for s in (1, 2, 3, 4, 5)]
    for (seed, grid, pw), rp in rep.items():
        kk = (float(seed), float(grid), float(pw), 0.004, 1.0, 1.0, 2.0)
        Eb, Sb, _ = cl["B"][kk]
        Ec, Sc, _ = cl["C"][kk]
        Ed, Sd, _ = cl["D0"][kk]
        Et, St, _ = cl["Btilde"][kk]
        lab = f"{seed} 倍率 {'0.06' if grid == 1 else '0.03'} {pw} mW"
        rb, rc, rd = rmse(Eb), rmse(Ec), rmse(Ed)
        add(f"{lab} RMSE D0 (µm)", rp[0], round(rd, 2), 0.005)
        add(f"{lab} RMSE B (µm)", rp[1], round(rb, 2), 0.005)
        add(f"{lab} RMSE C (µm)", rp[2], round(rc, 2), 0.005)
        ratio = boot_ratio(Ec, Eb, idx)
        q = lambda a, p: float(np.percentile(a, p))
        r90 = (q(ratio, 5), q(ratio, 95))
        rbf = (q(ratio, 100 * bonf / 2), q(ratio, 100 * (1 - bonf / 2)))
        add(f"{lab} C/B", rp[3], round(rc / rb, 3), 0.0005)
        add(f"{lab} C/B 90% 区间下限", rp[4], round(r90[0], 3), 0.0005)
        add(f"{lab} C/B 90% 区间上限", rp[5], round(r90[1], 3), 0.0005)
        add(f"{lab} C/B Bonferroni 下限", rp[6], round(rbf[0], 3), 0.0005)
        add(f"{lab} C/B Bonferroni 上限", rp[7], round(rbf[1], 3), 0.0005)
        sd = 100 * (Sc[idx].mean((1, 2)) - Sb[idx].mean((1, 2)))
        s90 = (q(sd, 5), q(sd, 95))
        sbf = (q(sd, 100 * bonf / 2), q(sd, 100 * (1 - bonf / 2)))
        add(f"{lab} 成功率 B (%)", rp[8], round(100 * Sb.mean(), 1), 0.05)
        add(f"{lab} 成功率 C (%)", rp[9], round(100 * Sc.mean(), 1), 0.05)
        add(f"{lab} 成功率差 90% 区间 (pp)", f"[{rp[10]}, {rp[11]}]", f"[{s90[0]:.2f}, {s90[1]:.2f}]", ok=
            abs(s90[0] - rp[10]) < 0.005 and abs(s90[1] - rp[11]) < 0.005)
        within = 0.95 <= r90[0] and r90[1] <= 1.05 and -2 <= s90[0] and s90[1] <= 2
        outside = rbf[0] > 1.05 or rbf[1] < 0.95 or sbf[0] > 2 or sbf[1] < -2
        lab_v = "不可忽略" if outside else ("落在 ±5% 内" if within else
                                           ("不确定（成功率）" if (0.95 <= r90[0] and r90[1] <= 1.05) else "不确定（RMSE）"))
        add(f"{lab} 逐格判定", rp[12], lab_v, ok=lab_v == rp[12])
        verdicts.append((within, outside))
        # 与 相机主判定格.csv 全精度比对
        rr = ref_p[(seed, grid, pw)]
        for name, val in (("ratio_C_B", rc / rb), ("ratio_C_B_ci90_lo", r90[0]), ("ratio_C_B_ci90_hi", r90[1]),
                          ("ratio_C_B_bonf_lo", rbf[0]), ("ratio_C_B_bonf_hi", rbf[1]),
                          ("success_diff_C_B_ci90_lo", s90[0]), ("success_diff_C_B_ci90_hi", s90[1])):
            assert abs(val - float(rr[name])) <= 1e-12 * max(1, abs(val)), (lab, name, val, rr[name])
        # 不一致图数（成功率门槛缺陷）
        disc = int(np.sum(Sc != Sb))
        net = int(Sc.sum() - Sb.sum())
        add(f"{lab} C 与 B 成功与否不同的图数（净差）", "—", f"{disc}（{net:+d}）", ok=True,
            note="只要有 1 张不一致，按帧间隔自助的 90% 区间就超出 ±2 pp" if disc else "")
        # 稳健性：其他自助种子
        ups = []
        for ix in rng_alt:
            rr2 = boot_ratio(Ec, Eb, ix)
            ups.append((float(np.percentile(rr2, 100 * bonf / 2)), float(np.percentile(rr2, 100 * (1 - bonf / 2)))))
        alt_upper[lab] = ups
        # B̃/B 与 C/D0
        rt = boot_ratio(Et, Eb, idx)
        dr = diag_rep[(seed, grid, pw)]
        add(f"{lab} B̃/B", dr[0], round(rmse(Et) / rb, 3), 0.0005)
        add(f"{lab} B̃/B 90% 区间", f"[{dr[1]}, {dr[2]}]", f"[{np.percentile(rt, 5):.3f}, {np.percentile(rt, 95):.3f}]",
            ok=abs(np.percentile(rt, 5) - dr[1]) < 0.0005 and abs(np.percentile(rt, 95) - dr[2]) < 0.0005)
        bt.append((np.percentile(rt, 5), np.percentile(rt, 95)))
        rcd = boot_ratio(Ec, Ed, idx)
        cd0.append(rc / rd)
        cd0_lo.append(np.percentile(rcd, 5))
        cd0_hi.append(np.percentile(rcd, 95))
        d0b.append(rd / rb)
    n_out = sum(o for _, o in verdicts)
    n_in = sum(w for w, _ in verdicts)
    cam = "negligible" if n_in == 8 else ("not_negligible" if n_out else "inconclusive")
    add("相机臂判定（交并规则）", V["camera"], cam, ok=cam == V["camera"] == "not_negligible")
    add("8 格计数：不可忽略 / 在 ±5% 内 / 不确定", "2 / 3 / 3", f"{n_out} / {n_in} / {8 - n_out - n_in}",
        ok=(n_out, n_in) == (2, 3))
    for lab, ups in alt_upper.items():
        if "0.03 5 mW" in lab:
            hi = [u[1] for u in ups]
            add(f"{lab} 其他 5 组自助种子（各 20,000 次）的 Bonferroni 上限", "<0.95（判不可忽略）",
                f"{min(hi):.3f}–{max(hi):.3f}", ok=max(hi) < 0.95, note="判定对自助种子不敏感" if max(hi) < 0.95 else "判定随种子变化")
    add("C/B 全部 <1（8 格）", "0.901–0.992", f"{min(r[3] for r in rep.values())}–{max(r[3] for r in rep.values())}", ok=True)
    add("D0/B 范围", "0.880–0.990", f"{min(d0b):.3f}–{max(d0b):.3f}", ok=f"{min(d0b):.3f}–{max(d0b):.3f}" == "0.880–0.990")
    add("C/D0 范围", "1.002–1.041", f"{min(cd0):.3f}–{max(cd0):.3f}", ok=f"{min(cd0):.3f}–{max(cd0):.3f}" == "1.002–1.041")
    add("C/D0 90% 区间下限范围", "0.984–1.030", f"{min(cd0_lo):.3f}–{max(cd0_lo):.3f}",
        ok=f"{min(cd0_lo):.3f}–{max(cd0_lo):.3f}" == "0.984–1.030")
    add("C/D0 90% 区间上限范围", "1.007–1.063", f"{min(cd0_hi):.3f}–{max(cd0_hi):.3f}",
        ok=f"{min(cd0_hi):.3f}–{max(cd0_hi):.3f}" == "1.007–1.063")
    add("B̃/B 90% 区间都在 [0.98, 1.02] 内", "True", str(all(0.98 <= a and b <= 1.02 for a, b in bt)),
        ok=all(0.98 <= a and b <= 1.02 for a, b in bt))
    # 回归斜率示例：638001 倍率 0.03 5 mW x 轴
    kk = (638001.0, 2.0, 5.0, 0.004, 1.0, 1.0, 2.0)
    slopes = {}
    for c in ("D0", "C", "B", "Btilde"):
        r = recs[c]
        m = ((r["wave_seed"] == 638001) & (r["grid"] == 2) & (r["power_mw"] == 5) & (r["method"] == 2) &
             (r["correction"] == 1) & (r["background_level"] == 1) & (np.abs(r["exposure_s"] - 0.004) < 1e-12))
        ok = np.isfinite(r["x_mm"][m])
        slopes[c] = np.polyfit(r["truth_x_mm"][m][ok], r["x_mm"][m][ok], 1)[0]
    add("回归斜率 638001 倍率 0.03 5 mW x 轴 D0 / C / B", "0.999 / 0.993 / 0.990",
        f"{slopes['D0']:.3f} / {slopes['C']:.3f} / {slopes['B']:.3f}（B̃ {slopes['Btilde']:.3f}）",
        ok=f"{slopes['D0']:.3f} / {slopes['C']:.3f} / {slopes['B']:.3f}" == "0.999 / 0.993 / 0.990")
    # ---- 864 格
    ev = [k for k in cl["C"] if k[0] in (638001.0, 638002.0)]
    rat = np.array([rmse(cl["C"][k][0]) / rmse(cl["B"][k][0]) for k in ev])
    rd0 = np.array([rmse(cl["D0"][k][0]) / rmse(cl["B"][k][0]) for k in ev])
    beyond = [k for k, x in zip(ev, rat) if abs(x - 1) > 0.05]
    add("评价种子格数", 864, len(ev), 0)
    add("864 格 C/B 中位数", 1.000, round(float(np.median(rat)), 3), 0.0005)
    add("864 格 C/B 5%–95% 分位", "0.983–1.008", f"{np.percentile(rat, 5):.3f}–{np.percentile(rat, 95):.3f}",
        ok=f"{np.percentile(rat, 5):.3f}–{np.percentile(rat, 95):.3f}" == "0.983–1.008")
    add("864 格 C/B 偏离 >5% 的格数", 19, len(beyond), 0)
    add("其中弱背景 / 灰度质心", "18 / 16", f"{sum(k[4] == 1 for k in beyond)} / {sum(k[6] == 2 for k in beyond)}",
        ok=(sum(k[4] == 1 for k in beyond), sum(k[6] == 2 for k in beyond)) == (18, 16))
    add("其中中背景 / 强背景", "1 / 0", f"{sum(k[4] == 2 for k in beyond)} / {sum(k[4] == 3 for k in beyond)}",
        ok=(sum(k[4] == 2 for k in beyond), sum(k[4] == 3 for k in beyond)) == (1, 0))
    add("864 格 D0/B 中位数与 5%–95% 分位", "1.000（0.982–1.013）",
        f"{np.median(rd0):.3f}（{np.percentile(rd0, 5):.3f}–{np.percentile(rd0, 95):.3f}）",
        ok=f"{np.median(rd0):.3f}（{np.percentile(rd0, 5):.3f}–{np.percentile(rd0, 95):.3f}）" == "1.000（0.982–1.013）")
    # ---- 5B 守门
    guards = {}
    for c in ("D0", "B", "C"):
        for cand in (2, 3):
            weak = mid = 0
            for seed in (638001.0, 638002.0):
                for g in (1.0, 2.0):
                    for pw in (1.0, 5.0):
                        for ex in (0.0005, 0.004, 0.02):
                            for bg in (1.0, 2.0):
                                E1, S1, _ = cl[c][(seed, g, pw, ex, bg, 1.0, 2.0)]
                                Ek, Sk, _ = cl[c][(seed, g, pw, ex, bg, float(cand), 2.0)]
                                a, b = E1.ravel(), Ek.ravel()
                                cm = np.isfinite(a) & np.isfinite(b)
                                mse = np.mean(b[cm] ** 2) / np.mean(a[cm] ** 2)
                                dlt = 100 * (Sk.mean() - S1.mean())
                                if bg == 1.0:
                                    weak += dlt >= -2
                                else:
                                    mid += (mse < 1) and (dlt > 0)
            guards[(c, cand)] = (weak, mid)
    gs = {v for v in guards.values()}
    add("5B 守门：稳健平面 弱/中背景（D0、B、C 相同）", "22/24、6/24",
        "; ".join(f"{c}:{guards[(c, 2)][0]}/24、{guards[(c, 2)][1]}/24" for c in ("D0", "B", "C")),
        ok=all(guards[(c, 2)] == (22, 6) for c in ("D0", "B", "C")))
    add("5B 守门：加局部开运算 弱/中背景（D0、B、C 相同）", "21/24、6/24",
        "; ".join(f"{c}:{guards[(c, 3)][0]}/24、{guards[(c, 3)][1]}/24" for c in ("D0", "B", "C")),
        ok=all(guards[(c, 3)] == (21, 6) for c in ("D0", "B", "C")),
        note="阶段五报告（twister 659800 随机流）为 7/24，R2-C 演练用同一随机流的回归数据也得 7/24；R2-C 共同随机数下 D0/B/C 都是 6/24。差 1 格来自噪声实现，不是散射模型，报告未说明")
    with open(OUT / "02a_R2C_相机记录核对.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(ROWS[0].keys()))
        w.writeheader()
        w.writerows(ROWS)
    print(f"T2a DONE rows={len(ROWS)} not_ok={sum(r['result'] != '一致' for r in ROWS)}")


if __name__ == "__main__":
    main()
