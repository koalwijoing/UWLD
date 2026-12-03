"""Post-process the sensitivity sweeps: analytic checks, internal consistency, link budget.

Inputs: full/sensitivity_physical.csv, full/sensitivity_equivalent.csv (sensitivity_sweep.m).
Outputs (UTF-8 CSV): 灵敏度汇总.csv, 解析核对.csv, 链路预算.csv; check lines on stdout.

Analytic references (equivalent and physical noise, both Gaussian with known levels; signal shot noise
is negligible at these powers): Gray M-PAM exact BER, M-PPM by numerical integration of the max-slot
symbol decision with orthogonal-signal bit mapping. Noise RMS scales with sqrt(sample rate / 100 Mb/s).
Link budget (ballistic only): P_rx,avg = P_tx,avg * exp(-c L) * eta_ap, eta_ap = 1 - exp(-2 a^2 / w^2)
with a = w = 50 mm (w(L) stays 50 mm up to 300 m at 450 nm); average-power limit 50 W for all formats,
or 100 W peak (P_tx,avg = 100 W / peak-to-mean ratio: 2 for OOK/PAM/OFDM, M for M-PPM).
"""
import csv
import math
from pathlib import Path

import numpy as np
from scipy import integrate, special

here = Path(__file__).resolve().parent
full = here / "full"
R_ETA = 0.30 * 0.80
SIGMA = {"equivalent": 20e-6, "physical": 1e-10 * math.sqrt(50e6)}
CODE = {"None": (1024, 1024), "RS": (1784, 2040), "Turbo": (1024, 3084), "LDPC": (32400, 64800)}
MODES = ["OOK", "4-PAM", "8-PAM", "2-PPM", "4-PPM", "8-PPM", "16-PPM", "DCO-OFDM", "DCO-OFDM-16QAM"]
FECS = ["None", "RS", "Turbo", "LDPC"]
TARGET = 3e-3


def spb(mode):
    if mode == "OOK":
        return 1.0
    if mode.endswith("PAM"):
        return 1.0 / math.log2(int(mode.split("-")[0]))
    if mode.endswith("PPM"):
        m = int(mode.split("-")[0])
        return m / math.log2(m)
    q = 16 if mode.endswith("16QAM") else 4
    return 80.0 / (31 * math.log2(q))


def peak_ratio(mode):
    return float(int(mode.split("-")[0])) if mode.endswith("PPM") else 2.0


def Q(x):
    return 0.5 * special.erfc(x / math.sqrt(2))


def gray(m):
    return [k ^ (k >> 1) for k in range(m)]


def pam_ber(p_avg, m, sigma):
    """Exact Gray M-PAM bit error rate, levels 0..2 P_avg (relative 2k/(M-1)), ML thresholds."""
    d = 2 * R_ETA * p_avg / (m - 1)
    g = gray(m)
    nb = int(math.log2(m))
    total = 0.0
    for k in range(m):
        for j in range(m):
            if j == k:
                continue
            lo = (j - k - 0.5) * d if j > 0 else -math.inf
            hi = (j - k + 0.5) * d if j < m - 1 else math.inf
            pj = Q(lo / sigma) - Q(hi / sigma) if math.isfinite(lo) else 1 - Q(hi / sigma)
            if not math.isfinite(hi):
                pj = Q(lo / sigma)
            total += pj * bin(g[k] ^ g[j]).count("1")
    return total / (m * nb)


def ppm_ber(p_avg, m, sigma):
    """M-PPM, pulse slot current M*R*eta*P_avg, max-slot decision, orthogonal bit mapping."""
    mu = m * R_ETA * p_avg / sigma
    f = lambda x: math.exp(-0.5 * (x - mu) ** 2) / math.sqrt(2 * math.pi) * (1 - Q(x)) ** (m - 1)
    pc, _ = integrate.quad(f, mu - 12, mu + 12, limit=200)
    ps = 1 - pc
    return ps * (m / 2) / (m - 1)


def analytic_dbm(mode, noise, rate):
    sigma = SIGMA[noise] * math.sqrt(rate * spb(mode) / 100e6)
    if mode == "OOK":
        fn = lambda p: pam_ber(p, 2, sigma)
    elif mode.endswith("PAM"):
        fn = lambda p: pam_ber(p, int(mode.split("-")[0]), sigma)
    elif mode.endswith("PPM"):
        fn = lambda p: ppm_ber(p, int(mode.split("-")[0]), sigma)
    else:
        return None
    lo, hi = -60.0, 20.0
    for _ in range(80):
        mid = 0.5 * (lo + hi)
        if fn(10 ** (mid / 10) * 1e-3) > TARGET:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


def load(noise):
    rows = list(csv.DictReader(open(full / f"sensitivity_{noise}.csv", encoding="utf-8")))
    return {(r["modulation"], r["fec"], r["threshold"]): r for r in rows}


data = {n: load(n) for n in ["physical", "equivalent"]}
summary = []
for noise, rows in data.items():
    for mode in MODES:
        for fec in FECS:
            post = rows[(mode, fec, "post")]
            pre = rows[(mode, "None", "post")] if fec == "None" else rows[(mode, fec, "pre")]
            summary.append({"noise_model": noise, "modulation": mode, "fec": fec,
                            "line_bps": float(pre["run_line_bps"]),
                            "post_fec_avg_dbm": float(post["required_avg_dbm"]),
                            "pre_fec_avg_dbm": float(pre["required_avg_dbm"]),
                            "post_fec_peak_dbm": float(post["required_avg_dbm"]) + 10 * math.log10(peak_ratio(mode)),
                            "post_points": int(post["points"]), "post_bits": int(post["bits_per_point"]),
                            "post_lo_ber": float(post["lo_ber"]), "post_hi_ber": float(post["hi_ber"])})
with open(here / "灵敏度汇总.csv", "w", encoding="utf-8", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(summary[0].keys()))
    w.writeheader()
    w.writerows(summary)
S = {(s["noise_model"], s["modulation"], s["fec"]): s for s in summary}

# 1) analytic checks for uncoded OOK, PAM, PPM at the uncoded line rate and at each code's line rate
checks = []
for noise in ["physical", "equivalent"]:
    for mode in MODES[:7]:
        for fec in FECS:
            s = S[(noise, mode, fec)]
            a = analytic_dbm(mode, noise, s["line_bps"])
            checks.append({"noise_model": noise, "modulation": mode, "line_bps": s["line_bps"],
                           "simulated_dbm": s["pre_fec_avg_dbm"], "analytic_dbm": a,
                           "difference_db": s["pre_fec_avg_dbm"] - a})
with open(here / "解析核对.csv", "w", encoding="utf-8", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(checks[0].keys()))
    w.writeheader()
    w.writerows(checks)
d = [abs(c["difference_db"]) for c in checks]
print(f"CHECK analytic (uncoded OOK/PAM/PPM, {len(checks)} curves incl. code line rates): "
      f"max |sim - analytic| = {max(d):.3f} dB, median {np.median(d):.3f} dB")
for c in sorted(checks, key=lambda c: -abs(c["difference_db"]))[:4]:
    print(f"  largest: {c['noise_model']} {c['modulation']} {c['line_bps']/1e6:.4g} Mb/s "
          f"sim {c['simulated_dbm']:.3f} analytic {c['analytic_dbm']:.3f} diff {c['difference_db']:+.3f} dB")

# 2) equivalent minus physical: 10 log10(20 uA / 0.7071 uA) = 14.515 dB when only Gaussian noise matters
expect = 10 * math.log10(SIGMA["equivalent"] / SIGMA["physical"])
for kind in ["post_fec_avg_dbm", "pre_fec_avg_dbm"]:
    diffs = {(m, f): S[("equivalent", m, f)][kind] - S[("physical", m, f)][kind] for m in MODES for f in FECS}
    non_ofdm = [v for (m, f), v in diffs.items() if not m.startswith("DCO")]
    ofdm = {k: v for k, v in diffs.items() if k[0].startswith("DCO")}
    print(f"CHECK equivalent - physical ({kind}): expected {expect:.3f} dB; non-OFDM "
          f"{min(non_ofdm):.3f}..{max(non_ofdm):.3f} dB; OFDM " +
          ", ".join(f"{m.replace('DCO-OFDM', 'OFDM')}/{f} {v:.2f}" for (m, f), v in ofdm.items()))

# 3) coding gain: post-FEC requirement vs uncoded at 100 Mb/s
for noise in ["physical"]:
    for fec in ["RS", "Turbo", "LDPC"]:
        g = [S[(noise, m, "None")]["post_fec_avg_dbm"] - S[(noise, m, fec)]["post_fec_avg_dbm"] for m in MODES]
        print(f"CHECK {noise} coding gain {fec} vs uncoded (optical dB): " +
              ", ".join(f"{m} {v:+.2f}" for m, v in zip(MODES, g)))

# 4) link budget, ballistic only
eta = 1 - math.exp(-2.0)
budget = []
for noise in ["physical", "equivalent"]:
    for mode in MODES:
        for fec in FECS:
            s = S[(noise, mode, fec)]
            for limit in ["average 50 W", "peak 100 W"]:
                ptx = 50.0 if limit.startswith("average") else 100.0 / peak_ratio(mode)
                for metric in ["post", "pre"]:
                    req = 10 ** (s[f"{metric}_fec_avg_dbm"] / 10) * 1e-3
                    row = {"noise_model": noise, "modulation": mode, "fec": fec, "power_limit": limit,
                           "threshold": metric, "tx_avg_w": ptx, "required_rx_avg_w": req}
                    for L in [100, 200, 300]:
                        row[f"c_max_{L}m"] = math.log(ptx * eta / req) / L
                        row[f"margin_db_{L}m_c0.05"] = 10 * math.log10(ptx * eta * math.exp(-0.05 * L) / req)
                    budget.append(row)
with open(here / "链路预算.csv", "w", encoding="utf-8", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(budget[0].keys()))
    w.writeheader()
    w.writerows(budget)
print("WROTE 灵敏度汇总.csv, 解析核对.csv, 链路预算.csv")

# printable tables
for noise in ["physical", "equivalent"]:
    print(f"\nTABLE post-FEC required average received power (dBm), {noise}")
    print("mode            " + "".join(f"{f:>8}" for f in FECS) + "   pre-FEC: RS  Turbo   LDPC")
    for m in MODES:
        print(f"{m:<16}" + "".join(f"{S[(noise, m, f)]['post_fec_avg_dbm']:8.2f}" for f in FECS) + "   " +
              "".join(f"{S[(noise, m, f)]['pre_fec_avg_dbm']:7.2f}" for f in ["RS", "Turbo", "LDPC"]))
for noise in ["physical", "equivalent"]:
    print(f"\nTABLE c_max (1/m), post-FEC, best code per modulation, {noise}")
    for limit in ["average 50 W", "peak 100 W"]:
        print(f"  {limit}:")
        for m in MODES:
            cand = [b for b in budget if b["noise_model"] == noise and b["modulation"] == m
                    and b["power_limit"] == limit and b["threshold"] == "post"]
            best = max(cand, key=lambda b: b["c_max_100m"])
            print(f"    {m:<16} best {best['fec']:<6} req {10*math.log10(best['required_rx_avg_w']/1e-3):7.2f} dBm "
                  f"c_max 100 m {best['c_max_100m']:.4f}, 200 m {best['c_max_200m']:.4f}, 300 m {best['c_max_300m']:.4f}; "
                  f"margin at c=0.05: {best['margin_db_100m_c0.05']:.1f} / {best['margin_db_200m_c0.05']:.1f} / {best['margin_db_300m_c0.05']:.1f} dB")
