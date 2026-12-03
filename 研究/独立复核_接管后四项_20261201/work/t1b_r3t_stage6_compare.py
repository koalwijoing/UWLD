"""独立复核 T1b：R3-T 报告 §5 对阶段六归档的说法（只读）。

报告说法：
- 本轮 legacy 3 mm 功率比阶段六归档（每快照 4 组）高 0.9%–5.7%，去掉普通命中后高 0.9%–4.1%；
- 阶段六 9 个快照共用 MC 种子 681001–681004，4 个组总量相对各自均值的偏差逐组相同
  （681001 组都低约 4%–5%，681003 组都高约 4%–5%），快照间相关系数 0.993；4 组均值的标准误约 2.1%。
输出追加到 ../01_R3T_重算核对表.csv 之外的单独表 ../01b_R3T_阶段六对照.csv。
"""
from pathlib import Path
import csv
import itertools
import json
import numpy as np
from scipy.io import loadmat

OUT = Path(__file__).resolve().parents[1]
RES = OUT.parent
S6 = RES / "阶段六_逐路径动态CIR原型_20261130" / "原始"
D = RES / "R3T_独立快照确认_20261130"
PROTO = json.loads((D / "冻结协议.json").read_text(encoding="utf-8"))
TAG = "6d2d24457bf3be00"
ROWS = []


def add(item, reported, recomputed, ok, note=""):
    ROWS.append(dict(item=item, reported=reported, recomputed=recomputed, result="一致" if ok else "不一致", note=note))
    print(("OK  " if ok else "BAD ") + f"{item}: reported={reported} recomputed={recomputed} {note}")


def tot3(path, drop_ordinary=False):
    E = np.asarray(loadmat(path, variable_names=["events"])["events"], float)
    k = E[:, 19] > 0
    if drop_ordinary:
        k &= E[:, 2] == 2
    return float(E[k, 17].sum())


def main():
    seeds6 = (681001, 681002, 681003, 681004)
    snaps = [(w, f) for w in (638000, 638001, 638002) for f in (1, 2, 51)]
    M = np.array([[tot3(S6 / f"legacy_{w}_{f:03d}_{s}.mat") for s in seeds6] for w, f in snaps])
    dev = M / M.mean(1, keepdims=True) - 1
    print("stage6 3mm group deviation (%)\n", np.round(100 * dev, 2))
    lo1, hi1 = 100 * dev[:, 0].min(), 100 * dev[:, 0].max()
    lo3, hi3 = 100 * dev[:, 2].min(), 100 * dev[:, 2].max()
    add("阶段六 681001 组相对快照均值偏差 (%)", "都低约 4%–5%", f"{lo1:.2f} 至 {hi1:.2f}", hi1 < -3.5 and lo1 > -5.5)
    add("阶段六 681003 组相对快照均值偏差 (%)", "都高约 4%–5%", f"{lo3:.2f} 至 {hi3:.2f}", lo3 > 3.5 and hi3 < 5.5)
    cors = [np.corrcoef(dev[i], dev[j])[0, 1] for i, j in itertools.combinations(range(len(snaps)), 2)]
    add("阶段六 9 个快照组偏差两两相关（36 对）", "0.993", f"平均 {np.mean(cors):.3f}，最小 {np.min(cors):.3f}，中位 {np.median(cors):.3f}",
        abs(np.mean(cors) - 0.993) < 0.005 or abs(np.median(cors) - 0.993) < 0.005,
        "报告未写相关系数的定义；此处按 4 维组偏差向量两两 Pearson 相关")
    se4 = 100 * np.mean(M.std(1, ddof=1) / np.sqrt(4) / M.mean(1))
    add("阶段六 4 组均值的标准误 (%)", "约 2.1", f"{se4:.2f}（9 快照平均）", abs(se4 - 2.1) < 0.25)
    rel, rel_no = [], []
    for s in PROTO["snapshots"]:
        w, f = s["wave_seed"], s["frame"]
        mine = np.mean([tot3(D / "原始" / f"legacy_{TAG}_{w}_{f:03d}_{seed}.mat") for seed in s["mc_seeds"]])
        mine_no = np.mean([tot3(D / "原始" / f"legacy_{TAG}_{w}_{f:03d}_{seed}.mat", True) for seed in s["mc_seeds"]])
        arch = np.mean([tot3(S6 / f"legacy_{w}_{f:03d}_{x}.mat") for x in seeds6])
        arch_no = np.mean([tot3(S6 / f"legacy_{w}_{f:03d}_{x}.mat", True) for x in seeds6])
        rel.append(100 * (mine / arch - 1))
        rel_no.append(100 * (mine_no / arch_no - 1))
        print(s["id"], f"{rel[-1]:+.2f}% (no ordinary {rel_no[-1]:+.2f}%)")
    add("本轮 legacy 3 mm 比阶段六归档 (%)", "高 0.9%–5.7%", f"{min(rel):+.2f} 至 {max(rel):+.2f}",
        abs(min(rel) - 0.9) < 0.05 and abs(max(rel) - 5.7) < 0.05)
    add("去掉普通命中后 (%)", "高 0.9%–4.1%", f"{min(rel_no):+.2f} 至 {max(rel_no):+.2f}",
        abs(min(rel_no) - 0.9) < 0.05 and abs(max(rel_no) - 4.1) < 0.05)
    with open(OUT / "01b_R3T_阶段六对照.csv", "w", newline="", encoding="utf-8-sig") as fh:
        wr = csv.DictWriter(fh, fieldnames=list(ROWS[0].keys()))
        wr.writeheader()
        wr.writerows(ROWS)
    print(f"T1b DONE rows={len(ROWS)} not_ok={sum(r['result'] != '一致' for r in ROWS)}")


if __name__ == "__main__":
    main()
