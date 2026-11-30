"""R3 接管检查：144² 全窗/中心 L2 按散射阶次分解（只读）。

由逐条接收事件重建 144² 散射功率图（与归档 map_w 逐位核对），比较 legacy 与 R3 v2
在“全部阶次”和“仅一阶”下的 L2 = ||SE||₂/||mean||₂（4 个 MC 组）。
一阶碰撞点、入射方向和入段权重在两种设计中逐位相同，因此一阶 L2 的差别只来自末段方向提议；
全部阶次 L2 的额外差别来自续行外围重要性采样（β=0.35）的累积权重。
"""
from pathlib import Path
import csv
import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
RES = HERE.parent
S6 = RES / "阶段六_逐路径动态CIR原型_20261130" / "原始"
R3 = RES / "动态散射_R3_估计器验证" / "原始"
N, HALF = 144, 0.012
SEEDS = (681001, 681002, 681003, 681004)


def maps(path, max_order=None, min_order=1):
    d = loadmat(path, variable_names=["events", "map_w"])
    ev = d["events"]
    ev = ev[ev[:, 18] == 1]
    ij = np.floor((ev[:, 4:6] + HALF) * (N / (2 * HALF))).astype(int)
    full = np.zeros((N, N))
    np.add.at(full, (ij[:, 1], ij[:, 0]), ev[:, 17])
    archived = d["map_w"].reshape(N, 2, N, 2).sum(axis=(1, 3))
    np.testing.assert_allclose(full, archived, rtol=2e-12, atol=1e-21)
    keep = ev[:, 1] >= min_order
    if max_order is not None:
        keep &= ev[:, 1] <= max_order
    part = np.zeros((N, N))
    np.add.at(part, (ij[keep, 1], ij[keep, 0]), ev[keep, 17])
    return part


def l2(stack, mask):
    mean = stack.mean(0)
    se = stack.std(0, ddof=1) / np.sqrt(len(stack))
    return 100 * np.linalg.norm(se[mask]) / np.linalg.norm(mean[mask])


def run():
    u = (np.arange(N) + 0.5) * (2 * HALF / N) - HALF
    reach = np.maximum(abs(u[:, None]), abs(u[None, :]))
    masks = {"全窗": np.ones((N, N), bool), "中心": reach <= .003}
    rows = []
    cases = {"legacy": [S6 / f"legacy_638000_001_{s}.mat" for s in SEEDS],
             "r3v2": [R3 / f"r3v2_78db505fe7d5507e_638000_001_{s}.mat" for s in SEEDS]}
    for name, files in cases.items():
        for label, kw in (("全部阶次", {}), ("仅一阶", {"max_order": 1}), ("二阶及以上", {"min_order": 2})):
            stack = np.stack([maps(f, **kw) for f in files])
            for region, mask in masks.items():
                rows.append(dict(design=name, orders=label, region=region, L2_pct=l2(stack, mask),
                                 power_share=stack[:, mask].sum() / np.stack([maps(f) for f in files])[:, mask].sum()))
    with (HERE / "L2按阶次分解.csv").open("w", newline="", encoding="utf-8-sig") as fh:
        w = csv.DictWriter(fh, fieldnames=list(rows[0]))
        w.writeheader()
        w.writerows(rows)
    for r in rows:
        print("L2", r["design"], r["orders"], r["region"], "%.2f%%" % r["L2_pct"], "share %.4f" % r["power_share"])


def order1_identity():
    """两份归档共有父包的首次碰撞前缀是否逐位相同（位置、入射方向、累积弧长、折射率积分）。"""
    total, worst = 0, 0.0
    for s in SEEDS:
        a = loadmat(S6 / f"legacy_638000_001_{s}.mat", variable_names=["history"])["history"]
        b = loadmat(R3 / f"r3v2_78db505fe7d5507e_638000_001_{s}.mat", variable_names=["history"])["history"]
        pa = {int(r[0]): r for r in a[a[:, 1] == 1]}
        pb = {int(r[0]): r for r in b[b[:, 1] == 1]}
        common = sorted(set(pa) & set(pb))
        d = max(np.abs(pa[k][2:10] - pb[k][2:10]).max() for k in common)
        total += len(common)
        worst = max(worst, d)
        print("ORDER1", s, "legacy", len(pa), "r3v2", len(pb), "common", len(common), "max_abs_diff", d)
    print("ORDER1 total_common", total, "max_abs_diff", worst)


if __name__ == "__main__":
    run()
    order1_identity()
