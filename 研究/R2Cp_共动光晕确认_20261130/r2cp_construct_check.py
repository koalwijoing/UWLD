"""R2-C′ 起草前的构造可行性核对（只读光场，不成像、不定位、不读取任何定位结果）。

B′ = 动态弹道 + 逐帧平移到弹道质心的静态光晕。核对：
1. Bmap 与 ballistic + static_scatter 逐位相同（B′ 零平移回归的前提）；
2. 双线性平移（整数部分零填充平移，小数部分四图加权）：零平移逐位复原；
3. 各帧平移量范围；平移后总功率守恒、非负、质心与弹道质心之差；
4. B′ 的全窗联合质心与弹道质心之差（对照生产口径的固定光晕）。
"""
import math
from pathlib import Path

import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
SRC = HERE.parent / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat"


def translate(img, kx, ky):
    """整数平移：列（x）移 kx、行（y）移 ky，零填充；与 10 m 研究冻结的 translate 同一约定。"""
    n = img.shape[0]
    out = np.zeros_like(img)
    cs = slice(max(0, -kx), min(n, n - kx))
    rs = slice(max(0, -ky), min(n, n - ky))
    out[rs.start + ky:rs.stop + ky, cs.start + kx:cs.stop + kx] = img[rs, cs]
    return out


def bilinear_shift(img, sx, sy):
    """按像元数 (sx, sy) 平移；sx = sy = 0 时逐位返回原图。"""
    kx, ky = math.floor(sx), math.floor(sy)
    ax, ay = sx - kx, sy - ky
    return ((1 - ax) * (1 - ay) * translate(img, kx, ky) + ax * (1 - ay) * translate(img, kx + 1, ky)
            + (1 - ax) * ay * translate(img, kx, ky + 1) + ax * ay * translate(img, kx + 1, ky + 1))


def centroid(F, x):
    m = F.sum()
    return np.array([F.sum(axis=0) @ x, F.sum(axis=1) @ x]) / m


def main():
    d = loadmat(SRC, variable_names=["x_m", "ballistic", "static_scatter", "Bmap", "wave_seeds"])
    x = d["x_m"].ravel()
    dx = x[1] - x[0]
    b, st, bm = d["ballistic"], d["static_scatter"], d["Bmap"]
    X, Y = np.meshgrid(x, x)
    fov = (np.abs(X) <= 0.003) & (np.abs(Y) <= 0.003)
    print("Bmap == ballistic + static_scatter bitwise:", bool(np.array_equal(bm, b + st[:, :, None, None])))
    print("zero shift bitwise:", bool(np.array_equal(bilinear_shift(st, 0.0, 0.0), st)))
    ch = centroid(st, x)
    print(f"grid n={x.size} pitch={1e6 * dx:.3f} um span ±{1e3 * x[-1]:.3f} mm; static halo full-window centroid "
          f"({1e6 * ch[0]:.2f}, {1e6 * ch[1]:.2f}) um")
    for ref_name, ref in (("origin", np.zeros(2)), ("halo_centroid", ch)):
        shifts, sums, neg, jfix, jco, fov_share, fov_off = [], [], [], [], [], [], []
        for w in range(b.shape[3]):
            for f in range(b.shape[2]):
                bb = b[:, :, f, w]
                cb = centroid(bb, x)
                sx, sy = (cb - ref) / dx
                sp = bilinear_shift(st, sx, sy)
                shifts.append(1e6 * math.hypot(*(cb - ref)))
                sums.append(sp.sum() / st.sum() - 1)
                neg.append(sp.min())
                jfix.append(1e6 * np.hypot(*(centroid(bb + st, x) - cb)))
                jco.append(1e6 * np.hypot(*(centroid(bb + sp, x) - cb)))
                fov_share.append(sp[fov].sum() / bb[fov].sum())
                inside = np.where(fov, sp, 0.0)
                fov_off.append(1e6 * np.hypot(*(centroid(inside, x) - cb)))
        print(f"[{ref_name}] frames {len(shifts)}; shift um min {min(shifts):.1f} median {np.median(shifts):.1f} max {max(shifts):.1f}; "
              f"halo power change max |rel| {max(abs(v) for v in sums):.2e} (zero-filled strip only); min value {min(neg):.1e}")
        print(f"[{ref_name}] FOV halo/ballistic share {100 * min(fov_share):.3f}-{100 * max(fov_share):.3f}% "
              f"(static {100 * np.mean([st[fov].sum() / b[:, :, f, w][fov].sum() for w in range(b.shape[3]) for f in range(b.shape[2])]):.3f}%); "
              f"FOV halo centroid - beam centroid RMS {math.sqrt(np.mean(np.square(fov_off))):.1f} um")
        print(f"[{ref_name}] full-window joint centroid - ballistic centroid: fixed halo RMS {math.sqrt(np.mean(np.square(jfix))):.2f} um, "
              f"co-moving halo RMS {math.sqrt(np.mean(np.square(jco))):.2f} um (max {max(jco):.2f})")
    st_fov_off = [1e6 * np.hypot(*(centroid(np.where(fov, st, 0.0), x) - centroid(b[:, :, f, w], x)))
                  for w in range(b.shape[3]) for f in range(b.shape[2])]
    print(f"[fixed] FOV halo centroid - beam centroid RMS {math.sqrt(np.mean(np.square(st_fov_off))):.1f} um")


if __name__ == "__main__":
    main()
