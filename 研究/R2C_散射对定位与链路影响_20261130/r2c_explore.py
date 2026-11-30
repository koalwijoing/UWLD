"""R2-C 判定之后的诊断（不改判定；判定见 判定.json）。

1. 预注册诊断（冻结协议 camera.diagnostic_if_not_negligible）：B~ = B + 按 joint_SE_W 抽取的零均值高斯扰动，
   与正式运行同一共同随机数成像（r2c_diag.m）。在 8 个主判定格上用同一组自助下标比较 B~/B 与 C/B，
   检验 C 与 B 的差能否由 C 图的 MC 噪声解释。
2. 事后分析（未预注册）：
   a. 主判定格的定位偏差：估计位置对真值位置的线性回归斜率（每轴），斜率 <1 表示估计被拉向一个固定点；
   b. 无噪声定位偏差：直接用光场按相同成像链计算期望电子图（不加泊松与读出噪声），中值扣除后灰度质心，
      逐帧与真值比较，分离散射光晕本身造成的确定性偏差；
   c. 相机视场内散射光占比与静态光晕质心、光束漂移幅度。
"""
from pathlib import Path
import csv
import json
import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
V = json.loads((HERE / "判定.json").read_text(encoding="utf-8"))
CAMP = json.loads((RESEARCH / "阶段四配对功率矩独立验收_20261130" / "相机协议.json").read_text(encoding="utf-8"))
CFG5 = json.loads((RESEARCH / "阶段五_物理标定与接收链_20261130" / "冻结协议.json").read_text(encoding="utf-8"))["camera"]
H, C_LIGHT = 6.62607015e-34, 299792458
EVAL = (638001, 638002)


def load_records(name):
    d = loadmat(HERE / "原始" / f"camera_{name}.mat", variable_names=["R", "columns"])
    cols = [str(x[0]) for x in d["columns"].ravel()]
    R = np.asarray(d["R"], float)
    return {c: R[:, i] for i, c in enumerate(cols)}


def primary_mask(r, seed, grid, power):
    return ((r["wave_seed"] == seed) & (r["grid"] == grid) & (r["power_mw"] == power) & (r["method"] == 2)
            & (r["correction"] == 1) & (r["background_level"] == 1) & (np.abs(r["exposure_s"] - 0.004) < 1e-12))


def unit_errors(r, m):
    """按 [帧间隔, 重复] 排好的误差（µm）与估计/真值坐标（mm）。"""
    f = r["frame"][m].astype(int) - 1
    k = r["repeat"][m].astype(int) - 1
    E = np.full((19, 4), np.nan)
    E[f, k] = r["error_um"][m]
    return E, f, k


def rmse(E, axis=None):
    with np.errstate(invalid="ignore"):
        return np.sqrt(np.nanmean(E ** 2, axis=axis))


def diag_and_bias(recs):
    bs = PROTO["camera"]["bootstrap"]
    idx = np.random.default_rng(bs["seed"]).integers(0, 19, size=(bs["replicates"], 19))
    rows = []
    for seed in EVAL:
        for grid in (1, 2):
            for power in (1, 5):
                row = dict(wave_seed=seed, grid=grid, power_mw=power)
                E = {}
                for c, r in recs.items():
                    m = primary_mask(r, seed, grid, power)
                    E[c], _, _ = unit_errors(r, m)
                    row[f"rmse_um_{c}"] = float(rmse(E[c]))
                    # 偏差：估计对真值的回归斜率（每轴）与平均误差向量
                    tx, ty, ex_, ey = r["truth_x_mm"][m], r["truth_y_mm"][m], r["x_mm"][m], r["y_mm"][m]
                    ok = np.isfinite(ex_) & np.isfinite(ey)
                    row[f"slope_x_{c}"] = float(np.polyfit(tx[ok], ex_[ok], 1)[0])
                    row[f"slope_y_{c}"] = float(np.polyfit(ty[ok], ey[ok], 1)[0])
                    row[f"mean_err_x_um_{c}"] = float(1e3 * np.mean(ex_[ok] - tx[ok]))
                    row[f"mean_err_y_um_{c}"] = float(1e3 * np.mean(ey[ok] - ty[ok]))
                for t in ("C", "Btilde", "D0"):
                    if t not in E:
                        continue
                    ratio = rmse(E[t][idx], (1, 2)) / rmse(E["B"][idx], (1, 2))
                    row[f"ratio_{t}_B"] = row[f"rmse_um_{t}"] / row["rmse_um_B"]
                    row[f"ratio_{t}_B_ci90_lo"] = float(np.percentile(ratio, 5))
                    row[f"ratio_{t}_B_ci90_hi"] = float(np.percentile(ratio, 95))
                # 事后：C 相对 D0（真实散射对“无散射”）
                ratio = rmse(E["C"][idx], (1, 2)) / rmse(E["D0"][idx], (1, 2))
                row["ratio_C_D0"] = row["rmse_um_C"] / row["rmse_um_D0"]
                row["ratio_C_D0_ci90_lo"] = float(np.percentile(ratio, 5))
                row["ratio_C_D0_ci90_hi"] = float(np.percentile(ratio, 95))
                rows.append(row)
    return rows


def rebin(a, f):
    n = a.shape[0]
    return a.reshape(n // f, f, n // f, f).sum(axis=(1, 3))


def noise_free():
    d = loadmat(RESEARCH / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat",
                variable_names=["ballistic", "Bmap", "Cmap", "static_scatter", "scatter", "x_m", "t_s", "wave_seeds"])
    x = d["x_m"].ravel()
    t = d["t_s"].ravel()
    seeds = d["wave_seeds"].ravel().astype(int)
    X, Y = np.meshgrid(x, x)
    fields = {"D0": d["ballistic"], "B": d["Bmap"], "C": d["Cmap"]}
    rows, ctx = [], []
    ex = 0.004
    for grid, mgn in enumerate(CAMP["magnifications"], start=1):
        ratio = int(round(CAMP["pixel_m"] / mgn / (x[1] - x[0])))
        ax = x.reshape(-1, ratio).mean(1)
        el = np.where(np.abs(ax) <= 0.003)[0]
        xc = ax[el]
        XX, YY = np.meshgrid(xc, xc)
        region = np.maximum(np.abs(XX), np.abs(YY)) >= CFG5["border_min_mm"] / 1000
        for w, seed in enumerate(seeds):
            for power in (1, 5):
                acc = {c: [] for c in fields}
                truths = []
                for f in range(len(t) - 1):
                    mu = ex / (2 * (t[f + 1] - t[f]))
                    tb = (1 - mu) * d["ballistic"][:, :, f, w] + mu * d["ballistic"][:, :, f + 1, w]
                    truth = np.array([(tb * X).sum(), (tb * Y).sum()]) / tb.sum()
                    truths.append(truth)
                    for c, F in fields.items():
                        g = (1 - mu) * F[:, :, f, w] + mu * F[:, :, f + 1, w]
                        crop = rebin(g, ratio)[np.ix_(el, el)]
                        sig = crop * power * CAMP["optical_tap"] * ex * CAMP["quantum_efficiency"] / (H * C_LIGHT / CAMP["photon_wavelength_m"])
                        img = np.minimum(sig + CAMP["bg_e_per_s"][0] * ex + CAMP["dark_e_per_s"] * ex, CAMP["fullwell_e"])
                        img = np.maximum(0, img - np.median(img[region]))
                        est = np.array([(img * XX).sum(), (img * YY).sum()]) / img.sum()
                        acc[c].append(est - truth)
                truths = np.array(truths)
                row = dict(wave_seed=int(seed), grid=grid, power_mw=power,
                           beam_wander_rms_um=float(1e6 * np.sqrt(np.mean(np.sum((truths - truths.mean(0)) ** 2, 1)))),
                           truth_offset_rms_um=float(1e6 * np.sqrt(np.mean(np.sum(truths ** 2, 1)))))
                for c in fields:
                    e = np.array(acc[c])
                    row[f"nf_bias_rms_um_{c}"] = float(1e6 * np.sqrt(np.mean(np.sum(e ** 2, 1))))
                    row[f"nf_bias_mean_x_um_{c}"] = float(1e6 * e[:, 0].mean())
                    row[f"nf_bias_mean_y_um_{c}"] = float(1e6 * e[:, 1].mean())
                rows.append(row)
        # 视场内散射占比与静态光晕质心（整幅 288² 网格上按 |x|,|y|≤3 mm 取）
        if grid == 1:
            roi = (np.abs(X) <= 0.003) & (np.abs(Y) <= 0.003)
            st = d["static_scatter"]
            for w, seed in enumerate(seeds):
                bal = d["ballistic"][:, :, :, w]
                dyn = d["scatter"][:, :, :, w]
                ctx.append(dict(wave_seed=int(seed),
                                static_share_in_roi_pct=float(100 * st[roi].sum() / np.mean([bal[:, :, f][roi].sum() for f in range(len(t))])),
                                dynamic_share_in_roi_pct=float(100 * np.mean([dyn[:, :, f][roi].sum() / bal[:, :, f][roi].sum() for f in range(len(t))])),
                                static_halo_centroid_x_um=float(1e6 * (st * X)[roi].sum() / st[roi].sum()),
                                static_halo_centroid_y_um=float(1e6 * (st * Y)[roi].sum() / st[roi].sum())))
    return rows, ctx


def write(name, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(rows)


def main():
    recs = {c: load_records(c) for c in ("D0", "B", "C")}
    if (HERE / "原始" / "camera_Btilde.mat").is_file():
        recs["Btilde"] = load_records("Btilde")
    prim = diag_and_bias(recs)
    write("诊断_主判定格偏差与噪声对照.csv", prim)
    for r in prim:
        print("PRIM", {k: (round(v, 4) if isinstance(v, float) else v) for k, v in r.items()})
    nf, ctx = noise_free()
    write("诊断_无噪声定位偏差.csv", nf)
    write("诊断_视场内散射占比.csv", ctx)
    for r in nf:
        print("NF", {k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()})
    for r in ctx:
        print("CTX", {k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()})


if __name__ == "__main__":
    main()
