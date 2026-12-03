"""独立复核用的相机辅助函数（自行实现，不导入原作者脚本）。

- 相机像元坐标与视场裁剪（按倍率把 288² 原生网格的 ratio×ratio 块合并，取 |x|,|y| ≤ 3 mm）；
- 曝光中点插值的真值（弹道图全窗光强质心）；
- 中值扣除 + 三种简单定位法（最大值位置、灰度质心、20% 阈值质心）；最大值位置按 MATLAB 列优先取第一个最大值；
- 期望信号（不含背景与暗电流，只用于共同随机数单调性核对：两工况的背景相同，期望电子数之差与视场光功率之差同号）。
"""
from pathlib import Path
import json
import numpy as np
from scipy.io import loadmat

RES = Path(__file__).resolve().parents[2]
CAMP = json.loads((RES / "阶段四配对功率矩独立验收_20261130" / "相机协议.json").read_text(encoding="utf-8"))
CFG5 = json.loads((RES / "阶段五_物理标定与接收链_20261130" / "冻结协议.json").read_text(encoding="utf-8"))["camera"]
LIGHT = RES / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat"


def load_light(names=("ballistic", "Bmap", "Cmap", "static_scatter", "scatter", "joint_SE_W", "x_m", "t_s", "wave_seeds")):
    d = loadmat(LIGHT, variable_names=list(names))
    out = {k: d[k] for k in names}
    out["x_m"] = out["x_m"].ravel().astype(float)
    out["t_s"] = out["t_s"].ravel().astype(float)
    out["wave_seeds"] = out["wave_seeds"].ravel().astype(int)
    return out


class Geometry:
    def __init__(self, x, grid):
        mgn = CAMP["magnifications"][grid - 1]
        dx = x[1] - x[0]
        self.ratio = int(round(CAMP["pixel_m"] / mgn / dx))
        assert abs(CAMP["pixel_m"] / mgn / dx - self.ratio) < 1e-10
        ax = x.reshape(-1, self.ratio).mean(1)
        self.el = np.flatnonzero(np.abs(ax) <= 0.003)
        self.xc = ax[self.el]
        self.XX, self.YY = np.meshgrid(self.xc, self.xc)          # 列为 x，行为 y
        self.region = np.maximum(np.abs(self.XX), np.abs(self.YY)) >= CFG5["border_min_mm"] / 1000
        self.pixel = self.xc[1] - self.xc[0]                       # 物方相机像元（成功判据半径）
        self.n = len(x)

    def crop(self, img288):
        r = self.ratio
        a = img288.reshape(self.n // r, r, self.n // r, r).sum(axis=(1, 3)) if r > 1 else img288
        return a[np.ix_(self.el, self.el)]


def interp(F, f, w, mu):
    """曝光中点插值：F[:, :, f, w] 与下一帧（f 为 0 起点）。"""
    return (1 - mu) * F[:, :, f, w] + mu * F[:, :, f + 1, w]


def centroid(I, X, Y):
    s = I.sum()
    return np.array([(I * X).sum() / s, (I * Y).sum() / s])


def locate(sig, X, Y, method):
    peak = sig.max()
    if not np.isfinite(peak) or peak <= 0:
        return np.array([np.nan, np.nan])
    if method == 1:
        k = np.argmax(sig.ravel(order="F"))                       # MATLAB max：列优先第一个
        i, j = np.unravel_index(k, sig.shape, order="F")
        return np.array([X[i, j], Y[i, j]])
    if method == 2:
        return centroid(sig, X, Y)
    if method == 3:
        return centroid(sig * (sig >= 0.2 * peak), X, Y)
    raise ValueError(method)


def median_corrected(img, geo):
    return np.maximum(0.0, img - np.median(img[geo.region]))
