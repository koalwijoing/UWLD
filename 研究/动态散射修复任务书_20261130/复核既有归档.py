"""Read original MAT files only. Reproduce the order attribution and direction-support audit."""
from pathlib import Path
import csv
import hashlib
import numpy as np
from scipy.io import loadmat

HERE = Path(__file__).resolve().parent
P6 = HERE.parent / "阶段六_逐路径动态CIR原型_20261130"
R2 = HERE.parent / "阶段六第二轮_20261130"
GROUPS = (681001, 681002, 681003, 681004)
N = 144
HALF = 0.012
L = 5.0


def manifest(path):
    with path.open(encoding="utf-8-sig", newline="") as file:
        return {row["file"].replace(chr(92), "/"): row["sha256"].lower() for row in csv.DictReader(file)}


def verified(path, index, key):
    assert hashlib.sha256(path.read_bytes()).hexdigest() == index[key], path


def make_maps(d):
    ev = d["events"]
    ev = ev[ev[:, 18] == 1]
    xy = ev[:, 4:6]
    ij = np.floor((xy + HALF) * (N / (2 * HALF))).astype(int)
    assert ((ij >= 0) & (ij < N)).all()
    all_map = np.zeros((N, N))
    one_map = np.zeros_like(all_map)
    order1 = ev[:, 1] == 1
    assert (ev[:, 1] >= 1).all()
    np.add.at(all_map, (ij[:, 1], ij[:, 0]), ev[:, 17])
    np.add.at(one_map, (ij[order1, 1], ij[order1, 0]), ev[order1, 17])
    archived = d["map_w"].reshape(N, 2, N, 2).sum(axis=(1, 3))
    np.testing.assert_allclose(all_map, archived, rtol=2e-12, atol=1e-21)
    return all_map, one_map


def outside_proposal(d):
    ev = d["events"]
    ev = ev[(ev[:, 18] == 1) & (ev[:, 2] == 2)]
    if len(ev) == 0:
        return 0, 0, 0.0, 0.0, 0.0
    hist = d["history"]
    width = 1 + int(hist[:, 1].max())
    hkey = hist[:, 0].astype(int)*width + hist[:, 1].astype(int)
    ekey = ev[:, 0].astype(int)*width + ev[:, 1].astype(int)
    ix = np.argsort(hkey)
    selected = ix[np.searchsorted(hkey[ix], ekey)]
    assert len(np.unique(hkey)) == len(hkey) and np.array_equal(hkey[selected], ekey)
    x = hist[selected, 2:5]
    v = ev[:, 10:13]
    fwd = v[:, 2] > 0
    margin = np.zeros(len(ev))
    xy = x[fwd, :2] + (L-x[fwd, 2:3]) * v[fwd, :2] / v[fwd, 2:3]
    margin[fwd] = np.abs(xy).max(axis=1) - HALF
    # Exclude a 10 nm band to protect the numerical boundary classification.
    outside = (~fwd) | (margin > 1e-8)
    return len(ev), int(outside.sum()), ev[outside, 17].sum(), ev[:, 17].sum(), max(0.0, margin.max())


def write_csv(name, rows):
    with (HERE / name).open("w", newline="", encoding="utf-8-sig") as file:
        writer = csv.DictWriter(file, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def analytic_examples():
    # No photon transport. Isotropic single collision, last straight segment lossless.
    d = 1.0
    area = 4 * (.012**2 - .008**2)
    beta = .35
    p = 1 / (4*np.pi)
    r_aux = np.hypot(d, .010)
    wrong_q_outer = r_aux**3/(area*d)
    old_w = p / ((1-beta)*p + beta*wrong_q_outer)
    axis_w = p / ((1-beta)*p)
    def corner(x,y):
        return np.arctan2(x*y, d*np.sqrt(d*d+x*x+y*y))
    edges = np.linspace(-.012,.012,N+1)
    x, y = np.meshgrid(edges,edges)
    omega = np.diff(np.diff(corner(x,y),axis=1),axis=0)
    omega_exact = 4*corner(.012,.012)
    assert (omega>0).all()
    np.testing.assert_allclose(omega.sum(),omega_exact,rtol=1e-12)
    print("axial sample old vs corrected weight:",old_w,axis_w)
    print("reference isotropic window fraction:",p*omega.sum())


def run():
    analytic_examples()
    base_index = manifest(P6 / "SHA256.csv")
    r2_index = manifest(R2 / "原始数据位置与SHA256.csv")
    u = (np.arange(N)+0.5)*(2*HALF/N) - HALF
    reach = np.maximum(abs(u[:, None]), abs(u[None, :]))
    masks = {"全窗": np.ones((N,N), dtype=bool), "中心": reach <= .003, "外围": reach > .008}
    rows, logs = [], []
    for wave in (638000,638001,638002):
        for frame in (1,2,51):
            all_maps, ones = [], []
            for group in GROUPS:
                name = f"legacy_{wave}_{frame:03d}_{group}.mat"
                path = P6 / "原始" / name
                verified(path, base_index, "原始/"+name)
                d = loadmat(path, variable_names=["events","history","map_w","closure_rel"])
                amap, omap = make_maps(d)
                all_maps.append(amap)
                ones.append(omap)
                count, out, pw, total, maximum = outside_proposal(d)
                rec = dict(wave=wave, frame=frame, mc=group, conditional_hits=count,
                           outside_hits=out, outside_w=pw, all_conditional_window_w=total,
                           max_straight_overshoot_m=maximum, legacy_closure_rel=d["closure_rel"].item())
                for variant in ("outer","strat"):
                    fn = f"{variant}_{wave}_{frame:03d}_{group}.mat"
                    rp = R2 / "原始" / fn
                    verified(rp, r2_index, fn)
                    rec[variant+"_closure_rel"] = loadmat(rp, variable_names=["closure_rel"])["closure_rel"].item()
                logs.append(rec)
            A = np.stack(all_maps)
            B = np.stack(ones)
            for region, mask in masks.items():
                x = A[:,mask]
                one = B[:,mask]
                high = x-one
                dx = x-x.mean(axis=0)
                d1 = one-one.mean(axis=0)
                frac_cov = np.sum(d1*dx)/np.sum(dx**2)
                den = np.linalg.norm(x.mean(axis=0))
                ref_se = lambda arr: np.linalg.norm(arr.std(axis=0, ddof=1))/(np.sqrt(len(arr))*den)
                rows.append(dict(wave=wave,frame=frame,region=region,groups=len(x),
                                 order1_power_pct=100*one.sum()/x.sum(),order1_cov_pct=100*frac_cov,
                                 scatter_L2_se_pct=100*ref_se(x),higher_only_same_den_pct=100*ref_se(high)))
    write_csv("按散射次数复算.csv", rows)
    write_csv("方向支撑与账本核查.csv", logs)
    for region in masks:
        region_rows = [r for r in rows if r["region"] == region]
        print(region, {k: np.round([min(r[k] for r in region_rows),max(r[k] for r in region_rows)],3)
                       for k in ("order1_power_pct","order1_cov_pct","scatter_L2_se_pct","higher_only_same_den_pct")})
    print("support n, hits, largest straight overshoot [um]:",
          sum(r["conditional_hits"] for r in logs), sum(r["outside_hits"] for r in logs),
          max(r["max_straight_overshoot_m"] for r in logs)*1e6)
    print("closure medians", {k: np.median([r[k+"_closure_rel"] for r in logs]) for k in ("legacy","outer","strat")})


if __name__ == "__main__":
    run()

