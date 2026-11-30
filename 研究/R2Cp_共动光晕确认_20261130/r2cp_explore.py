"""R2-C′ 判定之后的只报告分析（冻结协议 camera.report_only 最后一项；不改判定，判定见 判定.json）。

1. 无噪声定位偏差：定义与 R2-C r2c_explore.py 的 noise_free() 相同（4 ms、弱背景、中值扣除、灰度质心，
   直接用光场计算期望电子图，不加泊松与读出噪声），工况 D0、B、C 之外加 Bp。
2. Bp 与 B 的全窗联合质心相对弹道质心的偏移（对照生产口径审计）。
Bp 的构造与 r2cp_run.m 的 comoving_field 相同：static_scatter 逐帧平移到弹道质心（moment，全窗），
整数部分零填充平移、小数部分双线性加权。
"""
from pathlib import Path
import csv
import json
import math
import sys
import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
CAMP = json.loads((RESEARCH / "阶段四配对功率矩独立验收_20261130" / "相机协议.json").read_text(encoding="utf-8"))
CFG5 = json.loads((RESEARCH / "阶段五_物理标定与接收链_20261130" / "冻结协议.json").read_text(encoding="utf-8"))["camera"]
H, C_LIGHT = 6.62607015e-34, 299792458


def translate(img, kx, ky):
    n = img.shape[0]
    out = np.zeros_like(img)
    cs = slice(max(0, -kx), min(n, n - kx))
    rs = slice(max(0, -ky), min(n, n - ky))
    out[rs.start + ky:rs.stop + ky, cs.start + kx:cs.stop + kx] = img[rs, cs]
    return out


def bilinear_shift(img, sx, sy):
    kx, ky = math.floor(sx), math.floor(sy)
    ax, ay = sx - kx, sy - ky
    return ((1 - ax) * (1 - ay) * translate(img, kx, ky) + ax * (1 - ay) * translate(img, kx + 1, ky)
            + (1 - ax) * ay * translate(img, kx, ky + 1) + ax * ay * translate(img, kx + 1, ky + 1))


def moment(I, X, Y):
    return np.array([(I * X).sum(), (I * Y).sum()]) / I.sum()


def rebin(a, f):
    n = a.shape[0]
    return a.reshape(n // f, f, n // f, f).sum(axis=(1, 3))


def write(name, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(rows)


def main():
    if not (HERE / "判定.json").is_file():
        sys.exit("判定.json 不存在：按协议本脚本只在判定之后运行。")
    d = loadmat(RESEARCH / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat",
                variable_names=["ballistic", "Bmap", "Cmap", "static_scatter", "x_m", "t_s", "wave_seeds"])
    x = d["x_m"].ravel()
    t = d["t_s"].ravel()
    dx = x[1] - x[0]
    seeds = d["wave_seeds"].ravel().astype(int)
    X, Y = np.meshgrid(x, x)
    b, st = d["ballistic"], d["static_scatter"]
    bp = np.empty_like(b)
    joint = []
    for w, seed in enumerate(seeds):
        for f in range(b.shape[2]):
            c = moment(b[:, :, f, w], X, Y)
            bp[:, :, f, w] = b[:, :, f, w] + bilinear_shift(st, c[0] / dx, c[1] / dx)
            for name, F in (("B", d["Bmap"][:, :, f, w]), ("Bp", bp[:, :, f, w])):
                joint.append(dict(wave_seed=int(seed), frame=f + 1, field=name,
                                  joint_minus_ballistic_um=float(1e6 * np.hypot(*(moment(F, X, Y) - c)))))
    fields = {"D0": b, "B": d["Bmap"], "C": d["Cmap"], "Bp": bp}
    rows = []
    ex = 0.004
    for grid, mgn in enumerate(CAMP["magnifications"], start=1):
        ratio = int(round(CAMP["pixel_m"] / mgn / dx))
        ax = x.reshape(-1, ratio).mean(1)
        el = np.where(np.abs(ax) <= 0.003)[0]
        XX, YY = np.meshgrid(ax[el], ax[el])
        region = np.maximum(np.abs(XX), np.abs(YY)) >= CFG5["border_min_mm"] / 1000
        for w, seed in enumerate(seeds):
            for power in (1, 5):
                acc = {c: [] for c in fields}
                for f in range(len(t) - 1):
                    mu = ex / (2 * (t[f + 1] - t[f]))
                    tb = (1 - mu) * b[:, :, f, w] + mu * b[:, :, f + 1, w]
                    truth = moment(tb, X, Y)
                    for c, F in fields.items():
                        g = (1 - mu) * F[:, :, f, w] + mu * F[:, :, f + 1, w]
                        crop = rebin(g, ratio)[np.ix_(el, el)]
                        sig = crop * power * CAMP["optical_tap"] * ex * CAMP["quantum_efficiency"] / (H * C_LIGHT / CAMP["photon_wavelength_m"])
                        img = np.minimum(sig + CAMP["bg_e_per_s"][0] * ex + CAMP["dark_e_per_s"] * ex, CAMP["fullwell_e"])
                        img = np.maximum(0, img - np.median(img[region]))
                        acc[c].append(moment(img, XX, YY) - truth)
                row = dict(wave_seed=int(seed), grid=grid, power_mw=power)
                for c in fields:
                    e = np.array(acc[c])
                    row[f"nf_bias_rms_um_{c}"] = float(1e6 * np.sqrt(np.mean(np.sum(e ** 2, 1))))
                    row[f"nf_bias_mean_x_um_{c}"] = float(1e6 * e[:, 0].mean())
                    row[f"nf_bias_mean_y_um_{c}"] = float(1e6 * e[:, 1].mean())
                rows.append(row)
                print("NF", {k: (round(v, 3) if isinstance(v, float) else v) for k, v in row.items()})
    write("诊断_无噪声定位偏差.csv", rows)
    write("诊断_全窗联合质心偏移.csv", joint)
    for name in ("B", "Bp"):
        v = [r["joint_minus_ballistic_um"] for r in joint if r["field"] == name]
        print(f"JOINT {name}: rms {math.sqrt(np.mean(np.square(v))):.2f} um max {max(v):.2f} um over {len(v)} frames")


if __name__ == "__main__":
    main()
