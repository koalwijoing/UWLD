"""R3-T 独立快照确认：事后诊断（判定之后运行，不参与判定；判定见 判定.json）。

1. 重尾敏感性：用逐父包方差（每快照 98,304 个父包）代替 12 个组总量的组间方差，重算配对差 SE 与 3 mm TOST 统计量。
   组间方差只有 11 个自由度，父包贡献重尾时常被低估；逐父包方差把罕见的大权重父包也计入。
2. 两个未调整 95% 区间不含 0 的格子（S3 全窗、S4 3 mm）：配对差按碰撞阶次分解（普通命中两设计逐位相同，差只来自条件连接）。
"""
from pathlib import Path
import csv
import hashlib
import json
import numpy as np
from scipy.io import loadmat
from scipy import stats

HERE = Path(__file__).resolve().parent
RAW = HERE / "原始"
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))
V = json.loads((HERE / "判定.json").read_text(encoding="utf-8"))
NP = 8192
COLS = {"window": 18, "R3mm": 19, "R055mm": 20}
MARGIN = 0.05
INDEX = {r["file"]: r["sha256"].lower()
         for r in csv.DictReader((HERE / "原始数据位置与SHA256.csv").open(encoding="utf-8-sig"))}


def events(design, s, seed):
    name = f"{design}_{V['tag']}_{s['wave_seed']}_{s['frame']:03d}_{seed}.mat"
    p = RAW / name
    assert hashlib.sha256(p.read_bytes()).hexdigest() == INDEX[name], name
    return loadmat(p, variable_names=["events"])["events"]


def per_parent(E, col, keep=None):
    k = E[:, col] == 1
    if keep is not None:
        k &= keep
    x = np.zeros(NP)
    np.add.at(x, E[k, 0].astype(int) - 1, E[k, 17])
    return x


def main():
    tcrit = stats.t.ppf(0.95, 11)
    sens, orders = [], []
    for s in PROTO["snapshots"]:
        L = [events("legacy", s, seed) for seed in s["mc_seeds"]]
        R = [events("r3t", s, seed) for seed in s["mc_seeds"]]
        n = len(L)
        for reg, col in COLS.items():
            a = np.concatenate([per_parent(e, col) for e in L])
            b = np.concatenate([per_parent(e, col) for e in R])
            m = a.sum() / n                       # legacy 组均值
            d = b - a
            se_parent = np.sqrt(NP) * d.std(ddof=1) / np.sqrt(n)
            lc, uc = b - (1 - MARGIN) * a, (1 + MARGIN) * a - b
            tl = lc.sum() / n / (np.sqrt(NP) * lc.std(ddof=1) / np.sqrt(n))
            tu = uc.sum() / n / (np.sqrt(NP) * uc.std(ddof=1) / np.sqrt(n))
            row = dict(snapshot=s["id"], region=reg, diff_pct=100 * d.sum() / n / m,
                       se_parent_pct=100 * se_parent / m, z_diff0=d.sum() / n / se_parent,
                       ci95_parent_lo_pct=100 * (d.sum() / n - 1.96 * se_parent) / m,
                       ci95_parent_hi_pct=100 * (d.sum() / n + 1.96 * se_parent) / m)
            if reg == "R3mm":
                row.update(tost_t_lower_parent=tl, tost_t_upper_parent=tu, tost_pass_parent_vs_t11=bool(min(tl, tu) > tcrit))
            sens.append(row)
        for sid, reg in (("S3", "window"), ("S4", "R3mm")):
            if s["id"] != sid:
                continue
            col = COLS[reg]
            m = np.mean([per_parent(e, col).sum() for e in L])
            for label, sel in (("一阶", lambda e: (e[:, 2] == 2) & (e[:, 1] == 1)),
                               ("二阶", lambda e: (e[:, 2] == 2) & (e[:, 1] == 2)),
                               ("三阶及以上", lambda e: (e[:, 2] == 2) & (e[:, 1] >= 3)),
                               ("普通命中", lambda e: e[:, 2] != 2)):
                a = np.concatenate([per_parent(e, col, sel(e)) for e in L])
                b = np.concatenate([per_parent(e, col, sel(e)) for e in R])
                d = b - a
                se = np.sqrt(NP) * d.std(ddof=1) / np.sqrt(n)
                orders.append(dict(snapshot=sid, region=reg, part=label, legacy_share_pct=100 * a.sum() / n / m,
                                   diff_pct=100 * d.sum() / n / m, se_parent_pct=100 * se / m,
                                   z=(d.sum() / n / se) if se > 0 else 0.0))
    for name, rows in (("探索_重尾敏感性.csv", sens), ("探索_阶次分解.csv", orders)):
        fields = list(dict.fromkeys(k for r in rows for k in r))
        with (HERE / name).open("w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=fields, restval="")
            w.writeheader()
            w.writerows(rows)
    for r in sens:
        print("SENS", {k: (round(float(v), 4) if isinstance(v, (float, np.floating)) else v) for k, v in r.items()})
    for r in orders:
        print("ORDER", {k: (round(float(v), 4) if isinstance(v, (float, np.floating)) else v) for k, v in r.items()})


if __name__ == "__main__":
    main()
