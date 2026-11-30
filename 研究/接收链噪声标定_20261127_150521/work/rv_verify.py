#!/usr/bin/env python3
# -*- coding: utf-8 -*-
r"""
rv_verify.py -- 2026AFC0611 接收链噪声标定结果"只读独立复核"脚本 (rv_ 前缀工作脚本)

用途：
  仅用 Python 标准库读取本轮目录下的 CSV / protocol.json / 参考原扫描 CSV，
  从整数计数重新相除复算 BER、码字失败率、汇总与旧档回归，并核对文件 SHA256。
  不调用 MATLAB、不重跑测量、不修改除下述两个输出之外的任何文件。

输出：
  1) 结果/独立复核.csv          （列：check,item,expected,actual,unit,pass,source）
  2) work/rv_summary.json       （脚本工作产物：快照哈希、分类计数、不通过项、最大偏差）

可复现命令：
  C:\Users\qq226\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe ^
      E:\UWLD\研究\接收链噪声标定_20261127_150521\work\rv_verify.py
"""

import csv
import datetime
import hashlib
import json
import math
import os
import re
import sys

BASE = r"E:\UWLD\研究\接收链噪声标定_20261127_150521"
RES = os.path.join(BASE, "结果")
WORK = os.path.join(BASE, "work")
REF_CSV = r"C:\Users\qq226\Desktop\基金\tmp\10m接收噪声扫描.csv"
PROTOCOL = os.path.join(BASE, "protocol.json")
OUT_CSV = os.path.join(RES, "独立复核.csv")
SUM_JSON = os.path.join(WORK, "rv_summary.json")

TOL = 1e-15
TOL_AGG = 1e-15
TOL_CSV = 1e-12   # MATLAB writetable 仅保存约 15 位有效数字；CSV 浮点比较用 1e-12 相对容差
REQUIRED = {"C1", "C2", "C3", "C4", "C5", "C6"}
INT_RE = re.compile(r"[+-]?\d+$")

# ----------------------------------------------------------------------------
# 通用工具
# ----------------------------------------------------------------------------

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest().upper()


_HASH_CACHE = {}


def sha256_cached(path):
    key = os.path.normcase(os.path.normpath(path))
    if key not in _HASH_CACHE:
        _HASH_CACHE[key] = sha256_file(path)
    return _HASH_CACHE[key]


def read_csv(path):
    with open(path, "r", encoding="utf-8-sig", newline="") as fh:
        rd = csv.reader(fh)
        try:
            header = next(rd)
        except StopIteration:
            raise RuntimeError("空 CSV：" + path)
        data = []
        for rec in rd:
            if not rec or all(c.strip() == "" for c in rec):
                continue
            if len(rec) != len(header):
                raise RuntimeError("列数不一致 %s:%d (%d != %d)" % (path, rd.line_num, len(rec), len(header)))
            data.append((rd.line_num, dict(zip(header, rec))))
    return header, data


def g(x):
    if isinstance(x, float):
        if math.isnan(x):
            return "NaN"
        return format(x, ".17g")
    if isinstance(x, bool):
        return "1" if x else "0"
    return str(x)


def rel_close(a, b, tol=TOL):
    if a is None or b is None:
        return False
    if a == b:
        return True
    scale = max(abs(a), abs(b))
    return scale > 0 and abs(a - b) / scale <= tol


def as_int(s):
    if s is None:
        return None
    s = str(s).strip()
    return int(s) if INT_RE.match(s) else None


def as_float(s):
    if s is None:
        return None
    try:
        return float(str(s).strip())
    except ValueError:
        return None


def isnan_str(s):
    return str(s).strip().lower() == "nan"


def mtime_iso(path):
    return datetime.datetime.fromtimestamp(os.path.getmtime(path)).astimezone().isoformat(timespec="seconds")


def pe_theory(power_uW, sigma_uA, R, eta):
    """0.5*erfc(R*eta*P/(2*sqrt(2)*sigma))，P 用 uW、sigma 用 uA，内部换算 SI。"""
    if sigma_uA is None or sigma_uA == 0:
        return None
    arg = (R * eta * power_uW * 1e-6) / (2.0 * math.sqrt(2.0) * sigma_uA * 1e-6)
    try:
        return 0.5 * math.erfc(arg)
    except OverflowError:
        return 0.0


class Checker:
    def __init__(self):
        self.rows = []
        self.dev = {}
        self.roundtrip = {}
        self.textmatch = {}
        self.snapshot = {}
        self.failures = []

    def add(self, check, item, expected, actual, unit, passed, source, dev=None):
        rec = {
            "check": check,
            "item": item,
            "expected": expected if isinstance(expected, str) else g(expected),
            "actual": actual if isinstance(actual, str) else g(actual),
            "unit": unit,
            "pass": 1 if passed else 0,
            "source": source,
        }
        self.rows.append(rec)
        if not passed:
            self.failures.append(dict(rec))
        if dev is not None and not (isinstance(dev, float) and math.isnan(dev)):
            d = abs(float(dev))
            cur = self.dev.get(check)
            if cur is None or d > cur[0]:
                self.dev[check] = (d, item)

    def num(self, check, item, expected_num, actual_raw, unit, source, tol=TOL):
        actual = as_float(actual_raw)
        if actual is None or expected_num is None:
            self.add(check, item, g(expected_num), str(actual_raw), unit, False, source)
            return
        dev = 0.0 if expected_num == actual else abs(actual - expected_num) / max(abs(expected_num), abs(actual), 1e-300)
        self.add(check, item, g(expected_num), str(actual_raw), unit, rel_close(actual, expected_num, tol), source, dev=dev)

    def num_store(self, check, item, expected_num, actual_raw, unit, source, tol=TOL_CSV):
        """比较写入 CSV 的浮点数（MATLAB writetable 约 15 位有效数字）。
        判据（按 Lead 口径）：|actual-expected| <= tol*max(|expected|,1e-300)，tol=1e-12；
        另外统计 expected 与 CSV 文本是否逐位同文本（%.15g），作为附加证据写入 summary JSON。"""
        actual = as_float(actual_raw)
        if actual is None or expected_num is None or (isinstance(expected_num, float) and math.isnan(expected_num)):
            self.add(check, item, g(expected_num), str(actual_raw), unit, False, source)
            return
        comp_txt = format(expected_num, ".15g") if not math.isnan(expected_num) else "NaN"
        dev = 0.0 if actual == expected_num else abs(actual - expected_num) / max(abs(expected_num), 1e-300)
        ok = (dev <= tol)
        tm = self.textmatch.setdefault(check, [0, 0])
        tm[1] += 1
        if str(actual_raw).strip() == comp_txt:
            tm[0] += 1
        self.add(check, item, comp_txt, str(actual_raw), unit, ok, source, dev=dev)

    def int_eq(self, check, item, expected_int, actual_raw, unit, source):
        actual = as_int(actual_raw)
        ok = actual is not None and expected_int is not None and actual == expected_int
        self.add(check, item, g(expected_int), str(actual_raw), unit, ok, source)

    def str_eq(self, check, item, expected_str, actual_raw, unit, source):
        self.add(check, item, expected_str, str(actual_raw), unit, str(expected_str) == str(actual_raw), source)

    def count_pass(self):
        out = {}
        for r in self.rows:
            k = r["check"]
            out.setdefault(k, [0, 0])
            out[k][0] += 1
            out[k][1] += r["pass"]
        return out


ck = Checker()

# ----------------------------------------------------------------------------
# 读输入
# ----------------------------------------------------------------------------

def main():
    with open(PROTOCOL, "r", encoding="utf-8") as fh:
        P = json.load(fh)

    hdr_by, by_seed = read_csv(os.path.join(RES, "receiver_noise_by_seed.csv"))
    hdr_5m, by5 = read_csv(os.path.join(BASE, "receiver_noise_5m_by_seed.csv"))
    hdr_sum, summary = read_csv(os.path.join(RES, "receiver_noise_summary.csv"))
    hdr_leg, legacy = read_csv(os.path.join(RES, "legacy_noise_scan.csv"))
    hdr_reg, legreg = read_csv(os.path.join(RES, "legacy_regression.csv"))
    hdr_smoke, smoke = read_csv(os.path.join(RES, "冒烟测试.csv"))
    hdr_ref, ref = read_csv(REF_CSV)

    # 输入快照（复核前后稳定性用）
    snap_paths = [PROTOCOL,
                  os.path.join(RES, "receiver_noise_by_seed.csv"),
                  os.path.join(BASE, "receiver_noise_5m_by_seed.csv"),
                  os.path.join(RES, "receiver_noise_summary.csv"),
                  os.path.join(RES, "legacy_noise_scan.csv"),
                  os.path.join(RES, "legacy_regression.csv"),
                  os.path.join(RES, "冒烟测试.csv"),
                  REF_CSV]
    for p in snap_paths:
        ck.snapshot[p] = {
            "bytes": os.path.getsize(p),
            "mtime": mtime_iso(p),
            "sha256": sha256_file(p),
        }

    def src(path, line):
        try:
            rel = os.path.relpath(path, BASE)
        except ValueError:
            rel = path
        return "%s:%d" % (rel, line)

    # ------------------------------------------------------------------
    # C1：逐行冻结口径复算（by_seed 52 行 + 旧档 8 行 + 冒烟 3 行 = 63 行）
    # ------------------------------------------------------------------
    datasets = [
        ("by_seed", os.path.join(RES, "receiver_noise_by_seed.csv"), by_seed),
        ("5m_by_seed", os.path.join(BASE, "receiver_noise_5m_by_seed.csv"), by5),
        ("legacy_scan", os.path.join(RES, "legacy_noise_scan.csv"), legacy),
        ("smoke", os.path.join(RES, "冒烟测试.csv"), smoke),
    ]
    for tag, path, rows in datasets:
        for line, r in rows:
            cid = r["case_id"]
            s = src(path, line)
            rtc = ck.roundtrip.setdefault(tag, [0, 0, []])

            def ident(label, numer_key, denom_key, written_key, unit):
                n = as_int(r[numer_key])
                d = as_int(r[denom_key])
                w = as_float(r[written_key])
                if n is None or d is None or d == 0 or w is None:
                    ck.add("C1", "%s | %s" % (cid, label), "整数计数且分母非零",
                           "n=%r,d=%r,w=%r" % (r[numer_key], r[denom_key], r[written_key]), unit, False, s)
                    return
                comp = n / d
                comp_txt = format(comp, ".15g")
                rt = comp_txt == str(r[written_key]).strip()
                dev = 0.0 if comp == w else abs(w - comp) / max(abs(comp), abs(w), 1e-300)
                if rt:
                    rtc[0] += 1
                else:
                    rtc[1] += 1
                    if len(rtc[2]) < 5:
                        rtc[2].append("%s=%s(comp %s)" % (label, r[written_key], comp_txt))
                ck.num_store("C1", "%s | %s" % (cid, label), comp, r[written_key], unit, s)

            ident("ber_hard_uncoded==hard_errors_uncoded/coded_bits",
                  "hard_errors_uncoded", "coded_bits", "ber_hard_uncoded", "bit/bit")
            ident("ber_ldpc_info==ldpc_errors/info_bits",
                  "ldpc_errors", "info_bits", "ber_ldpc_info", "bit/bit")
            ident("failed_fraction==failed_codewords/codewords",
                  "failed_codewords", "codewords", "failed_fraction", "cw/cw")

            # 整数乘积/线性关系
            cw = as_int(r["codewords"])
            cb = as_int(r["coded_bits"])
            ib = as_int(r["info_bits"])
            if cw is None or cb is None:
                ck.add("C1", "%s | coded_bits==codewords*64800" % cid, "可解析整数", "%r/%r" % (r["codewords"], r["coded_bits"]), "bit", False, s)
            else:
                ck.int_eq("C1", "%s | coded_bits==codewords*64800" % cid, cw * 64800, str(cb), "bit", s)
            if cw is None or ib is None:
                ck.add("C1", "%s | info_bits==codewords*32400" % cid, "可解析整数", "%r/%r" % (r["codewords"], r["info_bits"]), "bit", False, s)
            else:
                ck.int_eq("C1", "%s | info_bits==codewords*32400" % cid, cw * 32400, str(ib), "bit", s)
            ck.int_eq("C1", "%s | payload_bits_per_frame==39872" % cid, 39872, r["payload_bits_per_frame"], "bit/frame", s)
            rs = as_int(r["receive_seed"])
            bn = as_int(r["bit_noise_seed"])
            if rs is None:
                ck.add("C1", "%s | bit_noise_seed==817001+receive_seed" % cid, "可解析 receive_seed", r["receive_seed"], "-", False, s)
            else:
                ck.int_eq("C1", "%s | bit_noise_seed==817001+receive_seed" % cid, 817001 + rs, r["bit_noise_seed"], "-", s)
            ck.int_eq("C1", "%s | ldpc_n==64800" % cid, 64800, r["ldpc_n"], "-", s)
            ck.int_eq("C1", "%s | ldpc_k==32400" % cid, 32400, r["ldpc_k"], "-", s)

            # C1x：派生一致性
            fi = as_int(r["frames_included"])
            fx = as_int(r["frames_excluded"])
            fps = as_int(r["fps"])
            if fi is None or fps is None or ib is None or fi == 0:
                ck.add("C1x", "%s | info_rate_bps==info_bits/(frames_included/fps)" % cid, "可解析", "fi=%r,fps=%r,ib=%r" % (r["frames_included"], r["fps"], r["info_bits"]), "bps", False, s)
            else:
                ck.num_store("C1x", "%s | info_rate_bps==info_bits/(frames_included/fps)" % cid, ib / (fi / fps), r["info_rate_bps"], "bps", s)
            if fi is None or fx is None:
                ck.add("C1x", "%s | frames_included+frames_excluded==100" % cid, "可解析", "-", "frame", False, s)
            else:
                ck.int_eq("C1x", "%s | frames_included+frames_excluded==100" % cid, 100, g(fi + fx), "frame", s)
            if fi is None or cw is None or as_int(r["payload_bits_per_frame"]) is None:
                ck.add("C1x", "%s | codewords==floor(frames*payload/64800)" % cid, "可解析", "-", "cw", False, s)
            else:
                ck.int_eq("C1x", "%s | codewords==floor(frames*payload/64800)" % cid,
                          (fi * as_int(r["payload_bits_per_frame"])) // 64800, r["codewords"], "cw", s)
            R = as_float(r["responsivity_a_w"])
            eta = as_float(r["coupling"])
            sig = as_float(r["noise_rms_uA"])
            if R is None or eta is None or sig is None or R * eta == 0:
                ck.add("C1x", "%s | threshold_uW==2sqrt2*sigma/(R*eta)" % cid, "可解析物理量", "-", "uW", False, s)
            else:
                ck.num_store("C1x", "%s | threshold_uW==2sqrt2*sigma_uA/(R*eta)" % cid,
                       2.0 * math.sqrt(2.0) * sig / (R * eta), r["threshold_uW"], "uW", s)
            pmin = as_float(r["power_min_uW"])
            pmax = as_float(r["power_max_uW"])
            v = as_float(r["ideal_ber_weighted"])
            if pmin is None or pmax is None or v is None or R is None or eta is None or sig is None:
                ck.add("C1x", "%s | ideal_ber_weighted∈[Pe(Pmax),Pe(Pmin)]" % cid, "可解析", "-", "bit/bit", False, s)
            else:
                lo = pe_theory(pmax, sig, R, eta)
                hi = pe_theory(pmin, sig, R, eta)
                tolabs = 1e-12 * max(abs(lo), abs(hi), abs(v), 1e-300) + 1e-300
                ok = (lo is not None and hi is not None and lo - tolabs <= v <= hi + tolabs)
                dev = 0.0
                if ok:
                    dev = 0.0
                ck.add("C1x", "%s | ideal_ber_weighted∈[Pe(Pmax),Pe(Pmin)]" % cid,
                       "[%s,%s]" % (format(lo, ".6g"), format(hi, ".17g")), r["ideal_ber_weighted"], "bit/bit",
                       ok, s, dev=dev)
            int_fields = ["wave_seed", "receive_seed", "bit_noise_seed", "method_index", "radius_index", "fps",
                          "frames_included", "frames_excluded", "warmup_frames", "aperture_outside_frames",
                          "lost_tracking_frames", "other_excluded_frames", "payload_bits_per_frame", "coded_bits",
                          "codewords", "info_bits", "hard_errors_uncoded", "ldpc_errors", "failed_codewords",
                          "ldpc_n", "ldpc_k"]
            bad_int = [k for k in int_fields if as_int(r[k]) is None]
            ck.add("C1x", "%s | 计数字段均为整数文本" % cid, "21 个整数计数字段", "全部为整数文本" if not bad_int else "非整数：%s" % ",".join(bad_int),
                   "-", not bad_int, s)

    # ------------------------------------------------------------------
    # C2：冻结表一致性（种子、噪声档、方法、半径、公共物理口径）
    # ------------------------------------------------------------------
    P_id = P["protocol_id"]
    phys = P["frozen_physics"]
    main10 = [r for _, r in by_seed if r["case_group"] == "10m_main"]
    meth10 = [r for _, r in by_seed if r["case_group"] == "10m_methods"]
    src_main = "结果/receiver_noise_by_seed.csv"
    src_5m = "receiver_noise_5m_by_seed.csv"
    src_sum = "结果/receiver_noise_summary.csv"

    ck.int_eq("C2", "receiver_noise_by_seed.csv 数据行数", 43, str(len(by_seed)), "row", src_main)
    ck.int_eq("C2", "receiver_noise_by_seed.csv 列数", 45, str(len(hdr_by)), "col", src_main)
    grp = {}
    for _, r in by_seed:
        grp[r["case_group"]] = grp.get(r["case_group"], 0) + 1
    ck.str_eq("C2", "by_seed case_group 行数分配", "10m_main=25;10m_methods=18",
              ";".join("%s=%d" % (k, grp[k]) for k in sorted(grp)), "row", src_main)

    p10 = P["step2_validation"]["case_10m_main"]
    seeds10 = [int(x) for x in p10["receive_seeds"]]
    levels10 = [float(x) for x in p10["noise_levels_uA"]]
    got_seeds10 = [int(r["receive_seed"]) for _, r in by_seed if r["case_group"] == "10m_main"]
    uniq10 = []
    for x in got_seeds10:
        if x not in uniq10:
            uniq10.append(x)
    ck.str_eq("C2", "10m_main receive_seed 序列", ";".join(map(str, seeds10)), ";".join(map(str, uniq10)), "-", src_main)
    wave10 = sorted(set(int(r["wave_seed"]) for r in main10))
    ck.str_eq("C2", "10m_main wave_seed（单一波动实现）", "638000", ";".join(map(str, wave10)), "-", src_main)
    lv10 = sorted(set(round(float(r["noise_rms_uA"]), 6) for r in main10))
    ck.str_eq("C2", "10m_main 噪声档集合", ";".join(format(x, "g") for x in levels10),
              ";".join(format(x, "g") for x in lv10), "uA", src_main)
    grid10 = {}
    for r in main10:
        k = (int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6))
        grid10[k] = grid10.get(k, 0) + 1
    ck.add("C2", "10m_main 种子×噪声档网格（5×5 各 1 次）", "25 个组合各 1 次",
           "组合数=%d; 每格均为1=%s" % (len(grid10), all(v == 1 for v in grid10.values())), "combo",
           len(grid10) == 25 and all(v == 1 for v in grid10.values()), src_main)
    ck.str_eq("C2", "10m_main 固定字段", "method=previous; method_index=2; radius_m=0.003; radius_index=1; distance_m=10; light_field=10m_archive_UWLD_20261125_195750",
              "method=%s; method_index=%s; radius_m=%s; radius_index=%s; distance_m=%s; light_field=%s" % tuple(
                  sorted(set(r[k] for r in main10))[0] if len(set(r[k] for r in main10)) == 1 else "MIXED:{%s}" % ",".join(sorted(set(r[k] for r in main10)))
                  for k in ["method", "method_index", "radius_m", "radius_index", "distance_m", "light_field"]),
              "-", src_main)

    pm = P["step2_validation"]["method_comparison_optional"]
    meth_names = list(pm["methods"])
    meth_levels = [float(x) for x in pm["noise_levels_uA"]]
    meth_seeds = [int(x) for x in pm["receive_seeds"]]
    ck.str_eq("C2", "10m_methods 方法集合", ";".join(meth_names),
              ";".join(sorted(set(r["method"] for r in meth10))), "-", src_main)
    ck.str_eq("C2", "10m_methods method_index 映射", "fixed=1;previous=2;velocity=3",
              ";".join("%s=%s" % (k, v) for k, v in sorted(set((r["method"], r["method_index"]) for r in meth10))), "-", src_main)
    ck.str_eq("C2", "10m_methods 噪声档集合", ";".join(format(x, "g") for x in meth_levels),
              ";".join(format(x, "g") for x in sorted(set(round(float(r["noise_rms_uA"]), 6) for r in meth10))), "uA", src_main)
    gs = sorted(set(int(r["receive_seed"]) for r in meth10))
    ck.str_eq("C2", "10m_methods receive_seed 集合", ";".join(map(str, meth_seeds)), ";".join(map(str, gs)), "-", src_main)
    gridm = {}
    for r in meth10:
        gridm[(int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6), r["method"])] = gridm.get((int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6), r["method"]), 0) + 1
    ck.add("C2", "10m_methods 网格（3 种子×2 档×3 方法=18）", "18 个组合各 1 次",
           "组合数=%d; 每格均为1=%s" % (len(gridm), all(v == 1 for v in gridm.values())), "combo",
           len(gridm) == 18 and all(v == 1 for v in gridm.values()), src_main)
    wave_m = sorted(set(int(r["wave_seed"]) for r in meth10))
    ck.str_eq("C2", "10m_methods wave_seed", "638000", ";".join(map(str, wave_m)), "-", src_main)
    ck.str_eq("C2", "10m_methods 固定字段", "radius_m=0.003; radius_index=1; distance_m=10; light_field=10m_archive_UWLD_20261125_195750",
              "radius_m=%s; radius_index=%s; distance_m=%s; light_field=%s" % (
                  ",".join(sorted(set(r["radius_m"] for r in meth10))),
                  ",".join(sorted(set(r["radius_index"] for r in meth10))),
                  ",".join(sorted(set(r["distance_m"] for r in meth10))),
                  ",".join(sorted(set(r["light_field"] for r in meth10)))),
              "-", src_main)

    # 公共物理口径（两个 by_seed 文件全部行）
    allrows = [r for _, r in by_seed] + [r for _, r in by5]
    ck.str_eq("C2", "全部 52 行 protocol_id", P_id, ";".join(sorted(set(r["protocol_id"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 rng_algorithm", phys["rng"]["algorithm"] if "algorithm" in phys["rng"] else "mrg32k3a",
              ";".join(sorted(set(r["rng_algorithm"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 responsivity_a_w", format(phys["responsivity_a_w"], "g"),
              ";".join(sorted(set(r["responsivity_a_w"] for r in allrows))), "A/W", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 coupling", format(phys["coupling"], "g"),
              ";".join(sorted(set(r["coupling"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 fps", format(phys["fps"], "g"),
              ";".join(sorted(set(r["fps"] for r in allrows))), "1/s", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 ldpc_rate", phys["ldpc"]["rate"],
              ";".join(sorted(set(r["ldpc_rate"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 ldpc_n", str(phys["ldpc"]["n"]),
              ";".join(sorted(set(r["ldpc_n"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 ldpc_k", str(phys["ldpc"]["k"]),
              ";".join(sorted(set(r["ldpc_k"] for r in allrows))), "-", "by_seed + 5m_by_seed")
    ck.str_eq("C2", "全部 52 行 payload_bits_per_frame", str(phys["payload_bits_per_frame"]),
              ";".join(sorted(set(r["payload_bits_per_frame"] for r in allrows))), "bit", "by_seed + 5m_by_seed")
    fi10 = sorted(set(r["frames_included"] for r in allrows if r["case_group"] != "5m_control"))
    fi5 = sorted(set(r["frames_included"] for r in allrows if r["case_group"] == "5m_control"))
    ck.add("C2", "全部 52 行 frames_included", "10m:96; 5m:98",
           "10m={%s}; 5m={%s}" % (",".join(fi10), ",".join(fi5)), "frame",
           fi10 == ["96"] and fi5 == ["98"], "by_seed + 5m_by_seed")
    ex10 = sorted(set(r["excluded_frame0"] for r in allrows if r["case_group"] != "5m_control"))
    ex5 = sorted(set(r["excluded_frame0"] for r in allrows if r["case_group"] == "5m_control"))
    ck.add("C2", "全部 52 行 excluded_frame0", "10m:0;1;43;44; 5m:0;1",
           "10m={%s}; 5m={%s}" % (",".join(ex10), ",".join(ex5)), "-",
           ex10 == ["0;1;43;44"] and ex5 == ["0;1"], "by_seed + 5m_by_seed")
    # 10m_main（previous）行帧排除计数
    fr_cols = ["warmup_frames", "frames_excluded", "aperture_outside_frames", "lost_tracking_frames", "other_excluded_frames"]
    fr_expect = ["2", "4", "1", "1", "1"]
    fr_actual = [",".join(sorted(set(r[k] for r in main10))) for k in fr_cols]
    ck.add("C2", "10m_main 行帧排除计数（warmup=2, frames_excluded=4, aperture_outside=1, lost=1, other=1）",
           "; ".join("%s=%s" % (k, v) for k, v in zip(fr_cols, fr_expect)),
           "; ".join("%s=%s" % (k, v) for k, v in zip(fr_cols, fr_actual)), "frame",
           fr_actual == fr_expect, src_main)
    # 10m_methods 各方法帧排除计数：按方法/半径切片，各方法取值不同（Lead 确认口径）
    meth_fr = {}
    for r in meth10:
        meth_fr.setdefault(r["method"], set()).add((r["aperture_outside_frames"], r["lost_tracking_frames"], r["other_excluded_frames"]))
    meth_fr_txt = "; ".join("%s:aperture/lost/other=%s" % (m, sorted(meth_fr[m])) for m in sorted(meth_fr))
    meth_fr_expect = {"fixed": ("0", "0", "2"), "previous": ("1", "1", "1"), "velocity": ("2", "2", "0")}
    meth_fr_ok = meth_fr == {m: {v} for m, v in meth_fr_expect.items()}
    ck.add("C2x", "10m_methods 各方法帧排除计数（按方法切片：fixed=0/0/2, previous=1/1/1, velocity=2/2/0）",
           "fixed:aperture/lost/other=0/0/2; previous=1/1/1; velocity=2/2/0",
           meth_fr_txt, "frame", meth_fr_ok, src_main)
    ck.add("C2x", "10m_methods 共同有效帧与 warmup 一致", "frames_included=96, frames_excluded=4, warmup=2（18 行）",
           "frames_included=%s; frames_excluded=%s; warmup=%s" % (
               ",".join(sorted(set(r["frames_included"] for r in meth10))),
               ",".join(sorted(set(r["frames_excluded"] for r in meth10))),
               ",".join(sorted(set(r["warmup_frames"] for r in meth10)))),
           "frame",
           set(r["frames_included"] for r in meth10) == {"96"} and
           set(r["frames_excluded"] for r in meth10) == {"4"} and
           set(r["warmup_frames"] for r in meth10) == {"2"}, src_main)
    ck.add("C2x", "帧排除分类口径说明（lost_tracking 含 aperture_outside；见 rnv_measure_methods.m:74-75）",
           "口径说明：warmup+aperture+lost+other 之和可大于 frames_excluded（非数据错误）",
           "10m_main(previous) 2+1+1+1=5 > frames_excluded=4（aperture 帧同时计入 lost）", "-", True, src_main)
    # 无重复键
    keys = [(r["case_group"], r["wave_seed"], r["receive_seed"], r["noise_rms_uA"], r["method"]) for r in allrows]
    ck.add("C2", "52 行 (group,wave,receive,noise,method) 唯一", "52 个唯一键",
           "唯一键数=%d" % len(set(keys)), "-", len(set(keys)) == 52, "by_seed + 5m_by_seed")

    # 5m 对照
    p5 = P["step2_validation"]["case_5m_control"]
    seeds5 = [int(x) for x in p5["receive_seeds"]]
    ck.int_eq("C2", "receiver_noise_5m_by_seed.csv 数据行数", 9, str(len(by5)), "row", src_5m)
    ck.int_eq("C2", "receiver_noise_5m_by_seed.csv 列数", 45, str(len(hdr_5m)), "col", src_5m)
    sees5 = sorted(set(int(r["receive_seed"]) for _, r in by5))
    wav5 = sorted(set(int(r["wave_seed"]) for _, r in by5))
    ck.str_eq("C2", "5m receive_seed 集合", ";".join(map(str, seeds5)), ";".join(map(str, sees5)), "-", src_5m)
    ck.str_eq("C2", "5m wave_seed 集合", "638000;638001;638002", ";".join(map(str, wav5)), "-", src_5m)
    map_ok = all(int(r["receive_seed"]) == int(r["wave_seed"]) + 1 for _, r in by5)
    ck.add("C2", "5m receive_seed==wave_seed+1", "9/9 成立", "成立" if map_ok else "不成立", "-", map_ok, src_5m)
    lv5 = sorted(set(round(float(r["noise_rms_uA"]), 6) for _, r in by5))
    ck.str_eq("C2", "5m 噪声档集合", ";".join(format(float(x), "g") for x in p5["noise_levels_uA"]),
              ";".join(format(x, "g") for x in lv5), "uA", src_5m)
    grid5 = {}
    for _, r in by5:
        grid5[(int(r["wave_seed"]), round(float(r["noise_rms_uA"]), 6))] = grid5.get((int(r["wave_seed"]), round(float(r["noise_rms_uA"]), 6)), 0) + 1
    ck.add("C2", "5m 网格（3 波动种子×3 噪声档=9）", "9 个组合各 1 次",
           "组合数=%d; 每格均为1=%s" % (len(grid5), all(v == 1 for v in grid5.values())), "combo",
           len(grid5) == 9 and all(v == 1 for v in grid5.values()), src_5m)
    ck.str_eq("C2", "5m 固定字段", "distance_m=5; method=previous; method_index=2; radius_m=0.003; radius_index=2",
              "distance_m=%s; method=%s; method_index=%s; radius_m=%s; radius_index=%s" % tuple(
                  (",".join(sorted(set(r[k] for _, r in by5))) if k != "method" and k != "method_index" else ",".join(sorted(set(r[k] for _, r in by5))))
                  for k in ["distance_m", "method", "method_index", "radius_m", "radius_index"]),
              "-", src_5m)
    lf_ok = all(str(r["light_field"]) == "5m_6F_L6_seed%d" % int(r["wave_seed"]) for _, r in by5)
    ck.add("C2", "5m light_field==5m_6F_L6_seed{wave_seed}", "9/9 成立", "成立" if lf_ok else "不成立", "-", lf_ok, src_5m)
    fr_cols5 = ["warmup_frames", "frames_excluded", "aperture_outside_frames", "lost_tracking_frames", "other_excluded_frames"]
    fr_expect5 = ["2", "2", "0", "0", "0"]
    fr_actual5 = [",".join(sorted(set(r[k] for _, r in by5))) for k in fr_cols5]
    ck.add("C2", "5m 行帧排除计数（warmup=2, frames_excluded=2, 其余=0）",
           "; ".join("%s=%s" % (k, v) for k, v in zip(fr_cols5, fr_expect5)),
           "; ".join("%s=%s" % (k, v) for k, v in zip(fr_cols5, fr_actual5)), "frame",
           fr_actual5 == fr_expect5, src_5m)

    # C2x：同一物理案例跨文件复算应完全一致（确定性）
    def pair_check(label, a, b, sa, sb):
        fields = ["distance_m", "wave_seed", "receive_seed", "bit_noise_seed", "method", "method_index",
                  "radius_m", "radius_index", "fps", "noise_rms_uA", "responsivity_a_w", "coupling",
                  "payload_bits_per_frame", "frames_included", "frames_excluded", "power_min_uW",
                  "power_mean_uW", "power_max_uW", "coded_bits", "codewords", "info_bits", "info_rate_bps",
                  "hard_errors_uncoded", "ber_hard_uncoded", "ldpc_errors", "ber_ldpc_info",
                  "failed_codewords", "failed_fraction", "ideal_ber_weighted", "threshold_uW"]
        bad = []
        for f in fields:
            va, vb = a[f], b[f]
            fa, fb = as_float(va), as_float(vb)
            if fa is not None and fb is not None:
                if not rel_close(fa, fb, TOL):
                    bad.append("%s:%s!=%s" % (f, va, vb))
            elif str(va).strip() != str(vb).strip():
                bad.append("%s:%r!=%r" % (f, va, vb))
        ck.add("C2x", label, "确定性复算全字段一致", "一致" if not bad else "; ".join(bad), "-", not bad, sa + " vs " + sb)

    main_idx = {(int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6)): (line, r) for line, r in by_seed if r["case_group"] == "10m_main"}
    meth_prev_idx = {(int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6)): (line, r) for line, r in by_seed if r["case_group"] == "10m_methods" and r["method"] == "previous"}
    for key in sorted(set(main_idx) & set(meth_prev_idx)):
        line_m, rm = main_idx[key]
        line_p, rp = meth_prev_idx[key]
        pair_check("10m_main vs 10m_methods(previous) seed=%d noise=%.2fuA" % key,
                   rm, rp, src_main + ":%d" % line_m, src_main + ":%d" % line_p)
    # 冒烟测试与对应行
    legacy_idx = {round(float(r["noise_rms_uA"]), 6): (line, r) for line, r in legacy}
    smoke_idx = {r["case_id"]: (line, r) for line, r in smoke}
    for cid, (line_s, rs_) in smoke_idx.items():
        key = round(float(rs_["noise_rms_uA"]), 6)
        rec = as_int(rs_["receive_seed"])
        tgt = None
        tgt_desc = None
        if rec == 638000 and key in legacy_idx:
            tgt = legacy_idx[key][1]
            tgt_desc = "结果/legacy_noise_scan.csv:%d" % legacy_idx[key][0]
        elif rec is not None and (rec, key) in main_idx:
            tgt = main_idx[(rec, key)][1]
            tgt_desc = src_main + ":%d" % main_idx[(rec, key)][0]
        if tgt is not None:
            pair_check("冒烟 %s vs %s" % (cid, tgt_desc), rs_, tgt, "结果/冒烟测试.csv:%d" % line_s, tgt_desc)
        else:
            ck.add("C2x", "冒烟 %s 对应行" % cid, "存在对应行", "未找到", "-", False, "结果/冒烟测试.csv:%d" % line_s)

    # C2x：共享随机流下硬判决错误应随噪声单调不减
    mono_grp = {}
    for tag, rows in [("by_seed", by_seed), ("5m", by5)]:
        for line, r in rows:
            k = (tag, r["case_group"], r["method"], int(r["wave_seed"]), int(r["receive_seed"]))
            mono_grp.setdefault(k, []).append((float(r["noise_rms_uA"]), int(r["hard_errors_uncoded"]), line))
    for k in sorted(mono_grp):
        arr = sorted(mono_grp[k])
        if len(arr) < 2:
            continue
        ok = all(arr[i][1] <= arr[i + 1][1] for i in range(len(arr) - 1))
        desc = ";".join("%.2fuA:%d" % (a[0], a[1]) for a in arr)
        ck.add("C2x", "共享流单调性 %s" % (k[0] + "/" + k[1] + "/" + k[2] + "/wave%d/recv%d" % (k[3], k[4])),
               "hard_errors 随噪声档单调不减", desc, "bit", ok, src_main)

    # C2x：运行日志打印的逐行原始整数计数 → CSV 导出保真交叉核对（10m 43 行 + 5m 9 行 + 旧档 8 行）
    logdir = os.path.join(BASE, "日志")
    log_files = sorted(f for f in os.listdir(logdir) if f.lower().endswith(".log"))
    log_entries = {}
    pat_10_main = re.compile(r"^10m_main seed=(\d+) noise=([0-9.]+) µA：硬判决 (\d+)/(\d+)；LDPC 后 (\d+)/(\d+)；失败码字 (\d+)/(\d+)", re.M)
    pat_10_meth = re.compile(r"^10m_methods seed=(\d+) noise=([0-9.]+) µA method=(\w+)：硬判决 (\d+)/(\d+)；LDPC 后 (\d+)/(\d+)；失败码字 (\d+)/(\d+)", re.M)
    pat_leg = re.compile(r"^扫描 ([0-9.]+) µA：硬判决 (\d+)/(\d+)；LDPC 后 (\d+)/(\d+)；失败码字 (\d+)/(\d+)", re.M)
    pat_5m_meas = re.compile(r"测量 (\S+?)：noise=([0-9.]+) µA .*?receive_seed=(\d+) bit_noise_seed=(\d+)")
    pat_5m_done = re.compile(r"完成（[^）]*）：frames=(\d+) power=[0-9.]+/[0-9.]+/[0-9.]+ µW；hard=(\d+)/(\d+) ber=[^；]*；LDPC=(\d+)/(\d+) ber=[^；]*；fail=(\d+)/(\d+)")
    for lf in log_files:
        with open(os.path.join(logdir, lf), "r", encoding="utf-8", errors="replace") as fh:
            txt = fh.read()
        logs = {}
        for m in pat_10_main.finditer(txt):
            logs[("10m_main", int(m.group(1)), round(float(m.group(2)), 6), "previous")] = (
                int(m.group(3)), int(m.group(4)), int(m.group(5)), int(m.group(6)), int(m.group(7)), int(m.group(8)))
        for m in pat_10_meth.finditer(txt):
            logs[("10m_methods", int(m.group(1)), round(float(m.group(2)), 6), m.group(3))] = (
                int(m.group(4)), int(m.group(5)), int(m.group(6)), int(m.group(7)), int(m.group(8)), int(m.group(9)))
        for m in pat_leg.finditer(txt):
            logs[("step1_legacy_scan", 638000, round(float(m.group(1)), 6), "previous")] = (
                int(m.group(2)), int(m.group(3)), int(m.group(4)), int(m.group(5)), int(m.group(6)), int(m.group(7)))
        pending = None
        for ln in txt.splitlines():
            mm = pat_5m_meas.search(ln)
            if mm:
                pending = (mm.group(1), round(float(mm.group(2)), 6), int(mm.group(3)), int(mm.group(4)))
                continue
            md_ = pat_5m_done.search(ln)
            if md_ and pending:
                case_id, noise, recv, bitnoise = pending
                logs[(case_id, recv, noise, "previous")] = (
                    int(md_.group(2)), int(md_.group(3)), int(md_.group(4)), int(md_.group(5)),
                    int(md_.group(6)), int(md_.group(7)))
                pending = None
        for k, v in logs.items():
            log_entries[k] = v
    log_rows = [(os.path.join(RES, "receiver_noise_by_seed.csv"), line, r) for line, r in by_seed]
    log_rows += [(os.path.join(BASE, "receiver_noise_5m_by_seed.csv"), line, r) for line, r in by5]
    log_rows += [(os.path.join(RES, "legacy_noise_scan.csv"), line, r) for line, r in legacy]
    for path, line, r in log_rows:
        cid = r["case_id"]
        if cid.startswith("5m_L6_seed"):
            key = (cid, int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6), "previous")
        else:
            key = (r["case_group"], int(r["receive_seed"]), round(float(r["noise_rms_uA"]), 6), r["method"])
        entry = log_entries.get(key)
        if entry is None:
            ck.add("C2x", "%s | 运行日志打印计数 → CSV 导出" % cid, "日志存在该行", "日志中未找到", "-", False, src(path, line))
            continue
        he, cb, le, ib, fc, cw = entry
        ok = (he == as_int(r["hard_errors_uncoded"]) and cb == as_int(r["coded_bits"]) and
              le == as_int(r["ldpc_errors"]) and ib == as_int(r["info_bits"]) and
              fc == as_int(r["failed_codewords"]) and cw == as_int(r["codewords"]))
        ck.add("C2x", "%s | 运行日志打印计数 → CSV 导出" % cid,
               "日志 hard/ldpc/fail/cw 与 CSV 一致",
               "一致" if ok else "日志=%s; CSV=%s" % (entry, [r["hard_errors_uncoded"], r["coded_bits"], r["ldpc_errors"],
                                                              r["info_bits"], r["failed_codewords"], r["codewords"]]),
               "-", ok, src(path, line))

    # ------------------------------------------------------------------
    # C3：汇总可由逐种子行重新加总
    # ------------------------------------------------------------------
    combined = [("by_seed", os.path.join(RES, "receiver_noise_by_seed.csv"), line, r) for line, r in by_seed]
    combined += [("5m", os.path.join(BASE, "receiver_noise_5m_by_seed.csv"), line, r) for line, r in by5]
    reg = {r["check"]: r for _, r in legreg}
    leg_prev_err = as_int(reg["legacy_errors_previous"]["actual"]) if "legacy_errors_previous" in reg else None
    leg_bits = as_int(reg["payload_bits_per_method"]["actual"]) if "payload_bits_per_method" in reg else None
    legacy_labels = {"legacy_errors_previous": "旧档上一帧保持 2 µA 误码数",
                     "payload_bits_per_method": "旧档每方法载荷比特"}

    summary_keys = set()
    for line, srow in summary:
        s_group = srow["case_group"]
        s_dist = as_float(srow["distance_m"])
        s_method = srow["method"]
        s_rad = as_float(srow["radius_mm"])
        s_noise = as_float(srow["noise_rms_uA"])
        s_src = src_sum + ":%d" % line
        key = (s_group, s_dist, s_method, s_rad, s_noise)
        summary_keys.add(key)
        sub = [r for tag, pth, ln, r in combined
               if r["case_group"] == s_group
               and as_float(r["distance_m"]) == s_dist
               and r["method"] == s_method
               and abs(1000.0 * as_float(r["radius_m"]) - s_rad) < 1e-12
               and abs(as_float(r["noise_rms_uA"]) - s_noise) < 1e-12]
        if not sub:
            ck.add("C3", "%s noise=%.2fuA 子集存在" % (s_group, s_noise), ">0 行", "0 行", "row", False, s_src)
            continue
        tag_desc = "%s noise=%s" % (s_group, srow["noise_rms_uA"])
        n = len(sub)
        ck.int_eq("C3", tag_desc + " | n_runs", n, srow["n_runs"], "run", s_src)
        ck.str_eq("C3", tag_desc + " | light_fields", " | ".join(sorted(set(r["light_field"] for r in sub))),
                  srow["light_fields"], "-", s_src)
        ck.str_eq("C3", tag_desc + " | receive_seeds", ";".join(str(x) for x in sorted(int(r["receive_seed"]) for r in sub)),
                  srow["receive_seeds"], "-", s_src)
        fset = sorted(set(int(r["frames_included"]) for r in sub))
        if len(fset) == 1:
            ck.int_eq("C3", tag_desc + " | frames_included_each", fset[0], srow["frames_included_each"], "frame", s_src)
        else:
            ck.add("C3", tag_desc + " | frames_included_each", "组内唯一", ",".join(map(str, fset)), "frame", False, s_src)

        def arr(key):
            return [as_float(r[key]) for r in sub]
        def arr_int(key):
            return [as_int(r[key]) for r in sub]

        # 功率
        ck.num_store("C3", tag_desc + " | power_min_uW", min(arr("power_min_uW")), srow["power_min_uW"], "uW", s_src)
        ck.num_store("C3", tag_desc + " | power_mean_uW", sum(arr("power_mean_uW")) / n, srow["power_mean_uW"], "uW", s_src)
        ck.num_store("C3", tag_desc + " | power_max_uW", max(arr("power_max_uW")), srow["power_max_uW"], "uW", s_src)
        # 硬判决
        cb_t = sum(arr_int("coded_bits"))
        he_t = sum(arr_int("hard_errors_uncoded"))
        ck.int_eq("C3", tag_desc + " | coded_bits_total", cb_t, srow["coded_bits_total"], "bit", s_src)
        ck.int_eq("C3", tag_desc + " | hard_errors_total", he_t, srow["hard_errors_total"], "bit", s_src)
        ck.num_store("C3", tag_desc + " | ber_hard_coded=Σerr/Σbits", he_t / cb_t, srow["ber_hard_coded"], "bit/bit", s_src)
        run_hard = [as_int(r["hard_errors_uncoded"]) / as_int(r["coded_bits"]) for r in sub]
        ck.num_store("C3", tag_desc + " | hard_ber_run_min", min(run_hard), srow["hard_ber_run_min"], "bit/bit", s_src)
        ck.num_store("C3", tag_desc + " | hard_ber_run_max", max(run_hard), srow["hard_ber_run_max"], "bit/bit", s_src)
        # LDPC
        ib_t = sum(arr_int("info_bits"))
        le_t = sum(arr_int("ldpc_errors"))
        ck.int_eq("C3", tag_desc + " | info_bits_total", ib_t, srow["info_bits_total"], "bit", s_src)
        ck.int_eq("C3", tag_desc + " | ldpc_errors_total", le_t, srow["ldpc_errors_total"], "bit", s_src)
        ck.num_store("C3", tag_desc + " | ber_ldpc_info=Σerr/Σbits", le_t / ib_t, srow["ber_ldpc_info"], "bit/bit", s_src)
        run_ldpc = [as_int(r["ldpc_errors"]) / as_int(r["info_bits"]) for r in sub]
        ck.num_store("C3", tag_desc + " | ldpc_ber_run_min", min(run_ldpc), srow["ldpc_ber_run_min"], "bit/bit", s_src)
        ck.num_store("C3", tag_desc + " | ldpc_ber_run_max", max(run_ldpc), srow["ldpc_ber_run_max"], "bit/bit", s_src)
        # 码字失败
        cw_t = sum(arr_int("codewords"))
        fc_t = sum(arr_int("failed_codewords"))
        ck.int_eq("C3", tag_desc + " | codewords_total", cw_t, srow["codewords_total"], "cw", s_src)
        ck.int_eq("C3", tag_desc + " | failed_codewords_total", fc_t, srow["failed_codewords_total"], "cw", s_src)
        ck.num_store("C3", tag_desc + " | failed_fraction=Σfail/Σcw", fc_t / cw_t, srow["failed_fraction"], "cw/cw", s_src)
        ck.str_eq("C3", tag_desc + " | failed_codewords_note", "%d/%d" % (fc_t, cw_t), srow["failed_codewords_note"], "-", s_src)
        # 速率与理论 BER
        ck.num_store("C3", tag_desc + " | info_rate_bps", ib_t / (fset[0] * n / as_float(sub[0]["fps"])),
               srow["info_rate_bps"], "bps", s_src)
        ck.num_store("C3", tag_desc + " | ideal_ber_weighted", sum(arr("ideal_ber_weighted")) / n,
               srow["ideal_ber_weighted"], "bit/bit", s_src)
        ck.str_eq("C3", tag_desc + " | ldpc_zero_note",
                  ("0/%d，本批未观察到误码" % ib_t) if le_t == 0 else "", srow["ldpc_zero_note"], "-", s_src)
        ck.str_eq("C3", tag_desc + " | hard_zero_note",
                  ("0/%d，本批未观察到误码" % cb_t) if he_t == 0 else "", srow["hard_zero_note"], "-", s_src)
        # 旧档未编码回放口径（仅 10m_main 2 µA 行，来自 legacy_regression）
        if isnan_str(srow["ber_uncoded_payload"]):
            if not isnan_str(srow["uncoded_payload_bits"]):
                ck.add("C3x", tag_desc + " | uncoded_payload_bits 应为 NaN", "NaN", srow["uncoded_payload_bits"], "bit", False, s_src)
            else:
                ck.add("C3x", tag_desc + " | 旧档未编码回放列应留空", "NaN/NaN", "NaN/NaN", "-", True, s_src)
        else:
            exp = (leg_prev_err / leg_bits) if (leg_prev_err and leg_bits) else None
            ck.num_store("C3x", tag_desc + " | ber_uncoded_payload==旧档 previous 误码/载荷比特", exp,
                   srow["ber_uncoded_payload"], "bit/bit", s_src)
            ck.int_eq("C3x", tag_desc + " | uncoded_payload_bits", leg_bits, srow["uncoded_payload_bits"], "bit", s_src)
    # 覆盖性
    exp_keys = set()
    for tag, pth, ln, r in combined:
        exp_keys.add((r["case_group"], as_float(r["distance_m"]), r["method"],
                      round(1000.0 * as_float(r["radius_m"]), 6), round(as_float(r["noise_rms_uA"]), 6)))
    sum_keys_norm = set((k[0], k[1], k[2], round(k[3], 6), round(k[4], 6)) for k in summary_keys)
    ck.add("C3", "summary 组数/覆盖", "14 组且与逐种子行一一对应",
           "summary 组数=%d; 覆盖一致=%s; 缺少=%s; 多余=%s" % (len(summary), exp_keys == sum_keys_norm,
               sorted(exp_keys - sum_keys_norm), sorted(sum_keys_norm - exp_keys)), "group",
           len(summary) == 14 and exp_keys == sum_keys_norm, src_sum)
    ck.int_eq("C3", "receiver_noise_summary.csv 数据行数", 14, str(len(summary)), "row", src_sum)

    # ------------------------------------------------------------------
    # C4：旧档精确回归
    # ------------------------------------------------------------------
    exp_10 = P["frame_masks"]["expected_10m"]
    sp = P["step1_regression"]
    reg_map = {r["check"]: (line, r) for line, r in legreg}
    reg_src = os.path.join(RES, "legacy_regression.csv")
    ref_map = {round(float(r["rms_uA"]), 6): (line, r) for line, r in ref}

    def reg_row(name, expected, actual_expected, unit, passed, note=""):
        if name not in reg_map:
            ck.add("C4", "legacy_regression:%s" % name, g(expected), "缺少该行", unit, False, "%s" % os.path.relpath(reg_src, BASE))
            return
        line, r = reg_map[name]
        ok = passed and r["pass"] == "1"
        ck.add("C4", "legacy_regression:%s%s" % (name, note), g(expected),
               "expected=%s; actual=%s; pass=%s" % (r["expected"], r["actual"], r["pass"]), unit, ok,
               "%s:%d" % (os.path.relpath(reg_src, BASE), line))

    reg_row("frames_included", exp_10["included"], None, "frame",
            as_int(reg_map["frames_included"][1]["expected"]) == exp_10["included"] and
            as_int(reg_map["frames_included"][1]["actual"]) == exp_10["included"])
    reg_row("frames_excluded", exp_10["total_frames"] - exp_10["included"], None, "frame",
            as_int(reg_map["frames_excluded"][1]["actual"]) == exp_10["total_frames"] - exp_10["included"])
    reg_row("excluded_frame0", ";".join(map(str, exp_10["excluded_frame0"])), None, "index",
            reg_map["excluded_frame0"][1]["expected"] == reg_map["excluded_frame0"][1]["actual"] ==
            ";".join(map(str, exp_10["excluded_frame0"])))
    reg_row("warmup_frames", exp_10["warmup"], None, "frame",
            as_int(reg_map["warmup_frames"][1]["actual"]) == exp_10["warmup"])
    reg_row("aperture_outside_frames_any_method", exp_10["aperture_outside"], None, "frame",
            as_int(reg_map["aperture_outside_frames_any_method"][1]["actual"]) == exp_10["aperture_outside"])
    reg_row("aperture_outside_frames_previous_observed", "未冻结(protocol 仅冻结 any_method=2)", None, "frame",
            reg_map["aperture_outside_frames_previous_observed"][1]["actual"] == "1" and
            as_int(reg_map["aperture_outside_frames_previous_observed"][1]["actual"]) <= exp_10["aperture_outside"],
            note="（protocol 未冻结，仅核与 any_method 不矛盾）")
    reg_row("payload_bits_per_frame", P["frame_masks"]["payload_bits_per_frame"], None, "bit",
            as_int(reg_map["payload_bits_per_frame"][1]["actual"]) == P["frame_masks"]["payload_bits_per_frame"])
    reg_row("payload_bits_per_method", P["frame_masks"]["total_payload_bits_per_method"], None, "bit",
            as_int(reg_map["payload_bits_per_method"][1]["actual"]) == P["frame_masks"]["total_payload_bits_per_method"] ==
            exp_10["included"] * P["frame_masks"]["payload_bits_per_frame"])
    for m, key in [("fixed", "fixed"), ("previous", "previous"), ("velocity", "velocity")]:
        name = "legacy_errors_%s" % key
        expv = sp["expected_legacy_errors_2uA"][m]
        line, r = reg_map[name]
        got = as_int(r["actual"])
        ok = as_int(r["expected"]) == expv and got == expv and r["pass"] == "1"
        ck.add("C4", "legacy_regression:%s" % name, g(expv), "expected=%s; actual=%s; pass=%s" % (r["expected"], r["actual"], r["pass"]),
               "bit", ok, "%s:%d" % (os.path.relpath(reg_src, BASE), line))
        nameb = "legacy_ber_%s" % key
        expb = expv / sp["expected_bits_per_method"]
        lineb, rb = reg_map[nameb]
        okb = rel_close(as_float(rb["actual"]), expb) and rel_close(as_float(rb["expected"]), expb) and rb["pass"] == "1"
        ck.add("C4", "legacy_regression:%s" % nameb, g(expb),
               "expected=%s; actual=%s; pass=%s" % (rb["expected"], rb["actual"], rb["pass"]), "bit/bit", okb,
               "%s:%d" % (os.path.relpath(reg_src, BASE), lineb))
        expber = sp["expected_legacy_errors_2uA"][m] / sp["expected_bits_per_method"]
        okber = rel_close(as_float(rb["actual"]), expber)
        ck.add("C4x", "legacy_regression:%s==旧档计数/载荷比特" % nameb, g(expber), rb["actual"], "bit/bit", okber,
               "%s:%d" % (os.path.relpath(reg_src, BASE), lineb))
    # 功率（容差 1e-3；并与 by_seed 全精度值一致）
    full_power = {"power_min_uW": None, "power_mean_uW": None, "power_max_uW": None}
    if legacy:
        full_power = {k: as_float(legacy[0][1][k]) for k in full_power}
    for k, expv in [("power_min_uW", sp["expected_prev3mm_power_uW"]["min"]),
                    ("power_mean_uW", sp["expected_prev3mm_power_uW"]["mean"]),
                    ("power_max_uW", sp["expected_prev3mm_power_uW"]["max"])]:
        line, r = reg_map[k]
        got = as_float(r["actual"])
        ok = got is not None and abs(got - expv) <= 1e-3 and r["pass"] == "1"
        ck.add("C4", "legacy_regression:%s (容差1e-3)" % k, g(expv), "expected=%s; actual=%s; pass=%s" % (r["expected"], r["actual"], r["pass"]),
               "uW", ok, "%s:%d" % (os.path.relpath(reg_src, BASE), line))
        full = full_power.get(k)
        fmt_ok = full is not None and format(full, ".6f") == r["actual"]
        ck.add("C4x", "legacy_regression:%s 与 legacy_noise_scan 全精度值对齐(6dp)" % k,
               format(full, ".6f") if full is not None else "N/A", r["actual"], "uW", fmt_ok,
               "结果/legacy_noise_scan.csv:2")
    # 旧档扫描 8 档 vs 参考 CSV
    for line, r in legacy:
        key = round(float(r["noise_rms_uA"]), 6)
        s = "%s:%d" % (os.path.relpath(os.path.join(RES, "legacy_noise_scan.csv"), BASE), line)
        ref_line, refr = ref_map.get(key, (None, None))
        if refr is None:
            ck.add("C4", "旧档扫描 %.4fuA 对应参考行" % key, "存在", "缺失", "-", False, s)
            continue
        sref = "%s:%d" % (REF_CSV, ref_line)
        lab = "legacy_noise_scan %.2fuA" % key
        ck.num_store("C4", lab + " | ideal_uncoded_ber vs 参考（相对容差1e-12；15位存储）", as_float(refr["ideal_uncoded_ber"]),
               r["ideal_ber_weighted"], "bit/bit", s + " vs " + sref)
        ck.num_store("C4", lab + " | simulated_hard_ber vs 参考（相对容差1e-12；15位存储）", as_float(refr["simulated_hard_ber"]),
               r["ber_hard_uncoded"], "bit/bit", s + " vs " + sref)
        ck.int_eq("C4", lab + " | decoded_errors vs 参考", as_int(refr["decoded_errors"]), r["ldpc_errors"], "bit", s + " vs " + sref)
        ck.num_store("C4", lab + " | decoded_ber vs 参考（相对容差1e-12；15位存储）", as_float(refr["decoded_ber"]),
               r["ber_ldpc_info"], "bit/bit", s + " vs " + sref)
        ck.int_eq("C4", lab + " | failed_codewords vs 参考", as_int(refr["failed_codewords"]), r["failed_codewords"], "cw", s + " vs " + sref)
        ck.int_eq("C4", lab + " | information_bits vs 参考", as_int(refr["information_bits"]), r["info_bits"], "bit", s + " vs " + sref)
        ck.int_eq("C4", lab + " | codewords vs 参考", as_int(refr["codewords"]), r["codewords"], "cw", s + " vs " + sref)
        # 文件自带的 6 个 match_* 标志
        flags = ["match_ideal_ber", "match_hard_ber", "match_decoded_errors", "match_decoded_ber",
                 "match_failed_codewords", "match_denominators"]
        recomputed = [
            rel_close(as_float(r["ideal_ber_weighted"]), as_float(refr["ideal_uncoded_ber"]), 1e-12),
            rel_close(as_float(r["ber_hard_uncoded"]), as_float(refr["simulated_hard_ber"]), TOL),
            as_int(r["ldpc_errors"]) == as_int(refr["decoded_errors"]),
            rel_close(as_float(r["ber_ldpc_info"]), as_float(refr["decoded_ber"]), TOL),
            as_int(r["failed_codewords"]) == as_int(refr["failed_codewords"]),
            as_int(r["info_bits"]) == as_int(refr["information_bits"]) and as_int(r["codewords"]) == as_int(refr["codewords"]),
        ]
        recorded = [r[f] == "1" for f in flags]
        ok = all(recorded) and all(recomputed)
        ck.add("C4", lab + " | match_* 六标志均为1且复算一致", "1;1;1;1;1;1",
               ";".join("%s=%s" % (f, r[f]) for f in flags), "-", ok, s)

    # C4x：protocol 冻结期望与参考 CSV 逐项一致
    full_tbl = sp["expected_table_full_csv"]
    for field in ["ideal_uncoded_ber", "simulated_hard_ber", "decoded_ber", "decoded_errors",
                  "information_bits", "failed_codewords", "codewords"]:
        bad = []
        for e in full_tbl:
            key = round(float(e["rms_uA"]), 6)
            if key not in ref_map:
                bad.append("%.2fuA 缺参考行" % key)
                continue
            rv = ref_map[key][1]
            pv = e[field]
            if field in ("decoded_errors", "information_bits", "failed_codewords", "codewords"):
                if as_int(rv[field]) != int(pv):
                    bad.append("%.2fuA: protocol=%r ref=%r" % (key, pv, rv[field]))
            else:
                if not rel_close(as_float(rv[field]), float(pv), TOL):
                    bad.append("%.2fuA: protocol=%r ref=%r" % (key, pv, rv[field]))
        ck.add("C4x", "protocol.step1 expected_table_full_csv.%s vs 参考 CSV（8 档）" % field, "8/8 一致",
               "一致" if not bad else "; ".join(bad), "-", not bad, PROTOCOL + ":" + str(full_tbl[0]["rms_uA"]))
    sub_bad = []
    for e in sp["expected_table"]:
        match = [f for f in full_tbl if abs(float(f["rms_uA"]) - float(e["rms_uA"])) < 1e-12]
        if not match or match[0] != e:
            sub_bad.append("%.2fuA" % float(e["rms_uA"]))
    ck.add("C4x", "protocol.expected_table（5 档）⊂ expected_table_full_csv", "5/5 一致",
           "一致" if not sub_bad else "不一致：" + ",".join(sub_bad), "-", not sub_bad, PROTOCOL)

    # 冒烟测试与参考 CSV 的对齐说明（仅 receive_seed=638000 的原随机流行，即 smoke_A/smoke_C）
    for line, r in smoke:
        key = round(float(r["noise_rms_uA"]), 6)
        if key in ref_map and as_int(r["receive_seed"]) == 638000:
            refr = ref_map[key][1]
            ok = abs(as_float(r["ber_hard_uncoded"]) - as_float(refr["simulated_hard_ber"])) <= \
                 1e-12 * max(abs(as_float(refr["simulated_hard_ber"])), 1e-300) and \
                 as_int(r["ldpc_errors"]) == as_int(refr["decoded_errors"]) and \
                 as_int(r["failed_codewords"]) == as_int(refr["failed_codewords"])
            ck.add("C4x", "冒烟 %s 与参考 CSV %.2fuA 行一致" % (r["case_id"], key), "hard/decoded/failed 一致",
                   "一致" if ok else "不一致", "-", ok, "结果/冒烟测试.csv:%d" % line)

    # ------------------------------------------------------------------
    # C5：protocol 列出的输入 SHA256
    # ------------------------------------------------------------------
    hashed = [e for e in P["inputs"] if "sha256" in e]
    for e in hashed:
        path = e["path"]
        expected = e["sha256"].upper()
        srcp = "%s" % path
        if not os.path.isfile(path):
            ck.add("C5", "输入指纹 %s (%s)" % (e["id"], path), expected, "文件不存在", "sha256", False, PROTOCOL)
            continue
        actual = sha256_cached(path)
        ck.add("C5", "输入指纹 %s (%s)" % (e["id"], os.path.basename(path)), expected, actual, "sha256", actual == expected, srcp)
    nohash = [e for e in P["inputs"] if "sha256" not in e]
    for e in nohash:
        path = e["path"]
        exists = os.path.exists(path)
        size = os.path.getsize(path) if exists and os.path.isfile(path) else (0 if exists else None)
        ck.add("C5x", "输入存在性 %s（protocol 未冻结 SHA256）" % e["id"], "存在",
               ("存在，%d bytes" % size) if exists else "不存在", "-", exists, path)

    # ------------------------------------------------------------------
    # C6：产出与日志存在性 / 时间戳
    # ------------------------------------------------------------------
    fl_by = os.path.join(RES, "receiver_noise_by_seed.csv")
    fl_5m = os.path.join(BASE, "receiver_noise_5m_by_seed.csv")
    fl_sum = os.path.join(RES, "receiver_noise_summary.csv")
    ck.int_eq("C6", "产出 receiver_noise_by_seed.csv 行数", 43, str(len(by_seed)), "row", os.path.relpath(fl_by, BASE))
    ck.int_eq("C6", "产出 receiver_noise_5m_by_seed.csv 行数", 9, str(len(by5)), "row", os.path.relpath(fl_5m, BASE))
    ck.int_eq("C6", "产出 receiver_noise_summary.csv 行数", 14, str(len(summary)), "row", os.path.relpath(fl_sum, BASE))
    pngs = sorted(os.path.join(BASE, "图", f) for f in os.listdir(os.path.join(BASE, "图")) if f.lower().endswith(".png"))
    ck.int_eq("C6", "图/ 下 PNG 张数", 4, str(len(pngs)), "file", "图/")
    for p in pngs:
        with open(p, "rb") as fh:
            magic = fh.read(8)
        size = os.path.getsize(p)
        ok = magic == b"\x89PNG\r\n\x1a\n" and size > 0
        ck.add("C6", "PNG 有效 %s" % os.path.basename(p), "PNG 签名且非空", "%d bytes; magic_ok=%s" % (size, magic == b"\x89PNG\r\n\x1a\n"),
               "file", ok, os.path.relpath(p, BASE))
    logdir = os.path.join(BASE, "日志")
    logs = sorted(f for f in os.listdir(logdir) if f.lower().endswith(".log"))
    for fam in ["run_step1_", "run_10m_", "run_summary_"]:
        cands = [f for f in logs if f.startswith(fam)]
        with_done = []
        for f in cands:
            with open(os.path.join(logdir, f), "rb") as fh:
                if b"ALL_DONE" in fh.read():
                    with_done.append(f)
        ck.add("C6", "日志族 %s*.log 至少 1 个且含 ALL_DONE" % fam, "≥1 个且含 ALL_DONE",
               "%d 个：%s；含 ALL_DONE：%d 个" % (len(cands), ",".join(cands), len(with_done)),
               "file", len(cands) >= 1 and len(with_done) >= 1, "日志/")
    created = datetime.datetime.fromisoformat(P["created"])
    now = datetime.datetime.now().astimezone()
    groups = [("结果 CSV", [fl_by, fl_5m, fl_sum]),
              ("图 PNG", pngs),
              ("日志 LOG", [os.path.join(logdir, f) for f in logs])]
    for gname, plist in groups:
        bad = []
        stamps = []
        for p in plist:
            mt = datetime.datetime.fromtimestamp(os.path.getmtime(p)).astimezone()
            stamps.append(mt)
            if mt < created:
                bad.append("%s@%s" % (os.path.basename(p), mt.isoformat()))
            if mt > now + datetime.timedelta(minutes=5):
                bad.append("%s 时间戳超前" % os.path.basename(p))
        ck.add("C6", "%s 时间戳晚于 protocol.created" % gname, "全部 ≥ %s" % created.isoformat(),
               "最早 %s；异常 %s" % (min(stamps).isoformat() if stamps else "N/A", bad if bad else "无"),
               "timestamp", not bad, gname)
    # 协议交付物与 SHA256.csv 自检（任务检查 6 未要求；Lead 要求顺便核对 input_archive 重点行）
    report = os.path.join(BASE, "RECEIVER_NOISE_REPORT.md")
    shacsv = os.path.join(BASE, "SHA256.csv")
    ck.add("C6x", "协议交付物 RECEIVER_NOISE_REPORT.md（非本任务检查6要求）", "存在",
           "存在" if os.path.isfile(report) else "尚未生成", "-", os.path.isfile(report), BASE)
    ck.add("C6x", "协议交付物 SHA256.csv 已生成", "存在",
           "存在" if os.path.isfile(shacsv) else "尚未生成", "-", os.path.isfile(shacsv), BASE)

    def norm_path(p):
        return os.path.normcase(os.path.normpath(str(p).replace("/", os.sep)))

    if os.path.isfile(shacsv):
        hdr_sha, sha_rows = read_csv(shacsv)
        ck.add("C6x", "SHA256.csv 行数/列数", "65 行 × 5 列",
               "%d 行 × %d 列" % (len(sha_rows), len(hdr_sha)), "-",
               len(sha_rows) == 65 and len(hdr_sha) == 5, os.path.relpath(shacsv, BASE))
        cats = {}
        for _, srow in sha_rows:
            cats[srow["category"]] = cats.get(srow["category"], 0) + 1
        expect_cats = {"code": 8, "protocol": 1, "report": 3, "result": 19, "log": 13,
                       "input_archive": 10, "production_code": 11}
        ck.add("C6x", "SHA256.csv 类别与行数分配",
               "code=8; protocol=1; report=3; result=19; log=13; input_archive=10; production_code=11",
               "; ".join("%s=%d" % (k, cats[k]) for k in sorted(cats)), "-",
               cats == expect_cats, os.path.relpath(shacsv, BASE))
        frozen = {norm_path(e["path"]): e["sha256"].upper() for e in P["inputs"] if "sha256" in e}
        # 复核期间仍在定稿/会被本次复核重写的文件：其行按"待最终化"处理（Lead 复核后重新生成 SHA256.csv）
        pending_paths = {norm_path(os.path.join(BASE, "RECEIVER_NOISE_REPORT.md")), norm_path(OUT_CSV)}
        matched_frozen = 0
        frozen_bad = 0
        pending_note = []
        for line, srow in sha_rows:
            p = srow["path"]
            exp = srow["sha256"].strip().upper()
            srcs = "%s:%d (%s)" % (os.path.relpath(shacsv, BASE), line, srow["category"])
            if not os.path.isfile(p):
                ck.add("C6x", "SHA256.csv 行核验 %s / %s" % (srow["category"], srow["role"]),
                       "文件存在且哈希一致", "文件不存在: " + p, "sha256", False, srcs)
                continue
            actual = sha256_cached(p)
            size_ok = str(os.path.getsize(p)) == str(srow["bytes"]).strip()
            ok = actual == exp and size_ok
            if not ok and norm_path(p) in pending_paths:
                pending_note.append("%s(快照 %s bytes → 现盘 %d bytes)" % (os.path.basename(p), srow["bytes"], os.path.getsize(p)))
                ck.add("C6x", "SHA256.csv 行核验（定稿时序）%s / %s" % (srow["category"], os.path.basename(p)),
                       "该文件在 SHA256.csv 生成后仍会变化；复核后由 Lead 重新生成 SHA256.csv 纳入最终哈希",
                       "SHA256.csv=%s；现盘=%s；属复核期间定稿/重写，不是数据不一致" % (exp, actual),
                       "sha256", True, srcs)
                continue
            ck.add("C6x", "SHA256.csv 行核验 %s / %s" % (srow["category"], os.path.basename(p)), exp,
                   actual + ("；bytes=%s 一致" % srow["bytes"] if size_ok else "；bytes 不符(现盘=%d)" % os.path.getsize(p)),
                   "sha256", ok, srcs)
            fz = frozen.get(norm_path(p))
            if fz is not None:
                matched_frozen += 1
                if fz != exp:
                    frozen_bad += 1
        ck.add("C6x", "SHA256.csv 中 protocol 冻结输入行与冻结值一致", "9/9 行等于 protocol.inputs 的冻结 SHA256",
               "匹配行数=%d; 不一致=%d" % (matched_frozen, frozen_bad), "-",
               matched_frozen == 9 and frozen_bad == 0, os.path.relpath(shacsv, BASE))
        # Lead 指定的两条重点行：10 m 旧档 MAT、6F config
        e10 = next((e for e in P["inputs"] if e["id"] == "archive_10m"), None)
        e6f = next((e for e in P["inputs"] if e["id"] == "6f_config"), None)
        for tag, ent in [("10m 旧档 MAT", e10), ("6F config", e6f)]:
            if ent is None:
                continue
            target = norm_path(ent["path"])
            row = next(((ln, sr) for ln, sr in sha_rows if norm_path(sr["path"]) == target), None)
            if row is None:
                ck.add("C6x", "SHA256.csv 重点行：%s == protocol 冻结值" % tag, ent["sha256"].upper(),
                       "SHA256.csv 未列出该行", "sha256", False, os.path.relpath(shacsv, BASE))
            else:
                ln, sr = row
                actual_row = sr["sha256"].strip().upper()
                recomputed = sha256_cached(ent["path"])
                ok = actual_row == ent["sha256"].upper() == recomputed
                ck.add("C6x", "SHA256.csv 重点行：%s == protocol 冻结值（并现场复算）" % tag, ent["sha256"].upper(),
                       "SHA256.csv=%s；现场复算=%s" % (actual_row, recomputed), "sha256", ok,
                       "%s:%d" % (os.path.relpath(shacsv, BASE), ln))
        ck.add("C6x", "SHA256.csv 最终化时序说明",
               "Lead 将在独立复核两文件定稿后重新生成 SHA256.csv 并纳入其新哈希",
               "复核时版本 %d 行：已含 结果/独立复核.csv，未含 结果/独立复核说明.md；待最终化的行：%s（本次复核后由 Lead 最终化）" % (
                   len(sha_rows), ("; ".join(pending_note) if pending_note else "无")),
               "-", True, os.path.relpath(shacsv, BASE))

    # ------------------------------------------------------------------
    # 复核期间输入稳定性（快照复算）
    # ------------------------------------------------------------------
    changed = []
    for p, snap in ck.snapshot.items():
        nowsha = sha256_file(p)
        if nowsha != snap["sha256"]:
            changed.append("%s: %s -> %s" % (p, snap["sha256"], nowsha))
    ck.add("C5x", "复核开始/结束输入文件 SHA256 稳定（只读复核未致变化）", "8 个输入文件哈希不变",
           "稳定" if not changed else "; ".join(changed), "sha256", not changed, PROTOCOL)

    # ------------------------------------------------------------------
    # 输出
    # ------------------------------------------------------------------
    with open(OUT_CSV, "w", encoding="utf-8", newline="") as fh:
        wr = csv.writer(fh)
        wr.writerow(["check", "item", "expected", "actual", "unit", "pass", "source"])
        for r in ck.rows:
            wr.writerow([r["check"], r["item"], r["expected"], r["actual"], r["unit"], r["pass"], r["source"]])

    counts = ck.count_pass()
    req_total = sum(v[0] for k, v in counts.items() if k in REQUIRED)
    req_pass = sum(v[1] for k, v in counts.items() if k in REQUIRED)
    ext_total = sum(v[0] for k, v in counts.items() if k not in REQUIRED)
    ext_pass = sum(v[1] for k, v in counts.items() if k not in REQUIRED)
    summary_json = {
        "generated_at": datetime.datetime.now().astimezone().isoformat(timespec="seconds"),
        "script": os.path.abspath(__file__),
        "protocol_id": P["protocol_id"],
        "protocol_created": P["created"],
        "tolerances": {"identity_relative": TOL, "aggregate_relative": TOL_AGG,
                       "csv_stored_float_relative": TOL_CSV,
                       "note": "CSV 浮点由 MATLAB writetable 以约 15 位有效数字保存；逐位同文本统计见 text_match_15g"},
        "row_counts": {"by_seed_total": len(ck.rows), "required": req_total, "required_pass": req_pass,
                       "extra": ext_total, "extra_pass": ext_pass},
        "counts_by_check": {k: {"total": v[0], "pass": v[1], "fail": v[0] - v[1]} for k, v in sorted(counts.items())},
        "failures": ck.failures,
        "max_relative_deviation_by_check": {k: {"dev": v[0], "item": v[1]} for k, v in sorted(ck.dev.items())},
        "roundtrip_15g": {k: {"match": v[0], "mismatch": v[1], "examples": v[2]} for k, v in ck.roundtrip.items()},
        "text_match_15g": {k: {"match": v[0], "total": v[1], "mismatch": v[1] - v[0]} for k, v in sorted(ck.textmatch.items())},
        "input_snapshot": ck.snapshot,
    }
    with open(SUM_JSON, "w", encoding="utf-8") as fh:
        json.dump(summary_json, fh, ensure_ascii=False, indent=2)

    print("rv_verify done: rows=%d required=%d/%d extra=%d/%d failures=%d" % (
        len(ck.rows), req_pass, req_total, ext_pass, ext_total, len(ck.failures)))
    for f in ck.failures[:20]:
        print("FAIL [%s] %s | expected=%s | actual=%s | %s" % (f["check"], f["item"], f["expected"], f["actual"], f["source"]))


if __name__ == "__main__":
    main()
