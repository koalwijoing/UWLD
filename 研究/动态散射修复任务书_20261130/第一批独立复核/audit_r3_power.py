"""Recompute paired R3 comparisons from hash-verified MATLAB archives."""
from pathlib import Path
import csv
import hashlib

import numpy as np
from scipy.io import loadmat
from scipy.stats import t

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parents[1]
R3 = RESEARCH / "动态散射_R3_估计器验证"
P6 = RESEARCH / "阶段六_逐路径动态CIR原型_20261130"


def verify(root, manifest, raw):
    with (root / manifest).open(encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    for row in rows:
        path = root / ("原始" if raw else "") / row["file"]
        assert path.stat().st_size == int(row["bytes"]), path
        assert hashlib.sha256(path.read_bytes()).hexdigest() == row["sha256"].lower(), path
    return len(rows)


def run():
    print("verified R3:", verify(R3, "SHA256.csv", False), verify(R3, "原始数据位置与SHA256.csv", True))
    rows = []
    for frame in (1, 2, 51):
        base, case, closure = [], [], []
        for seed in range(681001,681005):
            suffix = f"638000_{frame:03d}_{seed}.mat"
            data = loadmat(P6 / "原始" / ("legacy_"+suffix),variable_names=["score_w"])
            base.append(np.sum(data["score_w"],axis=0)[:3]*1e6)
            data = loadmat(R3 / "原始" / ("r3_"+suffix),variable_names=["score_w","closure_rel"])
            case.append(np.sum(data["score_w"],axis=0)[:3]*1e6)
            closure.append(data["closure_rel"].item())
        base = np.stack(base)
        case = np.stack(case)
        n = len(case)
        diff = case-base
        half = lambda a,q: t.ppf(q,n-1)*a.std(axis=0,ddof=1)/np.sqrt(n)
        # Paired TOST against +/-5% of mean legacy, retaining denominator uncertainty.
        # Positive contrasts imply the two inequalities required for equivalence.
        lower = case-.95*base
        upper = 1.05*base-case
        bounds = np.minimum(lower.mean(0)-half(lower,.95),upper.mean(0)-half(upper,.95))
        for j,name in enumerate(("window","R3mm","R055mm")):
            delta = diff[:,j].mean()
            lo,hi = delta-half(diff,.975)[j],delta+half(diff,.975)[j]
            rows.append(dict(frame=frame,region=name,legacy_uW=base[:,j].mean(),
                             r3_uW=case[:,j].mean(),diff_uW=delta,lo95_uW=lo,hi95_uW=hi,
                             r3mm_equivalent_within_5pct=(bool(bounds[j]>0) if j==1 else "")))
        c = np.array(closure)*100
        print("closure",frame,"mean %",c.mean(),"half95 pp",half(c,.975))
    with (HERE / "配对功率复算.csv").open("w",newline="",encoding="utf-8-sig") as f:
        writer=csv.DictWriter(f,fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    for row in rows:
        print(row)


if __name__ == "__main__":
    run()

