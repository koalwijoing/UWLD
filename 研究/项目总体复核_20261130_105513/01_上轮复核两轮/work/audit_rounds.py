#!/usr/bin/env python3
# -*- coding: utf-8 -*-
r"""
audit_rounds.py -- 2026AFC0611 两轮既往交付（接收链噪声标定 / UWLD-Sim 定位盲测）
只读复核脚本。逐项重算 SHA256/字节数、行数、整数计数、误差与汇总，并核对
报告数字、冻结指纹与验收意见整改状态。

输出（只写本复核目录）：
  ../audit_rounds.csv
  audit_details.json

不修改任何被复核目录；不调用 MATLAB、不重跑仿真。
复现：
  C:\Users\qq226\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe ^
      E:\UWLD\研究\项目总体复核_20261130_105513\01_上轮复核两轮\work\audit_rounds.py
"""
import csv
import hashlib
import json
import math
import os
import re
import statistics
import sys
from datetime import datetime, timezone, timedelta

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

RECV = r"E:\UWLD\研究\接收链噪声标定_20261127_150521"
LOC = r"E:\UWLD\研究\UWLD-Sim光斑定位盲测_20261127_161346"
OUTDIR = r"E:\UWLD\研究\项目总体复核_20261130_105513\01_上轮复核两轮"
DATASET = r"E:\UWLD\数据集\UWLD-Sim-v0.1"
RECV_NAME = "接收链噪声标定_20261127_150521"
LOC_NAME = "UWLD-Sim光斑定位盲测_20261127_161346"
TZ8 = timezone(timedelta(hours=8))

ROWS = []
DETAILS = {}


def add(check, dirname, item, expected, actual, passed, source=""):
    ROWS.append({
        "check": check, "dir": dirname, "item": item,
        "expected": str(expected), "actual": str(actual),
        "pass": "1" if passed else "0", "source": source,
    })


def fmt_mtime(ts):
    return datetime.fromtimestamp(ts, TZ8).strftime("%Y-%m-%d %H:%M:%S")


def walk(root):
    out = []
    for dp, dn, fn in os.walk(root):
        for f in fn:
            p = os.path.join(dp, f)
            st = os.stat(p)
            out.append({"path": p, "rel": os.path.relpath(p, root).replace("\\", "/"),
                        "size": st.st_size, "mtime": st.st_mtime})
    return out


def read_csv(path):
    with open(path, "r", encoding="utf-8-sig", newline="") as fh:
        rd = csv.DictReader(fh)
        rows = [dict(r) for r in rd if any((v or "").strip() for v in r.values())]
        return list(rd.fieldnames or []), rows


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(4 * 1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest().upper()


def num(x, default=float("nan")):
    try:
        return float(str(x).strip())
    except Exception:
        return default


def close(a, b, tol=1e-9):
    if math.isnan(a) and math.isnan(b):
        return True
    return abs(a - b) <= tol * max(1.0, abs(a), abs(b))


def png_ok(path):
    with open(path, "rb") as fh:
        return fh.read(8) == b"\x89PNG\r\n\x1a\n"


def quantile(sorted_vals, q):
    n = len(sorted_vals)
    if n == 0:
        return float("nan")
    h = (n - 1) * q
    lo = int(math.floor(h))
    hi = min(lo + 1, n - 1)
    return sorted_vals[lo] + (h - lo) * (sorted_vals[hi] - sorted_vals[lo])


def stats(vals):
    vals = sorted(vals)
    n = len(vals)
    return {"n": n, "median": statistics.median(vals), "mean": sum(vals) / n,
            "rmse": math.sqrt(sum(v * v for v in vals) / n),
            "p95": quantile(vals, 0.95), "max": vals[-1]}


# ============================================================================
# 1. 目录清单
# ============================================================================
def inventory(tag, base, dirname, exp_count, exp_bytes, exp_latest):
    files = walk(base)
    n = len(files)
    total = sum(f["size"] for f in files)
    latest = max(files, key=lambda f: f["mtime"])
    cutoff = datetime(2026, 11, 28, 0, 0, 0, tzinfo=TZ8).timestamp()
    after = [f for f in files if f["mtime"] >= cutoff]
    add(tag + "-D01", dirname, "目录文件数", exp_count, n, n == exp_count, base)
    add(tag + "-D02", dirname, "目录总字节数", exp_bytes, total, total == exp_bytes, base)
    add(tag + "-D03", dirname, "最新 mtime（UTC+8）", exp_latest, fmt_mtime(latest["mtime"]),
        fmt_mtime(latest["mtime"]) == exp_latest, latest["rel"])
    add(tag + "-D04", dirname, "交付目录内 2026-11-28 00:00（UTC+8）后改动的文件数", 0, len(after),
        len(after) == 0, "; ".join(f["rel"] for f in after[:10]))
    DETAILS[tag + "_inventory"] = {"count": n, "bytes": total, "latest": fmt_mtime(latest["mtime"]),
                                   "latest_file": latest["rel"]}
    return files


def exists_check(tag, dirname, base, idx, rel):
    p = os.path.join(base, rel.replace("/", os.sep))
    add(tag + "-D%02d" % idx, dirname, "关键文件存在：" + rel, "存在",
        "存在" if os.path.isfile(p) else "缺失", os.path.isfile(p), rel)


# ============================================================================
# 2. SHA256 清单复算
# ============================================================================
def manifest(tag, dirname, base, critical_rels):
    hdr, rows = read_csv(os.path.join(base, "SHA256.csv"))
    missing, bad, local_rows, local_bad, ext_rows, ext_bad = [], [], 0, 0, 0, 0
    base_n = os.path.normcase(os.path.abspath(base)) + os.sep
    cats = {}
    for r in rows:
        cats[r.get("category", "")] = cats.get(r.get("category", ""), 0) + 1
        p = r["path"]
        is_local = os.path.normcase(os.path.abspath(p)).startswith(base_n)
        if is_local:
            local_rows += 1
        else:
            ext_rows += 1
        if not os.path.isfile(p):
            missing.append(p)
            if is_local:
                local_bad += 1
            else:
                ext_bad += 1
            continue
        got = sha256_file(p)
        size_ok = str(os.path.getsize(p)) == str(r["bytes"]).strip()
        sha_ok = got == r["sha256"].strip().upper()
        if not (size_ok and sha_ok):
            bad.append({"path": p, "local": is_local, "exp_bytes": r["bytes"],
                        "got_bytes": os.path.getsize(p), "exp_sha": r["sha256"].strip().upper(),
                        "got_sha": got})
            if is_local:
                local_bad += 1
            else:
                ext_bad += 1
    exp_rows = 68 if tag == "RC" else 98
    add(tag + "-F01", dirname, "SHA256.csv 条目数", exp_rows, len(rows), len(rows) == exp_rows, "SHA256.csv")
    add(tag + "-F02", dirname, "交付目录内条目 SHA256/字节逐行复算",
        "%d/%d 一致" % (local_rows, local_rows), "%d/%d 一致" % (local_rows - local_bad, local_rows),
        local_bad == 0, "SHA256.csv")
    add(tag + "-F03", dirname, "外部引用条目 SHA256/字节逐行复算",
        "%d/%d 一致" % (ext_rows, ext_rows), "%d/%d 一致" % (ext_rows - ext_bad, ext_rows),
        ext_bad == 0, "SHA256.csv")
    covered = {os.path.normcase(os.path.abspath(r["path"])) for r in rows}
    key_missing = [r for r in critical_rels if r != "SHA256.csv"
                   if os.path.normcase(os.path.abspath(os.path.join(base, r.replace("/", os.sep)))) not in covered]
    add(tag + "-F04", dirname, "关键交付物均已列入 SHA256.csv", "全部列入",
        "全部列入" if not key_missing else "未列入: " + "、".join(key_missing),
        not key_missing, "SHA256.csv")
    add(tag + "-F05", dirname, "SHA256.csv 分类计数", "见 actual（信息项）",
        "; ".join("%s=%d" % kv for kv in sorted(cats.items())), True, "SHA256.csv")
    DETAILS[tag + "_manifest"] = {"rows": len(rows), "local_rows": local_rows, "ext_rows": ext_rows,
                                  "bad": bad, "missing": missing, "cats": cats}
    return rows, bad


# ============================================================================
# 3. 接收链数值复核
# ============================================================================
def audit_recv():
    base = RECV
    report = open(os.path.join(base, "RECEIVER_NOISE_REPORT.md"), encoding="utf-8").read()
    _, by = read_csv(os.path.join(base, "结果", "receiver_noise_by_seed.csv"))
    _, by5 = read_csv(os.path.join(base, "receiver_noise_5m_by_seed.csv"))
    _, summ = read_csv(os.path.join(base, "结果", "receiver_noise_summary.csv"))
    _, legacy = read_csv(os.path.join(base, "结果", "legacy_regression.csv"))
    _, scan = read_csv(os.path.join(base, "结果", "legacy_noise_scan.csv"))
    _, review = read_csv(os.path.join(base, "结果", "独立复核.csv"))

    add("RC-N01", RECV_NAME, "receiver_noise_by_seed.csv 行数/列数", "43 行 x 45 列",
        "%d 行 x %d 列" % (len(by), len(by[0])), len(by) == 43 and len(by[0]) == 45,
        "结果/receiver_noise_by_seed.csv")
    add("RC-N02", RECV_NAME, "receiver_noise_5m_by_seed.csv 行数/列数", "9 行 x 45 列",
        "%d 行 x %d 列" % (len(by5), len(by5[0])), len(by5) == 9 and len(by5[0]) == 45,
        "receiver_noise_5m_by_seed.csv")
    add("RC-N03", RECV_NAME, "逐种子记录合计 43+9", 52, len(by) + len(by5), len(by) + len(by5) == 52,
        "两份 by_seed CSV")
    add("RC-N04", RECV_NAME, "receiver_noise_summary.csv 行数", 14, len(summ), len(summ) == 14,
        "结果/receiver_noise_summary.csv")
    add("RC-N05", RECV_NAME, "legacy_regression.csv 检查行数与 pass", "17 行且全 pass=1",
        "%d 行；pass=1 共 %d" % (len(legacy), sum(1 for r in legacy if r["pass"].strip() == "1")),
        len(legacy) == 17 and all(r["pass"].strip() == "1" for r in legacy),
        "结果/legacy_regression.csv")

    reg = {r["check"]: r["actual"] for r in legacy}
    legacy_exp = {"legacy_errors_fixed": 1565384, "legacy_errors_previous": 1555405,
                  "legacy_errors_velocity": 1569290, "payload_bits_per_method": 3827712,
                  "frames_included": 96}
    ok = all(int(float(reg.get(k, "nan"))) == v for k, v in legacy_exp.items())
    add("RC-N06", RECV_NAME, "旧档回归整数（96 帧/3,827,712 比特/三方法误码）",
        "96; 3827712; 1565384/1555405/1569290",
        "; ".join("%s=%s" % (k, reg.get(k)) for k in legacy_exp), ok, "结果/legacy_regression.csv")

    def find(rows, func):
        for r in rows:
            if func(r):
                return r
        return None

    r = find(by, lambda x: x["case_group"] == "10m_main" and abs(num(x["noise_rms_uA"]) - 0.4) < 1e-12
             and int(num(x["receive_seed"])) == 638001)
    ok = r is not None and (int(num(r["hard_errors_uncoded"])) == 452557 and
                            int(num(r["ldpc_errors"])) == 6903 and
                            int(num(r["failed_codewords"])) == 2 and int(num(r["codewords"])) == 59)
    add("RC-N07", RECV_NAME, "10 m 0.40 µA / 种子 638001 计数",
        "452557 硬判决错误; 6903 译码后错误; 2/59 失败码字",
        ("%s / %s / %s/%s" % (r["hard_errors_uncoded"], r["ldpc_errors"], r["failed_codewords"], r["codewords"])) if r else "行缺失",
        ok, "结果/receiver_noise_by_seed.csv")

    r = find(by5, lambda x: abs(num(x["noise_rms_uA"]) - 2.0) < 1e-12 and int(num(x["wave_seed"])) == 638002)
    ok = r is not None and (int(num(r["hard_errors_uncoded"])) == 220 and
                            int(num(r["ldpc_errors"])) == 0 and int(num(r["failed_codewords"])) == 0 and
                            int(num(r["codewords"])) == 60)
    add("RC-N08", RECV_NAME, "5 m 2.00 µA / 波动种子 638002 计数",
        "220 硬判决错误; 0 译码后错误; 0/60 失败码字",
        ("%s / %s / %s/%s" % (r["hard_errors_uncoded"], r["ldpc_errors"], r["failed_codewords"], r["codewords"])) if r else "行缺失",
        ok, "receiver_noise_5m_by_seed.csv")

    fails = {}
    for nz in [0.1, 0.3, 0.4, 0.5, 2.0]:
        sub = [x for x in summ if x["case_group"] == "10m_main" and abs(num(x["noise_rms_uA"]) - nz) < 1e-12]
        fails[nz] = int(num(sub[0]["failed_codewords_total"])) if sub else None
    exp_f = {0.1: 0, 0.3: 0, 0.4: 13, 0.5: 295, 2.0: 295}
    add("RC-N09", RECV_NAME, "10 m 主工况失败码字（0.10/0.30/0.40/0.50/2.00 µA）",
        "0/0/13/295/295", "/".join(str(fails[k]) for k in exp_f), fails == exp_f,
        "结果/receiver_noise_summary.csv")

    agg_bad = []
    for s in summ:
        cg = s["case_group"]
        src = by5 if cg == "5m_control" else by
        sub = [x for x in src if x["case_group"] == cg and x["method"] == s["method"]
               and int(round(num(x["radius_m"]) * 1000)) == int(round(num(s["radius_mm"])))
               and abs(num(x["noise_rms_uA"]) - num(s["noise_rms_uA"])) < 1e-12]
        if not sub:
            agg_bad.append("%s/%s/%s: 无逐种子行" % (cg, s["method"], s["noise_rms_uA"]))
            continue
        sums = {
            "hard_errors_total": sum(int(num(x["hard_errors_uncoded"])) for x in sub),
            "ldpc_errors_total": sum(int(num(x["ldpc_errors"])) for x in sub),
            "failed_codewords_total": sum(int(num(x["failed_codewords"])) for x in sub),
            "coded_bits_total": sum(int(num(x["coded_bits"])) for x in sub),
            "info_bits_total": sum(int(num(x["info_bits"])) for x in sub),
            "codewords_total": sum(int(num(x["codewords"])) for x in sub),
        }
        for k, v in sums.items():
            if int(num(s[k])) != v:
                agg_bad.append("%s/%s/%s µA %s" % (cg, s["method"], s["noise_rms_uA"], k))
        if not close(num(s["ber_hard_coded"]), sums["hard_errors_total"] / sums["coded_bits_total"], 1e-12):
            agg_bad.append("%s/%s/%s µA ber_hard_coded" % (cg, s["method"], s["noise_rms_uA"]))
        if not close(num(s["ber_ldpc_info"]), sums["ldpc_errors_total"] / sums["info_bits_total"], 1e-12):
            agg_bad.append("%s/%s/%s µA ber_ldpc_info" % (cg, s["method"], s["noise_rms_uA"]))
    add("RC-N10", RECV_NAME, "summary 14 组可由 by_seed 加总复算且 BER 整数相除一致", "14/14 组一致",
        "14/14 组一致" if not agg_bad else "%d 处不一致: %s" % (len(agg_bad), "; ".join(agg_bad[:6])),
        not agg_bad, "结果/receiver_noise_summary.csv + by_seed")

    rep_10m = {0.1: (39, 0, 0), 0.3: (1095446, 0, 0), 0.4: (2261030, 38458, 13),
               0.5: (3284717, 1474526, 295), 2.0: (7783297, 3891911, 295)}
    bad = []
    for nz, (h, l, f) in rep_10m.items():
        s = find(summ, lambda x: x["case_group"] == "10m_main" and abs(num(x["noise_rms_uA"]) - nz) < 1e-12)
        if s is None:
            bad.append("缺 %.2f 行" % nz)
            continue
        got = (int(num(s["hard_errors_total"])), int(num(s["ldpc_errors_total"])), int(num(s["failed_codewords_total"])))
        if got != (h, l, f):
            bad.append("%.2f: %s != %s" % (nz, got, (h, l, f)))
    add("RC-N11", RECV_NAME, "报告 §3.2 10 m 汇总表数字 vs summary CSV",
        "39/1,095,446/2,261,030/3,284,717/7,783,297 等",
        "一致" if not bad else "; ".join(bad), not bad, "RECEIVER_NOISE_REPORT.md §3.2")

    seed_exp = {
        638001: [(5, 0, 0), (219683, 0, 0), (452557, 6903, 2), (657485, 294965, 59), (1554747, 777083, 59)],
        638002: [(8, 0, 0), (219105, 0, 0), (453079, 6440, 2), (657598, 295426, 59), (1567412, 782355, 59)],
        638003: [(9, 0, 0), (218976, 0, 0), (451513, 8898, 3), (656453, 293864, 59), (1554550, 777442, 59)],
        638004: [(11, 0, 0), (219520, 0, 0), (452634, 8752, 3), (657154, 295340, 59), (1552440, 777272, 59)],
        638005: [(6, 0, 0), (218162, 0, 0), (451247, 7465, 3), (656027, 294931, 59), (1554148, 777759, 59)],
    }
    nzs = [0.1, 0.3, 0.4, 0.5, 2.0]
    bad = []
    for seed, vals in seed_exp.items():
        for i, nz in enumerate(nzs):
            r = find(by, lambda x: x["case_group"] == "10m_main" and int(num(x["receive_seed"])) == seed
                     and abs(num(x["noise_rms_uA"]) - nz) < 1e-12)
            got = (int(num(r["hard_errors_uncoded"])), int(num(r["ldpc_errors"])), int(num(r["failed_codewords"]))) if r else None
            if got != vals[i]:
                bad.append("%d/%.2f: %s != %s" % (seed, nz, got, vals[i]))
    add("RC-N12", RECV_NAME, "报告 §3.3 逐种子表 25 组数字 vs by_seed CSV", "25/25 一致",
        "25/25 一致" if not bad else "%d 处不一致: %s" % (len(bad), "; ".join(bad[:5])), not bad,
        "RECEIVER_NOISE_REPORT.md §3.3")

    scan_exp = [(0, 0, 0), (7, 0, 0), (34730, 0, 0), (219296, 0, 0), (451925, 10827, 4),
                (656412, 295140, 59), (1213993, 607812, 59), (1553101, 777139, 59)]
    bad = []
    for i, row in enumerate(scan):
        got = (int(num(row["hard_errors_uncoded"])), int(num(row["ldpc_errors"])), int(num(row["failed_codewords"])))
        if got != scan_exp[i]:
            bad.append("idx%d %.2f µA: %s != %s" % (i, num(row["noise_rms_uA"]), got, scan_exp[i]))
        if row["match_hard_ber"].strip() != "1" or row["match_decoded_errors"].strip() != "1":
            bad.append("idx%d match 列非 1" % i)
    add("RC-N13", RECV_NAME, "报告 §2.4 八档噪声表 + 原 CSV 逐项 match", "8/8 一致，match 全 1",
        "8/8 一致" if not bad else "; ".join(bad[:5]), not bad, "结果/legacy_noise_scan.csv")

    meth_exp = {("fixed", 0.1): (391, 0, 0), ("previous", 0.1): (22, 0, 0), ("velocity", 0.1): (2575, 0, 0),
                ("fixed", 0.4): (1448392, 141907, 27), ("previous", 0.4): (1357149, 22241, 7),
                ("velocity", 0.4): (1485596, 183981, 40)}
    bad = []
    for (m, nz), (h, l, f) in meth_exp.items():
        sub = [x for x in by if x["case_group"] == "10m_methods" and x["method"] == m
               and abs(num(x["noise_rms_uA"]) - nz) < 1e-12]
        got = (sum(int(num(x["hard_errors_uncoded"])) for x in sub),
               sum(int(num(x["ldpc_errors"])) for x in sub),
               sum(int(num(x["failed_codewords"])) for x in sub))
        if got != (h, l, f):
            bad.append("%s/%.1f: %s != %s" % (m, nz, got, (h, l, f)))
    add("RC-N14", RECV_NAME, "报告 §5 接收方法对照数字 vs by_seed CSV", "3 方法 x 2 档 = 6 组一致",
        "6/6 一致" if not bad else "; ".join(bad), not bad, "结果/receiver_noise_by_seed.csv")

    five_exp = {(638000, 0.1): 0, (638000, 0.4): 0, (638000, 2.0): 216,
                (638001, 0.1): 0, (638001, 0.4): 0, (638001, 2.0): 216,
                (638002, 0.1): 0, (638002, 0.4): 0, (638002, 2.0): 220}
    bad = []
    for (seed, nz), h in five_exp.items():
        r = find(by5, lambda x: int(num(x["wave_seed"])) == seed and abs(num(x["noise_rms_uA"]) - nz) < 1e-12)
        got = (int(num(r["hard_errors_uncoded"])), int(num(r["ldpc_errors"])), int(num(r["failed_codewords"]))) if r else None
        if got != (h, 0, 0):
            bad.append("%d/%.2f: %s != %s" % (seed, nz, got, (h, 0, 0)))
    add("RC-N15", RECV_NAME, "报告 §4.2 5 m 表 9 组数字 vs 5m CSV", "0/0/216, 0/0/216, 0/0/220",
        "9/9 一致" if not bad else "; ".join(bad), not bad, "receiver_noise_5m_by_seed.csv")

    bad = []
    for nz in [0.1, 0.3, 0.4, 0.5, 2.0]:
        s = find(summ, lambda x: x["case_group"] == "10m_main" and abs(num(x["noise_rms_uA"]) - nz) < 1e-12)
        if s and not (close(num(s["power_min_uW"]), 3.404418, 1e-6) and close(num(s["power_mean_uW"]), 3.964972, 1e-6)
                      and close(num(s["power_max_uW"]), 4.078170, 1e-6)):
            bad.append("%.2f: %s/%s/%s" % (nz, s["power_min_uW"], s["power_mean_uW"], s["power_max_uW"]))
    add("RC-N16", RECV_NAME, "3 mm 上一帧“1”电平 3.404418/3.964972/4.078170 µW", "5 档一致",
        "5/5 一致" if not bad else "; ".join(bad), not bad, "结果/receiver_noise_summary.csv")

    bad5 = []
    for seed in [638000, 638001, 638002]:
        sub = [x for x in by5 if int(num(x["wave_seed"])) == seed]
        if not sub:
            bad5.append("缺 %d" % seed); continue
        pmin = min(num(x["power_min_uW"]) for x in sub)
        pmax = max(num(x["power_max_uW"]) for x in sub)
        pmean = sub[0]["power_mean_uW"]
        exp5 = {638000: (64.365, 64.441, 64.476), 638001: (64.431, 64.470, 64.502),
                638002: (64.417, 64.461, 64.492)}[seed]
        if not (abs(pmin - exp5[0]) < 5e-4 and abs(num(pmean) - exp5[1]) < 5e-4 and abs(pmax - exp5[2]) < 5e-4):
            bad5.append("%d: %.3f/%.3f/%.3f vs %s" % (seed, pmin, num(pmean), pmax, exp5))
    add("RC-N25", RECV_NAME, "报告 §4.2 5 m 功率 min/mean/max（64.365/64.441/64.476 等）vs CSV", "3/3 种子一致",
        "3/3 一致" if not bad5 else "; ".join(bad5), not bad5, "receiver_noise_5m_by_seed.csv")

    badm = []
    for m, exp in [("fixed", (2.745, 3.854, 4.076)), ("previous", (3.404, 3.965, 4.078)),
                   ("velocity", (2.053, 3.810, 4.077))]:
        sub = [x for x in by if x["case_group"] == "10m_methods" and x["method"] == m and abs(num(x["noise_rms_uA"]) - 0.1) < 1e-12]
        got = (min(num(x["power_min_uW"]) for x in sub), sum(num(x["power_mean_uW"]) for x in sub) / len(sub),
               max(num(x["power_max_uW"]) for x in sub))
        if not all(abs(a - b) < 5e-4 for a, b in zip(got, exp)):
            badm.append("%s: %.3f/%.3f/%.3f vs %s" % (m, got[0], got[1], got[2], exp))
    add("RC-N26", RECV_NAME, "报告 §5 接收方法功率（2.745/3.854/4.076 等）vs CSV", "3/3 方法一致",
        "3/3 一致" if not badm else "; ".join(badm), not badm, "结果/receiver_noise_by_seed.csv")

    bad = []
    for row in by + by5:
        exp = 2 * math.sqrt(2) * num(row["noise_rms_uA"]) / (num(row["responsivity_a_w"]) * num(row["coupling"]))
        if not close(num(row["threshold_uW"]), exp, 1e-12):
            bad.append("%s: %s != %s" % (row["case_id"], row["threshold_uW"], exp))
    add("RC-N17", RECV_NAME, "threshold_uW = 2sqrt2*sigma/(R*eta) 逐行验证（52 行）", "52/52 一致",
        "52/52 一致" if not bad else "%d 处不一致" % len(bad), not bad, "by_seed CSV")

    bad = []
    for row in by + by5:
        if int(num(row["bit_noise_seed"])) != 817001 + int(num(row["receive_seed"])):
            bad.append(row["case_id"] + " bit_noise_seed")
        d = int(num(row["receive_seed"])) - int(num(row["wave_seed"]))
        if not (1 <= d <= 5):
            bad.append(row["case_id"] + " receive_seed-wave_seed=%d" % d)
    add("RC-N18", RECV_NAME, "种子派生 bit_noise_seed=817001+receive_seed、receive_seed=wave_seed+1..5", "52/52 一致",
        "52/52 一致" if not bad else "%d 处不一致" % len(bad), not bad, "by_seed CSV")

    bad = []
    for row in by:
        if int(num(row["codewords"])) != 59 or int(num(row["coded_bits"])) != 3823200 or int(num(row["info_bits"])) != 1911600:
            bad.append(row["case_id"])
    for row in by5:
        if int(num(row["codewords"])) != 60 or int(num(row["coded_bits"])) != 3888000 or int(num(row["info_bits"])) != 1944000:
            bad.append(row["case_id"])
    add("RC-N19", RECV_NAME, "码字/编码比特/信息比特分母（10 m 59/3,823,200/1,911,600；5 m 60/3,888,000/1,944,000）",
        "52/52 一致", "52/52 一致" if not bad else "%d 处不一致" % len(bad), not bad, "by_seed CSV")

    add("RC-N20", RECV_NAME, "报告声明独立复核 1637 项全部通过", "1637 行且 pass 全 1",
        "%d 行；pass=1 %d；pass=0 %d" % (len(review), sum(1 for r in review if r["pass"].strip() == "1"),
                                       sum(1 for r in review if r["pass"].strip() == "0")),
        len(review) == 1637 and all(r["pass"].strip() == "1" for r in review), "结果/独立复核.csv")

    needles = ["1,565,384", "1,555,405", "1,569,290", "452,557", "6,903", "13/295", "0/295",
               "3.404418", "3.964972", "4.078170", "64.365", "64.441", "64.476", "2.745", "3.854",
               "39 / 19,116,000", "2,261,030 / 19,116,000", "38,458 / 9,558,000",
               "216 / 3,888,000", "220 / 3,888,000", "1,448,392", "141,907", "27/177",
               "1,357,149", "22,241", "7/177", "1,485,596", "183,981", "40/177"]
    missing = [s for s in needles if s not in report]
    add("RC-N21", RECV_NAME, "报告 §2/§3/§4/§5 关键数字在原文中出现", "全部出现",
        "全部出现" if not missing else "缺失: " + "、".join(missing), not missing, "RECEIVER_NOISE_REPORT.md")

    add("RC-N22", RECV_NAME, "报告声明 SHA256 清单 68 条", "68", "68" if "68" in report else "未找到",
        "68" in report, "RECEIVER_NOISE_REPORT.md §9")

    logs = [f for f in os.listdir(os.path.join(base, "日志")) if f.endswith(".log")]
    done_files = [f for f in os.listdir(os.path.join(base, "work")) if f.startswith("DONE_")]
    final_logs = ["run_step1_20261127_151211.log", "run_10m_20261127_151313.log", "run_summary_20261127_152019.log"]
    missing_done = [f for f in final_logs if "ALL_DONE" not in open(os.path.join(base, "日志", f), encoding="utf-8", errors="replace").read()]
    add("RC-N23", RECV_NAME, "日志/完成标记（最终 step1/10m/summary 含 ALL_DONE；3 个 DONE_*.txt）",
        "3 日志含 ALL_DONE；DONE_step1/10m/summary",
        "缺失日志: %s；DONE: %s" % ("无" if not missing_done else missing_done, sorted(done_files)),
        not missing_done and set(done_files) >= {"DONE_step1.txt", "DONE_10m.txt", "DONE_summary.txt"}, "日志/")

    review_txt = open(os.path.join(base, "结果", "独立复核.csv"), encoding="utf-8-sig", errors="replace").read()
    add("RC-N24", RECV_NAME, "独立复核时 SHA256.csv 行数 65 与定稿 68 的差异已注明（最终化时序）",
        "复核清单注明复核时版本 65 行、最终化后 68 行",
        "独立复核.csv 注明复核时 65 行：%s；当前 SHA256.csv 68 行" % ("复核时版本 65 行" in review_txt),
        "复核时版本 65 行" in review_txt and len(read_csv(os.path.join(base, "SHA256.csv"))[1]) == 68,
        "结果/独立复核.csv C6x 行")
    prod = [row for row in read_csv(os.path.join(base, "SHA256.csv"))[1] if row["category"] == "production_code"]
    drift = []
    for row in prod:
        p = row["path"]
        if os.path.isfile(p) and sha256_file(p) != row["sha256"].strip().upper():
            drift.append((p, fmt_mtime(os.path.getmtime(p)), row["sha256"][:8]))
    add("RC-F06", RECV_NAME, "外部引用生产源码仍与交付时冻结 SHA256 一致", "11/11 一致",
        "11/11 一致" if not drift else "%d 个已漂移: %s" % (
            len(drift), "; ".join("%s (%s, 冻结 %s)" % (os.path.basename(p), m, h) for p, m, h in drift)),
        not drift, "SHA256.csv production_code 行 + 现盘 mtime")
    DETAILS["RC_drift"] = drift
    DETAILS["RC"] = {"by": len(by), "by5": len(by5), "summary": len(summ),
                     "legacy": len(legacy), "scan": len(scan), "review": len(review),
                     "logs": len(logs)}


# ============================================================================
# 4. 定位盲测数值复核
# ============================================================================
def audit_loc():
    base = LOC
    report = open(os.path.join(base, "UWLD_SIM_LOCALIZATION_REPORT.md"), encoding="utf-8").read()
    fpath = os.path.join(base, "frozen_protocol.json")
    fp = json.load(open(fpath, encoding="utf-8"))
    ph, preds = read_csv(os.path.join(base, "test_predictions.csv"))
    sh, scores = read_csv(os.path.join(base, "test_scores.csv"))
    _, summ = read_csv(os.path.join(base, "test_summary.csv"))
    _, paired = read_csv(os.path.join(base, "paired_comparison.csv"))
    _, valsel = read_csv(os.path.join(base, "validation_selection.csv"))
    vh, vscores = read_csv(os.path.join(base, "结果", "validation_scores.csv"))
    lh, labels = read_csv(os.path.join(DATASET, "labels.csv"))
    _, verif = read_csv(os.path.join(base, "结果", "verification_summary.csv"))

    add("LC-N01", LOC_NAME, "test_predictions.csv 行数/列数", "3600 行",
        "%d 行 x %d 列" % (len(preds), len(ph)), len(preds) == 3600, "test_predictions.csv")
    add("LC-N02", LOC_NAME, "test_scores.csv 行数", 3600, len(scores), len(scores) == 3600, "test_scores.csv")
    add("LC-N03", LOC_NAME, "test_summary.csv 行数", 64, len(summ), len(summ) == 64, "test_summary.csv")
    add("LC-N04", LOC_NAME, "paired_comparison.csv 行数", 96, len(paired), len(paired) == 96, "paired_comparison.csv")
    add("LC-N05", LOC_NAME, "validation_scores.csv 行数", 5400, len(vscores), len(vscores) == 5400,
        "结果/validation_scores.csv")
    add("LC-N06", LOC_NAME, "labels.csv 帧数", 1500, len(labels), len(labels) == 1500, DATASET + "\\labels.csv")

    key = lambda r: (r["observation_id"], r["method_id"])
    uniq = len({key(r) for r in preds})
    per_method = {}
    for r in preds:
        per_method[r["method_id"]] = per_method.get(r["method_id"], 0) + 1
    add("LC-N07", LOC_NAME, "测试预测唯一性 observation_id x method_id 且各方法 900",
        "3600 唯一；M0-M3 各 900",
        "%d 唯一；%s" % (uniq, ", ".join("%s=%d" % (k, per_method[k]) for k in sorted(per_method))),
        uniq == 3600 and all(per_method.get(m) == 900 for m in ["M0", "M1", "M2", "M3"]),
        "test_predictions.csv")

    lab = {r["frame_id"]: (num(r["truth_col0"]), num(r["truth_row0"])) for r in labels}
    rec = {}
    for r in preds:
        t = lab[r["frame_id"]]
        dx = num(r["pred_col0"]) - t[0]
        dy = num(r["pred_row0"]) - t[1]
        rec[key(r)] = math.sqrt(dx * dx + dy * dy)
    srec = {key(r): r for r in scores}
    max_diff = 0.0
    bad = 0
    for k, err in rec.items():
        r = srec[k]
        d = abs(err - num(r["error_px"]))
        max_diff = max(max_diff, d)
        if d > 1e-9:
            bad += 1
        for thr, col in [(1, "success_le_1px"), (2, "success_le_2px"), (5, "success_le_5px")]:
            if int(num(r[col])) != (1 if err <= thr else 0):
                bad += 1
    add("LC-N08", LOC_NAME, "从 predictions+labels 重算逐条 error_px 与 ≤1/2/5 px 标记",
        "3600 条；最大差 ≤1e-9 px", "最大差 %.3e；不一致 %d 处" % (max_diff, bad),
        bad == 0 and max_diff <= 1e-9, "test_scores.csv + labels.csv")

    lvl = {"M0": (168, 699, 900, 1.4689), "M1": (873, 900, 900, 0.1428),
           "M2": (798, 892, 900, 0.1540), "M3": (894, 900, 900, 0.1997)}
    got = {}
    for m in lvl:
        errs = [e for k, e in rec.items() if k[1] == m]
        got[m] = (sum(1 for e in errs if e <= 1), sum(1 for e in errs if e <= 2),
                  sum(1 for e in errs if e <= 5), statistics.median(errs))
    add("LC-N09", LOC_NAME, "全部观测 ≤1 px 计数（M0/M1/M2/M3）", "168/873/798/894",
        "/".join(str(got[m][0]) for m in ["M0", "M1", "M2", "M3"]),
        [got[m][0] for m in ["M0", "M1", "M2", "M3"]] == [168, 873, 798, 894],
        "test_predictions.csv + labels.csv")
    add("LC-N10", LOC_NAME, "全部观测 ≤2 px / ≤5 px 计数", "699/900/892/900；900x4",
        "≤2: " + "/".join(str(got[m][1]) for m in ["M0", "M1", "M2", "M3"]) +
        "；≤5: " + "/".join(str(got[m][2]) for m in ["M0", "M1", "M2", "M3"]),
        [got[m][1] for m in ["M0", "M1", "M2", "M3"]] == [699, 900, 892, 900] and
        [got[m][2] for m in ["M0", "M1", "M2", "M3"]] == [900] * 4,
        "test_predictions.csv + labels.csv")
    add("LC-N11", LOC_NAME, "全体中位误差（M0/M1/M2/M3）", "1.469/0.143/0.154/0.200 px",
        "/".join("%.4f" % got[m][3] for m in ["M0", "M1", "M2", "M3"]),
        all(abs(got[m][3] - lvl[m][3]) <= 5e-4 for m in lvl),
        "test_predictions.csv + labels.csv")

    doses = ["high", "medium", "low"]
    dose_exp = {"M0": [56, 56, 56], "M1": [300, 300, 273], "M2": [300, 300, 198], "M3": [300, 300, 294]}
    pm = {key(r): r for r in preds}
    bad = []
    for m in dose_exp:
        for i, d in enumerate(doses):
            n = sum(1 for k, e in rec.items() if k[1] == m and pm[k]["dose"] == d and e <= 1)
            if n != dose_exp[m][i]:
                bad.append("%s/%s: %d != %d" % (m, d, n, dose_exp[m][i]))
    add("LC-N12", LOC_NAME, "分信号档 ≤1 px 计数（M0 56 各档；M1 300/300/273；M2 300/300/198；M3 300/300/294）",
        "12/12 一致", "12/12 一致" if not bad else "; ".join(bad), not bad,
        "test_predictions.csv + labels.csv")

    bad = []
    for s in summ:
        kind = s["group_type"]
        label = s["group_label"]
        m = s["method_id"]
        if kind == "all":
            ks = [k for k in pm if k[1] == m]
        elif kind == "dose":
            ds = label.split("=")[1]
            ks = [k for k in pm if k[1] == m and pm[k]["dose"] == ds]
        elif kind == "level":
            lv = int(label.split("=")[1])
            ks = [k for k in pm if k[1] == m and int(num(pm[k]["level"])) == lv]
        elif kind == "level_dose":
            lv = int(label[1])
            ds = label.split("_")[1]
            ks = [k for k in pm if k[1] == m and int(num(pm[k]["level"])) == lv and pm[k]["dose"] == ds]
        else:
            bad.append("未知分组 " + kind)
            continue
        errs = [rec[k] for k in ks]
        st = stats(errs)
        chk = [("n_expected", len(ks)), ("n_valid", len(ks)),
               ("success_le_1px_count", sum(1 for e in errs if e <= 1)),
               ("success_le_2px_count", sum(1 for e in errs if e <= 2)),
               ("success_le_5px_count", sum(1 for e in errs if e <= 5))]
        for col, v in chk:
            if int(num(s[col])) != v:
                bad.append("%s/%s/%s %s" % (kind, label, m, col))
        for col, v in [("median_error_valid_px", st["median"]), ("mean_error_valid_px", st["mean"]),
                       ("rmse_valid_px", st["rmse"]), ("max_error_valid_px", st["max"])]:
            if not close(num(s[col]), v, 1e-9):
                bad.append("%s/%s/%s %s" % (kind, label, m, col))
        if abs(num(s["p95_error_valid_px"]) - st["p95"]) > 2e-3:
            bad.append("%s/%s/%s p95: %s vs %.6f" % (kind, label, m, s["p95_error_valid_px"], st["p95"]))
    add("LC-N13", LOC_NAME, "test_summary 64 行均可由 predictions+labels 复算", "64/64 行一致",
        "64/64 行一致" if not bad else "%d 处不一致: %s" % (len(bad), "; ".join(bad[:6])), not bad,
        "test_summary.csv")

    bad = []
    for p in paired:
        pair = p["pair"]
        kind = p["group_type"]
        label = p["group_label"]
        A, B = pair.split("/")
        obs_ids = sorted({k[0] for k in pm})
        if kind == "all":
            ks = obs_ids
        elif kind == "dose":
            ds = label.split("=")[1]
            ks = [k for k in obs_ids if pm[(k, "M0")]["dose"] == ds]
        elif kind == "level":
            lv = int(label.split("=")[1])
            ks = [k for k in obs_ids if int(num(pm[(k, "M0")]["level"])) == lv]
        elif kind == "level_dose":
            lv = int(label[1])
            ds = label.split("_")[1]
            ks = [k for k in obs_ids if int(num(pm[(k, "M0")]["level"])) == lv and pm[(k, "M0")]["dose"] == ds]
        else:
            bad.append("未知分组 " + kind)
            continue
        ea = [rec[(k, A)] for k in ks]
        eb = [rec[(k, B)] for k in ks]
        cnt_a = sum(1 for e in ea if e <= 1)
        cnt_b = sum(1 for e in eb if e <= 1)
        both = sum(1 for x, y in zip(ea, eb) if x <= 1 and y <= 1)
        aonly = cnt_a - both
        bonly = cnt_b - both
        med_a = statistics.median(ea)
        med_b = statistics.median(eb)
        diff = statistics.median([b - a for a, b in zip(ea, eb)])
        checks = [("n_expected", len(ks)), ("n_pair_both_valid", len(ks)),
                  ("success_le_1px_count_A", cnt_a), ("success_le_1px_count_B", cnt_b),
                  ("n_both_success_le_1px", both), ("n_A_only_success_le_1px", aonly),
                  ("n_B_only_success_le_1px", bonly)]
        for col, v in checks:
            if int(num(p[col])) != v:
                bad.append("%s/%s/%s %s" % (pair, kind, label, col))
        for col, v in [("median_error_valid_A_px", med_a), ("median_error_valid_B_px", med_b),
                       ("median_error_diff_px", diff)]:
            if not close(num(p[col]), v, 1e-9):
                bad.append("%s/%s/%s %s" % (pair, kind, label, col))
    add("LC-N14", LOC_NAME, "paired_comparison 96 行计数/中位差可由逐条误差复算", "96/96 行一致",
        "96/96 行一致" if not bad else "%d 处不一致: %s" % (len(bad), "; ".join(bad[:6])), not bad,
        "paired_comparison.csv")

    vconf = {}
    for r in vscores:
        vconf.setdefault(r["config_id"], []).append(num(r["error_px"]))
    bad = []
    for r in valsel:
        c = r["config_id"]
        errs = vconf.get(c, [])
        if int(num(r["success_le_1px_count"])) != sum(1 for e in errs if e <= 1):
            bad.append("%s count" % c)
        if abs(num(r["median_error_valid_px"]) - statistics.median(errs)) > 1e-9:
            bad.append("%s median" % c)
        if int(num(r["n_valid"])) != len(errs):
            bad.append("%s n_valid" % c)
    add("LC-N15", LOC_NAME, "validation_selection 6 个候选的 ≤1 计数/中位可由 validation_scores 复算",
        "6/6 一致（M1 869、M2 791x3、M3r6 816、M3r9 895）",
        "6/6 一致" if not bad else "; ".join(bad), not bad, "validation_scores.csv")

    allrows = {r["method_id"]: r for r in summ if r["group_type"] == "all"}
    rep_exp = {
        "M0": (168, 699, 900, 1.4689, 2.9828, 3.1075, 0.063, 0.130),
        "M1": (873, 900, 900, 0.1428, 0.6582, 1.4893, 1.000, 1.501),
        "M2": (798, 892, 900, 0.1540, 1.3808, 3.7287, 0.798, 1.321),
        "M3": (894, 900, 900, 0.1997, 0.8906, 1.1786, 12.087, 21.246),
    }
    bad = []
    for m, (a, b, c, med, p95, mx, rt_med, rt_p95) in rep_exp.items():
        s = allrows[m]
        if (int(num(s["success_le_1px_count"])), int(num(s["success_le_2px_count"])),
                int(num(s["success_le_5px_count"]))) != (a, b, c):
            bad.append(m + " 计数")
        for col, v in [("median_error_valid_px", med), ("p95_error_valid_px", p95),
                       ("max_error_valid_px", mx), ("runtime_median_ms", rt_med), ("runtime_p95_ms", rt_p95)]:
            if abs(num(s[col]) - v) > 5e-4:
                bad.append("%s %s: %s != %s" % (m, col, s[col], v))
    add("LC-N16", LOC_NAME, "报告 §4.1 总表 4 方法数字 vs test_summary CSV", "4/4 一致（计数/中位/P95/最大/耗时）",
        "4/4 一致" if not bad else "; ".join(bad[:6]), not bad, "UWLD_SIM_LOCALIZATION_REPORT.md §4.1")

    bad = []
    dose_rows = {(r["method_id"], r["group_label"]): r for r in summ if r["group_type"] == "dose"}
    for m in ["M1", "M2", "M3"]:
        for d, exp in zip(doses, dose_exp[m]):
            s = dose_rows[(m, "dose=" + d)]
            if int(num(s["success_le_1px_count"])) != exp:
                bad.append("%s/%s" % (m, d))
    for d in doses:
        if int(num(dose_rows[("M0", "dose=" + d)]["success_le_1px_count"])) != 56:
            bad.append("M0/" + d)
    add("LC-N17", LOC_NAME, "报告 §4.2 分档表 ≤1 计数 vs summary", "12/12 一致",
        "12/12 一致" if not bad else "; ".join(bad), not bad, "UWLD_SIM_LOCALIZATION_REPORT.md §4.2")

    lev_rows = {(r["method_id"], r["group_label"]): r for r in summ if r["group_type"] == "level"}
    lev_exp = {"M0": [33, 54, 81], "M1": [291, 290, 292], "M2": [264, 272, 262], "M3": [299, 297, 298]}
    bad = []
    for m in lev_exp:
        for i, lv in enumerate([0, 3, 6]):
            s = lev_rows[(m, "level=%d" % lv)]
            if int(num(s["success_le_1px_count"])) != lev_exp[m][i]:
                bad.append("%s/L%d" % (m, lv))
    add("LC-N18", LOC_NAME, "报告 §4.2 级数拆分 ≤1 计数（M1 291/290/292 等）vs summary", "12/12 一致",
        "12/12 一致" if not bad else "; ".join(bad), not bad, "UWLD_SIM_LOCALIZATION_REPORT.md §4.2")

    vsel = {r["config_id"]: r for r in valsel}
    bad = []
    for c, exp in [("M1_default", 869), ("M2_f06", 791), ("M2_f10", 791), ("M2_f20", 791),
                   ("M3_r6", 816), ("M3_r9", 895)]:
        if int(num(vsel[c]["success_le_1px_count"])) != exp:
            bad.append("%s: %s != %d" % (c, vsel[c]["success_le_1px_count"], exp))
    add("LC-N19", LOC_NAME, "报告 §3 验证集选型数字（M1 869、M2 791、M3r9 895 等）vs CSV", "6/6 一致",
        "6/6 一致" if not bad else "; ".join(bad), not bad, "validation_selection.csv")

    dark = {r["method"]: int(num(r["false_positive_frames"])) for r in
            read_csv(os.path.join(base, "结果", "fixtures_dark_field_100frames.csv"))[1]}
    add("LC-N20", LOC_NAME, "报告 §2.2 暗场误报数字 vs fixtures_dark_field_100frames.csv",
        "M2=54, M3r6=4, M3r9=15", json.dumps(dark, ensure_ascii=False),
        dark == {"M2": 54, "M3r6": 4, "M3r9": 15}, "结果/fixtures_dark_field_100frames.csv")

    driver = sha256_file(os.path.join(base, "run_localization_benchmark.m"))
    helper = sha256_file(os.path.join(base, "lsb_localize.m"))
    frozen_sha = sha256_file(fpath)
    pred_sha = sha256_file(os.path.join(base, "test_predictions.csv"))
    score_sha = sha256_file(os.path.join(base, "test_scores.csv"))
    ff = json.load(open(os.path.join(base, "结果", "freeze_fingerprint.json"), encoding="utf-8"))
    tpf = json.load(open(os.path.join(base, "结果", "test_predictions_fingerprint.json"), encoding="utf-8"))
    scf = json.load(open(os.path.join(base, "结果", "score_fingerprint.json"), encoding="utf-8"))
    add("LC-G01", LOC_NAME, "frozen_protocol.json 当前 SHA256 == 冻结记录", ff["frozen_protocol_sha256"], frozen_sha,
        frozen_sha == ff["frozen_protocol_sha256"], "结果/freeze_fingerprint.json")
    add("LC-G02", LOC_NAME, "test_predictions.csv 当前 SHA256 == 预测指纹", tpf["sha256"], pred_sha,
        pred_sha == tpf["sha256"], "结果/test_predictions_fingerprint.json")
    add("LC-G03", LOC_NAME, "test_scores.csv 当前 SHA256 == 评分指纹", scf["sha256"], score_sha,
        score_sha == scf["sha256"], "结果/score_fingerprint.json")
    add("LC-G04", LOC_NAME, "定位算法 lsb_localize.m 当前 SHA256 == 冻结值", ff["code"]["lsb_localize_m"], helper,
        helper == ff["code"]["lsb_localize_m"], "结果/freeze_fingerprint.json")
    fixlog_txt = open(os.path.join(base, "结果", "post_freeze_fix_log.md"), encoding="utf-8").read()
    add("LC-G05", LOC_NAME, "盲测驱动当前 SHA256 与冻结值差异已在 post_freeze_fix_log 记录",
        "冻结 908572DC…；当前 952CAB2E…；fix log 记录一致",
        "冻结 %s；当前 %s；log含952CAB2E=%s" % (ff["code"]["run_localization_benchmark_m"][:8], driver[:8], "952CAB2E" in fixlog_txt),
        driver.upper().startswith("952CAB2E") and "952CAB2E" in fixlog_txt, "结果/post_freeze_fix_log.md §3/§4")
    add("LC-G06", LOC_NAME, "预测/评分时间顺序（written_at 16:24:17 < scored_at 16:25:35）",
        "先预测后评分且预测阶段 labels_read_in_this_phase=false",
        "%s < %s；labels_read=%s" % (tpf["written_at"], scf["scored_at"], tpf.get("labels_read_in_this_phase")),
        tpf["written_at"] < scf["scored_at"] and tpf.get("labels_read_in_this_phase") is False, "指纹 JSON")
    dsha = sha256_file(os.path.join(DATASET, "SHA256.csv"))
    add("LC-G07", LOC_NAME, "数据集 SHA256.csv 哈希 == 冻结协议记录", fp["dataset"]["sha256_csv_sha256"], dsha,
        dsha == fp["dataset"]["sha256_csv_sha256"], "frozen_protocol.json dataset")
    add("LC-G08", LOC_NAME, "独立复核清单 2024 项全部通过", "2024 行且 pass 全 1",
        "%d 行；pass=1 %d" % (len(verif), sum(1 for r in verif if r["pass"].strip() == "1")),
        len(verif) == 2024 and all(r["pass"].strip() == "1" for r in verif),
        "结果/verification_summary.csv")

    diff_by_dose = {}
    for d in doses:
        ds = []
        for k, r in pm.items():
            if r["dose"] == d and k[1] == "M1":
                r2 = pm[(k[0], "M2")]
                ds.append(math.hypot(num(r["pred_col0"]) - num(r2["pred_col0"]),
                                     num(r["pred_row0"]) - num(r2["pred_row0"])))
        diff_by_dose[d] = {"n": len(ds), "n_gt_1e-9": sum(1 for x in ds if x > 1e-9),
                           "max": max(ds) if ds else 0}
    add("LC-N21", LOC_NAME, "M1/M2 预测中心差（高/中/低档，核对复核意见 65/300 与最大 0.114 px）",
        "高 0/300；中 65/300；最大约 0.114 px",
        "; ".join("%s: >1e-9 %d/%d, max %.4f px" % (d, diff_by_dose[d]["n_gt_1e-9"], diff_by_dose[d]["n"],
                                                    diff_by_dose[d]["max"]) for d in doses),
        diff_by_dose["high"]["n_gt_1e-9"] == 0 and diff_by_dose["medium"]["n_gt_1e-9"] == 65
        and abs(diff_by_dose["medium"]["max"] - 0.114) < 0.01, "test_predictions.csv")
    add("LC-N22", LOC_NAME, "报告“M1 与 M2 高、中信号档预测逐位相同”是否成立",
        "应改为：高档一致；中档 65/300 中心差 >1e-9",
        "高档最大差 %.3e px；中档 >1e-9 共 %d/300，最大 %.4f px；报告 L33/L180/L250 写“逐位相同”" % (
            diff_by_dose["high"]["max"], diff_by_dose["medium"]["n_gt_1e-9"], diff_by_dose["medium"]["max"]),
        diff_by_dose["medium"]["n_gt_1e-9"] == 0, "UWLD_SIM_LOCALIZATION_REPORT.md L33/L180/L250")

    v = {r["config_id"]: num(r["median_error_valid_px"]) for r in valsel}
    add("LC-N23", LOC_NAME, "报告 L147 对 M3 r9/r6 中位误差方向表述",
        "r9 0.354 < r6 0.444（应写低于）",
        "CSV: r9=%.4f, r6=%.4f；报告 L147 写 0.354 px 高于 r6（0.444 px 反而更高）" % (v["M3_r9"], v["M3_r6"]),
        False, "UWLD_SIM_LOCALIZATION_REPORT.md L147")

    tlog = open(os.path.join(base, "日志", "run_test_20261127_162329.log"), encoding="utf-8").read()
    add("LC-N24", LOC_NAME, "测试耗时换算（42.5 s / 900 观测 = 47.2 ms/观测；/3600 预测 = 11.8 ms/条）",
        "报告应写 47.2 ms/观测 或 11.8 ms/条预测",
        "日志含 42.5 s：%s；报告 L257 写约 11.8 ms/观测（4 方法合计）" % ("42.5" in tlog),
        False, "日志/run_test_20261127_162329.log + 报告 L257")

    add("LC-N25", LOC_NAME, "报告“M3 ≤1 px 更多但全体 P95 高于 M1”表述", "正确（M1 0.6582 < M3 0.8906）",
        "M1 P95 %.4f；M3 P95 %.4f" % (num(allrows["M1"]["p95_error_valid_px"]), num(allrows["M3"]["p95_error_valid_px"])),
        num(allrows["M1"]["p95_error_valid_px"]) < num(allrows["M3"]["p95_error_valid_px"]),
        "UWLD_SIM_LOCALIZATION_REPORT.md §4.3")

    needles = ["168（18.67%）", "873（97.00%）", "798（88.67%）", "894（99.33%）",
               "1.4689", "0.1428", "0.1540", "0.1997", "2.9828", "0.6582", "1.3808", "0.8906",
               "3,600", "64 行", "96 行", "900/300/300"]
    missing = [s for s in needles if s not in report]
    add("LC-N26", LOC_NAME, "报告关键数字/分母在原文中出现", "全部出现",
        "全部出现" if not missing else "缺失: " + "、".join(missing), not missing,
        "UWLD_SIM_LOCALIZATION_REPORT.md")

    splits = {}
    for r in labels:
        splits[r["split"]] = splits.get(r["split"], 0) + 1
    test_seeds = sorted({int(num(r["wave_seed"])) for r in labels if r["split"] == "test"})
    add("LC-N27", LOC_NAME, "数据划分 900/300/300 帧、test 仅 1 个波动种子 638004",
        "train=900/val=300/test=300；test seed=[638004]",
        "%s；test seeds=%s" % (splits, test_seeds),
        splits == {"train": 900, "validation": 300, "test": 300} and test_seeds == [638004],
        "labels.csv + splits.csv")

    figs = [f for f in os.listdir(os.path.join(base, "图")) if f.endswith(".png")]
    add("LC-D20", LOC_NAME, "图/ 下 5 张 PNG 且可读", "5 张有效 PNG",
        "%d 张；有效 %d" % (len(figs), sum(1 for f in figs if png_ok(os.path.join(base, "图", f)))),
        len(figs) == 5 and all(png_ok(os.path.join(base, "图", f)) for f in figs), "图/")
    add("LC-D21", LOC_NAME, "日志/ 文件数", 25,
        len(os.listdir(os.path.join(base, "日志"))), len(os.listdir(os.path.join(base, "日志"))) == 25, "日志/")

    DETAILS["LC"] = {"preds": len(preds), "scores": len(scores), "summary": len(summ),
                     "paired": len(paired), "valsel": len(valsel), "verif": len(verif),
                     "m1m2": diff_by_dose, "dark": dark, "driver": driver, "helper": helper,
                     "frozen": frozen_sha, "pred_sha": pred_sha, "score_sha": score_sha}


# ============================================================================
# 5. 验收意见整改追踪
# ============================================================================
def remediation():
    recv_report = open(os.path.join(RECV, "RECEIVER_NOISE_REPORT.md"), encoding="utf-8").read()
    recv_lines = recv_report.splitlines()
    protocol_txt = open(os.path.join(RECV, "protocol.json"), encoding="utf-8").read()
    checklist = open(os.path.join(RECV, "接收机与水槽采集清单.md"), encoding="utf-8").read()
    driver = open(os.path.join(RECV, "run_receiver_noise_validation.m"), encoding="utf-8").read().splitlines()
    meas = open(os.path.join(RECV, "rnv_measure_methods.m"), encoding="utf-8").read().splitlines()
    loc_report = open(os.path.join(LOC, "UWLD_SIM_LOCALIZATION_REPORT.md"), encoding="utf-8").read()
    loc_lines = loc_report.splitlines()

    def lineno(lines, pat):
        for i, l in enumerate(lines):
            if re.search(pat, l):
                return i + 1
        return None

    ln = lineno(recv_lines, r"每个码字跨 96 帧")
    has_2336 = ("23 个" in recv_report and "36 个" in recv_report)
    add("RC-M01", RECV_NAME, "意见1 码字跨帧：应写 59 码字中 23 个占 2 帧、36 个占 3 帧，删除每个码字跨 96 帧",
        "已处理", ("未处理：报告 L%s 仍写每个码字跨 96 帧；全文无 23/36 拆分" % ln) if ln else "未处理：仍称跨 96 帧",
        has_2336, "RECEIVER_NOISE_REPORT.md L%s" % ln)

    four = ("四采样" in recv_report) or ("四采样" in protocol_txt) or ("四采样" in checklist)
    add("RC-M02", RECV_NAME, "意见2 判决模型：注明每比特四采样仅适用于历史未编码回放，LDPC 回放每比特 1 个等效高斯样本",
        "协议/报告/采集清单均注明适用范围", "未处理：三份文件均无四采样/每比特四采样适用范围说明",
        four, "protocol.json / RECEIVER_NOISE_REPORT.md / 接收机与水槽采集清单.md")

    hdr = read_csv(os.path.join(RECV, "结果", "receiver_noise_by_seed.csv"))[0]
    has_invalid_col = any("invalid" in h.lower() for h in hdr)
    add("RC-M03", RECV_NAME, "意见3 失跟列：aperture_outside / invalid_command / 其他方法排除 独立列 + 实际跟踪丢失判定说明",
        "应拆出 invalid_command 列并说明 lost 判定",
        "部分处理：已有 aperture_outside_frames / other_excluded_frames；但 rnv_measure_methods.m L45/L74 仍把 aperture_outside+invalid_command 合计为 lost_tracking_frames，无 invalid_command 独立列、报告未说明判定方法",
        False, "rnv_measure_methods.m L45/L74；结果/receiver_noise_by_seed.csv 45 列")

    all_5m = ("case \"all\"" in "\n".join(driver)) and ("run_5m_validation" in "\n".join(driver[33:38]))
    comment_all = any("全部" in driver[i] for i in range(2, 5))
    add("RC-M04", RECV_NAME, "意见4 复现入口：all 注释与实际范围一致，或总入口也跑 5 m",
        "已处理", "未处理：驱动 L4 注释仍写全部，all 分支仅 step1+10m+summary，不含 run_5m_validation",
        all_5m and not comment_all, "run_receiver_noise_validation.m L4/L34-37")

    thr_note = ("0.07865" in recv_report) or ("参考 BER" in recv_report) or ("参考BER" in recv_report)
    add("RC-M05", RECV_NAME, "意见5 threshold_uW：附理想未编码 BER 约 0.07865 的参考 BER 与推导",
        "已处理", "未处理：报告/协议/清单均无 0.07865 或参考 BER 说明（仅 L199 给 2sqrt2*sigma/(R*eta) 判决阈值）",
        thr_note, "RECEIVER_NOISE_REPORT.md L199")

    frozen_copy = []
    for dp, dn, fn in os.walk(LOC):
        for f in fn:
            if "908572" in f.lower() or "frozen_driver" in f.lower() or "run_localization_benchmark_908" in f.lower():
                frozen_copy.append(os.path.join(dp, f))
    add("LC-M01", LOC_NAME, "复核意见1 补齐精确冻结驱动版本（908572DC…）",
        "已处理", "未处理：交付内无冻结驱动副本，仅 frozen_protocol/freeze_fingerprint/post_freeze_fix_log 记录哈希",
        bool(frozen_copy), "目录检索 + 结果/freeze_fingerprint.json")

    dark = {r["method"]: int(num(r["false_positive_frames"])) for r in
            read_csv(os.path.join(LOC, "结果", "fixtures_dark_field_100frames.csv"))[1]}
    add("LC-M02", LOC_NAME, "复核意见2 改用配对暗场重跑（公共 100 帧，四配置；M1 54/M2 54/M3r6 6/M3r9 13）",
        "已处理", "未处理：fixtures_dark_field_100frames.csv 仍为 M2=54、M3r6=4、M3r9=15，无 M1；报告 §2.2 同旧值",
        set(dark) == {"M1", "M2", "M3r6", "M3r9"} and dark.get("M3r6") == 6 and dark.get("M3r9") == 13,
        "结果/fixtures_dark_field_100frames.csv + 报告 §2.2")

    m1m2_ok = ("65/300" in loc_report) and ("逐位相同" not in loc_report)
    add("LC-M03", LOC_NAME, "复核意见3a 订正 M1/M2 预测逐位相同：中信号档 65/300 中心差 >1e-9、最大 0.114 px",
        "已处理", "未处理：报告 L33/L180/L250 仍写逐位相同；实测中档 65/300、最大 0.114 px",
        m1m2_ok, "UWLD_SIM_LOCALIZATION_REPORT.md L33/L180/L250")

    ln147 = lineno(loc_lines, r"0\.354 px）高于")
    m3_ok = ("0.354 px）低于" in loc_report) or ("0.354 px 低于" in loc_report)
    add("LC-M04", LOC_NAME, "复核意见3b 订正 M3 r9 中位误差方向：0.354 px < r6 0.444 px",
        "已处理", "未处理：报告 L%s 仍写 0.354 px 高于 r6（0.444 px 反而更高），与 CSV 相反" % (ln147 or "147"),
        m3_ok, "UWLD_SIM_LOCALIZATION_REPORT.md L%s" % (ln147 or "147"))

    ln257 = lineno(loc_lines, r"11\.8 ms/观测")
    t_ok = ("47.2" in loc_report)
    add("LC-M05", LOC_NAME, "复核意见3c 订正耗时口径：42.5 s/900 观测 = 47.2 ms/观测，或 11.8 ms/条预测",
        "已处理", "未处理：报告 L%s 仍写约 11.8 ms/观测（4 方法合计），未写 47.2 ms/观测" % (ln257 or "257"),
        t_ok, "UWLD_SIM_LOCALIZATION_REPORT.md L%s" % (ln257 or "257"))

    add("LC-M06", LOC_NAME, "复核意见3d M3 ≤1 px 更多但全体 P95 高于 M1 表述",
        "已处理/本就正确", "已处理：报告 §4.3 明确 M1 P95 0.658 低于 M3 0.891；数据一致",
        True, "UWLD_SIM_LOCALIZATION_REPORT.md §4.3")

    add("LC-M07", LOC_NAME, "复核意见3c 续：总耗时不足以判断单方法端到端实时性",
        "已处理/应弱化实时性结论",
        "未处理：报告 L257 仍称对 25 fps 单帧任务余量充足；47.2 ms/观测 > 40 ms/帧，且含 I/O，不能据此判断单方法实时性",
        False, "UWLD_SIM_LOCALIZATION_REPORT.md L257")


# ============================================================================
# main
# ============================================================================
def main():
    inventory("RC", RECV, RECV_NAME, 58, 3321151, "2026-11-27 15:32:27")
    inventory("LC", LOC, LOC_NAME, 108, 5640783, "2026-11-27 16:43:07")

    recv_key = ["RECEIVER_NOISE_REPORT.md", "protocol.json", "SHA256.csv",
                "结果/receiver_noise_by_seed.csv", "结果/receiver_noise_summary.csv",
                "receiver_noise_5m_by_seed.csv", "结果/legacy_regression.csv",
                "结果/legacy_noise_scan.csv", "结果/独立复核.csv", "结果/独立复核说明.md",
                "work/rv_verify.py", "work/rv_summary.json",
                "run_receiver_noise_validation.m", "rnv_measure_methods.m", "run_5m_validation.m",
                "接收机与水槽采集清单.md", "盲测划分方案.md"]
    loc_key = ["UWLD_SIM_LOCALIZATION_REPORT.md", "frozen_protocol.json", "SHA256.csv",
               "test_predictions.csv", "test_scores.csv", "test_summary.csv", "paired_comparison.csv",
               "结果/freeze_fingerprint.json", "结果/post_freeze_fix_log.md",
               "结果/verification_summary.csv", "结果/verification_notes.md",
               "verify_localization_results.m", "run_localization_benchmark.m", "lsb_localize.m"]
    for i, rel in enumerate(recv_key):
        exists_check("RC", RECV_NAME, RECV, 5 + i, rel)
    for i, rel in enumerate(loc_key):
        exists_check("LC", LOC_NAME, LOC, 5 + i, rel)

    manifest("RC", RECV_NAME, RECV, recv_key)
    manifest("LC", LOC_NAME, LOC, loc_key)

    for tag, base, name, rep_rel in [("RC", RECV, RECV_NAME, "RECEIVER_NOISE_REPORT.md"),
                                      ("LC", LOC, LOC_NAME, "UWLD_SIM_LOCALIZATION_REPORT.md")]:
        files = walk(base)
        sha_m = max(f["mtime"] for f in files if f["rel"] == "SHA256.csv")
        newer = [f["rel"] for f in files if f["rel"] != "SHA256.csv" and f["mtime"] > sha_m + 1e-6]
        add(tag + "-F07", name, "交付文件 mtime <= SHA256.csv mtime（清单生成后无改动）", "0 个晚于清单",
            "0 个" if not newer else "%d 个: %s" % (len(newer), "、".join(newer[:8])), not newer,
            "SHA256.csv mtime")
        rep_m = os.path.getmtime(os.path.join(base, rep_rel))
        add(tag + "-F08", name, "SHA256.csv 生成于报告定稿后", "清单 mtime > 报告 mtime",
            "%s > %s" % (fmt_mtime(sha_m), fmt_mtime(rep_m)), sha_m > rep_m, "mtime")
        _, shrows = read_csv(os.path.join(base, "SHA256.csv"))
        sizes = sorted((int(r["bytes"]) for r in shrows if r["path"] and os.path.isfile(r["path"])), reverse=True)
        add(tag + "-F09", name, "SHA256.csv 最大单文件字节（所有条目均已逐行重算）", "信息项",
            "%d bytes (%.1f MB)；共重算 %d 条" % (sizes[0], sizes[0] / 1048576.0, len(sizes)),
            True, "SHA256.csv")

    recv_figs = [f for f in os.listdir(os.path.join(RECV, "图")) if f.endswith(".png")]
    add("RC-D30", RECV_NAME, "图/ 下 4 张 PNG 且可读", "4 张有效 PNG",
        "%d 张；有效 %d" % (len(recv_figs), sum(1 for f in recv_figs if png_ok(os.path.join(RECV, "图", f)))),
        len(recv_figs) == 4 and all(png_ok(os.path.join(RECV, "图", f)) for f in recv_figs), "图/")
    add("RC-D31", RECV_NAME, "日志/ 文件数", 13,
        len(os.listdir(os.path.join(RECV, "日志"))), len(os.listdir(os.path.join(RECV, "日志"))) == 13, "日志/")

    audit_recv()
    audit_loc()
    remediation()

    out_csv = os.path.join(OUTDIR, "audit_rounds.csv")
    with open(out_csv, "w", encoding="utf-8-sig", newline="") as fh:
        wr = csv.DictWriter(fh, fieldnames=["check", "dir", "item", "expected", "actual", "pass", "source"])
        wr.writeheader()
        for r in ROWS:
            wr.writerow(r)
    with open(os.path.join(OUTDIR, "work", "audit_details.json"), "w", encoding="utf-8") as fh:
        json.dump(DETAILS, fh, ensure_ascii=False, indent=1)

    total = len(ROWS)
    failed = [r for r in ROWS if r["pass"] == "0"]
    print("checks=%d pass=%d fail=%d" % (total, total - len(failed), len(failed)))
    for r in failed:
        print("FAIL %s | %s | %s" % (r["check"], r["item"], r["actual"][:200]))
    print("CSV -> " + out_csv)


if __name__ == "__main__":
    main()
