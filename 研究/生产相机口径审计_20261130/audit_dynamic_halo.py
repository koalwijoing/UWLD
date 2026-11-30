"""对照（描述性）：全窗联合质心对远场光晕的敏感性是否只来自“光晕固定”。

数据：阶段四 5 m 短序列（连续光场与统计.mat，种子 638000–638002，20 帧，288² 网格、24 mm 窗口）。
逐帧比较三种全窗质心与弹道质心之差：
  固定静态光晕（ballistic + static_scatter，即生产口径）；
  直接动态散射（ballistic + scatter，含 MC 噪声）。
输出 结果/动态光晕全窗质心对照.csv。
"""
import csv
from pathlib import Path

import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
SRC = HERE.parent / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat"


def cen(F, X, Y):
    m = F.sum((0, 1))
    return np.stack([(F * X[:, :, None]).sum((0, 1)) / m, (F * Y[:, :, None]).sum((0, 1)) / m], -1)


def main():
    d = loadmat(SRC, variable_names=["x_m", "ballistic", "static_scatter", "scatter", "wave_seeds"])
    x = d["x_m"].ravel()
    X, Y = np.meshgrid(x, x)
    b, st, dyn = d["ballistic"], d["static_scatter"], d["scatter"]
    rows = []
    for w, s in enumerate(d["wave_seeds"].ravel().astype(int)):
        bb = b[:, :, :, w]
        cb = cen(bb, X, Y)
        for name, F in (("固定静态光晕", bb + st[:, :, None]), ("直接动态散射", bb + dyn[:, :, :, w])):
            dd = 1e6 * np.hypot(*(cen(F, X, Y) - cb).T)
            rows.append(dict(wave_seed=int(s), halo=name, frames=len(dd), beam_offset_rms_um=float(1e6 * np.sqrt((cb ** 2).sum(1).mean())),
                             delta_rms_um=float(np.sqrt((dd ** 2).mean())), delta_max_um=float(dd.max())))
            print(rows[-1])
    with (HERE / "结果" / "动态光晕全窗质心对照.csv").open("w", newline="", encoding="utf-8-sig") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0]))
        wr.writeheader()
        wr.writerows(rows)


if __name__ == "__main__":
    main()
