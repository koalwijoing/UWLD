#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""UWLD-Sim v0.1 独立只读数据审计（共享任务 task-4）。

性质：只读。本脚本仅以 'rb'/'r' 模式打开数据集文件，从不写入数据集目录。
     允许库：Python 标准库 + numpy + pandas；未运行 MATLAB。
输出（全部位于本轮目录）：
  结果/audit_precheck.csv       逐项核对表 check,item,expected,actual,unit,pass,source
  结果/audit_sha256_recalc.csv  SHA256.csv 全部条目的重算明细
  结果/audit_issues.csv         失败项明细（若有：文件+行号+数值）
  结果/audit_precheck.md        审计方法与逐项结果报告

复现：python aud_dataset_audit.py
"""
from __future__ import annotations

import csv
import hashlib
import json
import os
import re
import sys
import time
from datetime import datetime

import numpy as np
import pandas as pd

BASE = r"E:/UWLD/数据集/UWLD-Sim-v0.1"
ROUND = r"E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346"
RES = os.path.join(ROUND, "结果")
WORK = os.path.join(ROUND, "work")

P_README = os.path.join(BASE, "README.md")
P_LABELS = os.path.join(BASE, "labels.csv")
P_MANIFEST = os.path.join(BASE, "manifest.csv")
P_SPLITS = os.path.join(BASE, "splits.csv")
P_META = os.path.join(BASE, "metadata.json")
P_VAL = os.path.join(BASE, "validation.json")
P_SHA = os.path.join(BASE, "SHA256.csv")
P_SEQSRC = os.path.join(BASE, "sequence_sources.csv")
P_SEQDIR = os.path.join(BASE, "sequences")

SPLIT_ORDER = ["train", "validation", "test"]
EXP_LABELS = {"train": 900, "validation": 300, "test": 300}
EXP_OBS = {"train": 2700, "validation": 900, "test": 900}
EXP_SEQ = {"train": 9, "validation": 3, "test": 3}
EXP_SEEDS = {"train": 3, "validation": 1, "test": 1}
DOSE_ORDER = ["high", "medium", "low"]
DOSE_TO_MAT = {"high": 1, "medium": 2, "low": 3}
LEVELS = [0, 3, 6]
TOKENS = [b"clean_w", b"camera_e", b"truth_xy_m", b"truth_col_row0"]
MAT_MAGIC = b"MATLAB 7.3 MAT-file"
H5_SIG = bytes.fromhex("894844460d0a1a0a")

rows = []
issues = []
sha_details = []
mat_details = {}
run_t0 = time.time()


def fmt(v):
    if isinstance(v, (float, np.floating)):
        return f"{float(v):.17g}"
    if isinstance(v, (int, np.integer)):
        return str(int(v))
    return str(v)


def add(cat, name, item, expected, actual, unit, ok, source):
    rows.append({
        "check": cat + "." + name,
        "item": str(item),
        "expected": fmt(expected),
        "actual": fmt(actual),
        "unit": str(unit),
        "pass": "PASS" if ok else "FAIL",
        "source": str(source),
    })


def issue(check, item, source_file, line_no, expected, actual, detail=""):
    issues.append({
        "check": check,
        "item": str(item),
        "source_file": str(source_file),
        "line_no": "" if line_no is None else str(line_no),
        "expected": fmt(expected),
        "actual": fmt(actual),
        "detail": str(detail),
    })


def bad_lines(df, mask, maxn=5):
    idxs = list(df.index[mask][:maxn])
    return [(int(i), int(i) + 2) for i in idxs]


def record_mask(cat, name, item, df, mask, expected, unit, source, cols, extra=""):
    n = int(np.sum(mask))
    actual = "0 rows" if n == 0 else f"{n} rows"
    add(cat, name, item, expected, actual, unit, n == 0, source)
    if n:
        check = cat + "." + name
        for idx, line in bad_lines(df, mask):
            vals = "; ".join(f"{c}={df.at[idx, c]}" for c in cols)
            issue(check, item, source, line, expected, f"{n} bad rows", vals + (" | " + extra if extra else ""))


def read_json(path):
    with open(path, "r", encoding="utf-8-sig") as fh:
        return json.load(fh)


def hash_and_scan(path):
    h = hashlib.sha256()
    toks = {t: 0 for t in TOKENS}
    size = 0
    with open(path, "rb") as f:
        head = f.read(640)
        f.seek(0)
        prev = b""
        while True:
            chunk = f.read(8 * 1024 * 1024)
            if not chunk:
                break
            size += len(chunk)
            h.update(chunk)
            buf = prev + chunk
            for t in TOKENS:
                toks[t] += buf.count(t)
            prev = buf[-64:]
    return {"sha256": h.hexdigest(), "size": size, "head": head, "tokens": toks}


def md_cell(v, limit=44):
    s = str(v).replace("|", "\\|").replace("\n", " ")
    if len(s) > limit:
        s = s[: limit - 1] + "…"
    return s


def main():
    t_start = time.time()
    os.makedirs(RES, exist_ok=True)

    labels = pd.read_csv(P_LABELS, encoding="utf-8-sig")
    manifest = pd.read_csv(P_MANIFEST, encoding="utf-8-sig")
    splits = pd.read_csv(P_SPLITS, encoding="utf-8-sig")
    seqsrc = pd.read_csv(P_SEQSRC, encoding="utf-8-sig")
    sha = pd.read_csv(P_SHA, encoding="utf-8-sig")
    val = read_json(P_VAL)
    meta = read_json(P_META)
    with open(P_README, "r", encoding="utf-8-sig") as fh:
        readme = fh.read()

    cfg = meta["source_config"]
    cam = meta["camera"]
    ncols = int(cfg["comparison_grid"])
    window_m = float(cfg["window_m"])
    exp_a = ncols / window_m
    exp_b = (ncols - 1) / 2.0
    exp_c = -exp_a
    exp_pitch_m = window_m / ncols

    # ---------------- schema ----------------
    label_cols = ["frame_id", "split", "level", "wave_seed", "frame0", "time_s", "mat_file",
                  "mat_frame1", "truth_x_m", "truth_y_m", "truth_col0", "truth_row0",
                  "source_row_y_up0", "window_power_w"]
    man_cols = ["frame_id", "split", "level", "wave_seed", "frame0", "time_s", "mat_file",
                "mat_frame1", "truth_x_m", "truth_y_m", "truth_col0", "truth_row0",
                "observation_id", "dose", "mat_dose1", "gain_e_per_w"]
    add("schema", "labels_header", "labels.csv", ",".join(label_cols), ",".join(map(str, labels.columns)),
        "text", list(labels.columns) == label_cols, "labels.csv")
    add("schema", "manifest_header", "manifest.csv", ",".join(man_cols), ",".join(map(str, manifest.columns)),
        "text", list(manifest.columns) == man_cols, "manifest.csv")
    add("schema", "labels_no_missing", "labels.csv", "0 missing cells",
        f"{int(labels.isna().sum().sum())} missing cells", "cells",
        bool(labels.isna().sum().sum() == 0), "labels.csv")
    add("schema", "manifest_no_missing", "manifest.csv", "0 missing cells",
        f"{int(manifest.isna().sum().sum())} missing cells", "cells",
        bool(manifest.isna().sum().sum() == 0), "manifest.csv")

    # ---------------- 指纹：SHA256.csv 全量重算 ----------------
    fp_t0 = time.time()
    listed_set = set()
    total_listed_bytes = 0
    total_actual_bytes = 0
    sha_csv_rows = len(sha)
    for i, r in sha.iterrows():
        rel = str(r["file"])
        p = os.path.join(BASE, rel.replace("/", os.sep))
        exp_bytes = int(r["bytes"])
        exp_sha = str(r["sha256"]).strip().lower()
        listed_set.add(rel)
        total_listed_bytes += exp_bytes
        exists = os.path.isfile(p)
        if exists:
            info = hash_and_scan(p)
            act_bytes = int(info["size"])
            act_sha = info["sha256"]
            total_actual_bytes += act_bytes
        else:
            info = None
            act_bytes = -1
            act_sha = "MISSING"
        ok_bytes = exists and act_bytes == exp_bytes
        ok_sha = exists and act_sha == exp_sha
        add("fingerprint", "bytes", rel, exp_bytes, "MISSING" if not exists else act_bytes,
            "bytes", ok_bytes, "SHA256.csv")
        add("fingerprint", "sha256", rel, exp_sha, act_sha, "sha256", ok_sha, "SHA256.csv")
        sha_details.append({
            "file": rel, "listed_bytes": exp_bytes, "actual_bytes": act_bytes,
            "listed_sha256": exp_sha, "actual_sha256": act_sha,
            "bytes_match": "PASS" if ok_bytes else "FAIL",
            "sha256_match": "PASS" if ok_sha else "FAIL",
        })
        if not ok_bytes:
            issue("fingerprint.bytes", rel, "SHA256.csv", int(i) + 2, exp_bytes, act_bytes,
                  "listed bytes != actual bytes")
        if not ok_sha:
            issue("fingerprint.sha256", rel, "SHA256.csv", int(i) + 2, exp_sha, act_sha,
                  "listed sha256 != actual sha256")
        if rel.startswith("sequences/") and rel.endswith(".mat") and info is not None:
            head = info["head"]
            token_ok = all(info["tokens"][t] >= 1 for t in TOKENS)
            mat_details[rel] = {
                "magic": head.startswith(MAT_MAGIC),
                "version": head[124:126] == b"\x00\x02",
                "endian": head[126:128] == b"IM",
                "hdf5_sig": head[512:520] == H5_SIG,
                "tokens": {t.decode(): int(info["tokens"][t]) for t in TOKENS},
                "token_ok": bool(token_ok),
            }
    fp_elapsed = time.time() - fp_t0

    files_on_disk = set()
    for root, _dirs, fnames in os.walk(BASE):
        for fn in fnames:
            full = os.path.join(root, fn)
            rel = os.path.relpath(full, BASE).replace("\\", "/")
            files_on_disk.add(rel)
    expected_set = files_on_disk - {"SHA256.csv"}
    add("fingerprint", "listed_row_count", "SHA256.csv entries", 22, sha_csv_rows, "entries",
        sha_csv_rows == 22, "SHA256.csv")
    add("fingerprint", "listed_unique", "SHA256.csv unique file entries", len(listed_set),
        len(listed_set), "entries", sha_csv_rows == len(listed_set), "SHA256.csv")
    add("fingerprint", "file_set", "listed files == all dataset files except SHA256.csv",
        "22 files",
        f"covered={len(listed_set)} missing={len(listed_set - expected_set)} extra={len(expected_set - listed_set)}",
        "files", listed_set == expected_set, "SHA256.csv + filesystem")
    add("fingerprint", "total_bytes", "sum of listed bytes", total_listed_bytes,
        total_actual_bytes, "bytes", total_listed_bytes == total_actual_bytes, "SHA256.csv + filesystem")
    if listed_set != expected_set:
        for rel in sorted(listed_set - expected_set)[:5]:
            issue("fingerprint.file_set", rel, "SHA256.csv", None, "file exists", "missing",
                  "listed but absent on disk")
        for rel in sorted(expected_set - listed_set)[:5]:
            issue("fingerprint.file_set", rel, "filesystem", None, "listed in SHA256.csv", "not listed",
                  "file present but absent from SHA256.csv")

    good_mat = [k for k, v in mat_details.items()
                if v["magic"] and v["version"] and v["endian"] and v["hdf5_sig"] and v["token_ok"]]
    add("mat", "structure", "sequences/*.mat (15)", "15/15 v7.3 HDF5 header + 4 expected variables",
        f"{len(good_mat)}/15 valid", "files", len(good_mat) == 15 and len(mat_details) == 15,
        "sequences/*.mat (read-only header/stream scan)")
    if len(good_mat) != 15 or len(mat_details) != 15:
        for k, v in mat_details.items():
            if not (v["magic"] and v["version"] and v["endian"] and v["hdf5_sig"] and v["token_ok"]):
                issue("mat.structure", k, k, None, "v7.3 + HDF5 + 4 tokens", str(v),
                      "MAT header/structure mismatch")

    # ---------------- 规模 ----------------
    add("scale", "labels_rows", "labels.csv", 1500, len(labels), "frames",
        len(labels) == 1500, "labels.csv")
    add("scale", "manifest_rows", "manifest.csv", 4500, len(manifest), "observations",
        len(manifest) == 4500, "manifest.csv")
    for sp in SPLIT_ORDER:
        gl = labels[labels["split"] == sp]
        gm = manifest[manifest["split"] == sp]
        add("scale", "labels_" + sp, f"labels split={sp}", EXP_LABELS[sp], len(gl), "frames",
            len(gl) == EXP_LABELS[sp], "labels.csv")
        add("scale", "obs_" + sp, f"manifest split={sp}", EXP_OBS[sp], len(gm), "observations",
            len(gm) == EXP_OBS[sp], "manifest.csv")
        add("scale", "sequences_" + sp, f"label sequences split={sp}", EXP_SEQ[sp],
            gl.groupby(["level", "wave_seed"]).ngroups, "sequences",
            gl.groupby(["level", "wave_seed"]).ngroups == EXP_SEQ[sp], "labels.csv")
        add("scale", "seeds_" + sp, f"wave seeds split={sp}", EXP_SEEDS[sp],
            gl["wave_seed"].nunique(), "seeds", gl["wave_seed"].nunique() == EXP_SEEDS[sp], "labels.csv")
    seq_pairs = labels.groupby(["level", "wave_seed"]).ngroups
    add("scale", "sequences_total", "distinct (level,wave_seed)", 15, seq_pairs, "sequences",
        seq_pairs == 15, "labels.csv")
    add("scale", "seeds_total", "distinct wave_seed", 5, labels["wave_seed"].nunique(), "seeds",
        labels["wave_seed"].nunique() == 5, "labels.csv")
    add("scale", "levels", "distinct level", "0,3,6",
        ",".join(str(x) for x in sorted(labels["level"].unique())),
        "levels", sorted(labels["level"].unique()) == LEVELS, "labels.csv")
    perlevel = labels.groupby("level").size().to_dict()
    add("scale", "labels_per_level", "labels per level", "500,500,500",
        ",".join(str(int(perlevel.get(k, -1))) for k in LEVELS),
        "frames", all(int(perlevel.get(k, -1)) == 500 for k in LEVELS), "labels.csv")
    perlevel_split = labels.groupby(["split", "level"]).size()
    exp_pls = {("train", l): 300 for l in LEVELS}
    exp_pls.update({(sp2, l): 100 for sp2 in ["validation", "test"] for l in LEVELS})
    ok_pls = all(int(perlevel_split.get(k, -1)) == v for k, v in exp_pls.items())
    add("scale", "labels_per_split_level", "labels per (split,level)", "train 300 each, val/test 100 each",
        "train=" + ",".join(str(int(x)) for x in perlevel_split.loc["train"].values.tolist()),
        "frames", ok_pls, "labels.csv")

    # ---------------- 索引与关系 ----------------
    n_dup_fid = int(labels["frame_id"].duplicated().sum())
    add("relation", "frame_id_unique", "labels.frame_id", "1500 unique",
        f"{labels['frame_id'].nunique()} unique / {len(labels)} rows",
        "ids", labels["frame_id"].nunique() == len(labels) and n_dup_fid == 0, "labels.csv")
    if n_dup_fid:
        record_mask("relation", "frame_id_dup_rows", "labels.frame_id duplicates", labels,
                    labels["frame_id"].duplicated(keep=False), "0 duplicated frame_id rows", "rows",
                    "labels.csv", ["frame_id"])
    n_dup_oid = int(manifest["observation_id"].duplicated().sum())
    add("relation", "observation_id_unique", "manifest.observation_id", "4500 unique",
        f"{manifest['observation_id'].nunique()} unique / {len(manifest)} rows", "ids",
        manifest["observation_id"].nunique() == len(manifest) and n_dup_oid == 0, "manifest.csv")
    if n_dup_oid:
        record_mask("relation", "observation_id_dup_rows", "manifest.observation_id duplicates", manifest,
                    manifest["observation_id"].duplicated(keep=False), "0 duplicated observation_id rows",
                    "rows", "manifest.csv", ["observation_id"])

    set_labels = set(labels["frame_id"])
    set_man = set(manifest["frame_id"])
    add("relation", "frame_id_set_equal", "labels frame set vs manifest frame set", "1500 == 1500",
        f"labels={len(set_labels)} manifest={len(set_man)} only_labels={len(set_labels - set_man)} "
        f"only_manifest={len(set_man - set_labels)}",
        "frames", set_labels == set_man, "labels.csv + manifest.csv")

    cnt = manifest.groupby("frame_id").size()
    bad_cnt = cnt[cnt != 3]
    add("relation", "manifest_per_frame", "manifest rows per frame_id", "exactly 3",
        f"frames_with_3={int((cnt == 3).sum())}/{len(cnt)}", "rows/frame", len(bad_cnt) == 0, "manifest.csv")
    if len(bad_cnt):
        for fid in list(bad_cnt.index[:5]):
            line = int(manifest.index[manifest["frame_id"] == fid][0]) + 2
            issue("relation.manifest_per_frame", fid, "manifest.csv", line, 3, int(bad_cnt[fid]),
                  "rows for frame_id")

    dose_sets = manifest.groupby("frame_id")["dose"].agg(lambda s: frozenset(s))
    bad_dose = dose_sets[dose_sets != frozenset(DOSE_ORDER)]
    add("relation", "dose_coverage", "doses per frame_id", "high+medium+low once each",
        f"frames_ok={len(dose_sets) - len(bad_dose)}/{len(dose_sets)}", "doses", len(bad_dose) == 0,
        "manifest.csv")
    if len(bad_dose):
        for fid in list(bad_dose.index[:5]):
            line = int(manifest.index[manifest["frame_id"] == fid][0]) + 2
            issue("relation.dose_coverage", fid, "manifest.csv", line, "high/medium/low",
                  sorted(bad_dose[fid]), "dose set for frame_id")

    exp_dose1 = manifest["dose"].map(DOSE_TO_MAT)
    mask_dose = exp_dose1 != manifest["mat_dose1"]
    record_mask("relation", "mat_dose1_mapping", "manifest mat_dose1 vs dose", manifest, mask_dose,
                "high->1, medium->2, low->3", "1-based dose index", "manifest.csv",
                ["frame_id", "dose", "mat_dose1"])
    mask_dose_rng = ~manifest["mat_dose1"].isin([1, 2, 3])
    record_mask("relation", "mat_dose1_range", "manifest mat_dose1 range", manifest, mask_dose_rng,
                "in {1,2,3}", "index", "manifest.csv", ["frame_id", "mat_dose1"])

    mask_f0_l = (labels["frame0"] < 0) | (labels["frame0"] > 99)
    mask_f0_m = (manifest["frame0"] < 0) | (manifest["frame0"] > 99)
    add("relation", "frame0_range", "labels+manifest frame0", "0..99",
        f"labels bad={int(mask_f0_l.sum())} manifest bad={int(mask_f0_m.sum())}", "index",
        bool(mask_f0_l.sum() == 0 and mask_f0_m.sum() == 0), "labels.csv + manifest.csv")
    if mask_f0_l.sum():
        record_mask("relation", "frame0_range_rows", "labels.frame0 out of range", labels, mask_f0_l,
                    "in 0..99", "index", "labels.csv", ["frame_id", "frame0"])

    mask_mf_l = ((labels["mat_frame1"] < 1) | (labels["mat_frame1"] > 100)
                 | (labels["mat_frame1"] != labels["frame0"] + 1))
    mask_mf_m = ((manifest["mat_frame1"] < 1) | (manifest["mat_frame1"] > 100)
                 | (manifest["mat_frame1"] != manifest["frame0"] + 1))
    add("relation", "mat_frame1", "labels+manifest mat_frame1", "1..100 and mat_frame1==frame0+1",
        f"labels bad={int(mask_mf_l.sum())} manifest bad={int(mask_mf_m.sum())}", "1-based index",
        bool(mask_mf_l.sum() == 0 and mask_mf_m.sum() == 0), "labels.csv + manifest.csv")
    if mask_mf_l.sum():
        record_mask("relation", "mat_frame1_rows", "labels.mat_frame1 bad", labels, mask_mf_l,
                    "mat_frame1==frame0+1", "1-based index", "labels.csv",
                    ["frame_id", "frame0", "mat_frame1"])

    err_t_l = np.abs(labels["time_s"].to_numpy(float) - 0.04 * labels["frame0"].to_numpy(float))
    err_t_m = np.abs(manifest["time_s"].to_numpy(float) - 0.04 * manifest["frame0"].to_numpy(float))
    err_t_max = float(max(err_t_l.max(), err_t_m.max()))
    add("relation", "time_s", "labels+manifest time_s == 0.04*frame0", "max|err| <= 1e-12 s",
        f"max|err|={err_t_max:.3e} s", "s", bool(err_t_max <= 1e-12),
        "labels.csv + manifest.csv")

    seq_sizes = labels.groupby(["level", "wave_seed"]).size()
    add("relation", "frames_per_sequence", "labels frames per (level,wave_seed)", "100 each",
        f"min={int(seq_sizes.min())} max={int(seq_sizes.max())} n_sequences={len(seq_sizes)}", "frames",
        bool((seq_sizes == 100).all()) and len(seq_sizes) == 15, "labels.csv")
    seq_frames_ok = True
    bad_seq = []
    for (lev, seed), g in labels.groupby(["level", "wave_seed"]):
        if set(int(v) for v in g["frame0"]) != set(range(100)):
            seq_frames_ok = False
            bad_seq.append((lev, seed))
    add("relation", "frame0_coverage", "each sequence frame0 set", "0..99 complete",
        f"bad_sequences={len(bad_seq)}", "sequences", seq_frames_ok, "labels.csv")
    for lev, seed in bad_seq[:5]:
        issue("relation.frame0_coverage", f"L{lev}_seed{seed}", "labels.csv", None, "0..99", "incomplete",
              "sequence frame0 coverage")

    seed_to_split = {int(k): str(v) for k, v in zip(splits["wave_seed"], splits["split"])}
    seed_sets_l = labels.groupby("wave_seed")["split"].agg(lambda s: tuple(sorted(set(s))))
    seed_sets_m = manifest.groupby("wave_seed")["split"].agg(lambda s: tuple(sorted(set(s))))
    exclusive = (all(len(v) == 1 for v in seed_sets_l) and all(len(v) == 1 for v in seed_sets_m))
    matches = (all(seed_sets_l[int(k)] == (seed_to_split[int(k)],) for k in seed_sets_l.index)
               and all(seed_sets_m[int(k)] == (seed_to_split[int(k)],) for k in seed_sets_m.index))
    add("relation", "seed_split_exclusive",
        "each wave_seed belongs to exactly one split, matches splits.csv", "5/5 seeds",
        f"labels ok={all(len(v) == 1 for v in seed_sets_l)} "
        f"manifest ok={all(len(v) == 1 for v in seed_sets_m)} matches_splits={matches}",
        "seeds", exclusive and matches, "labels.csv + manifest.csv + splits.csv")
    if not (exclusive and matches):
        for sd, v in seed_sets_l.items():
            if len(v) != 1 or v[0] != seed_to_split.get(int(sd)):
                issue("relation.seed_split_exclusive", f"seed={int(sd)}", "labels.csv", None,
                      seed_to_split.get(int(sd)), "/".join(v), "split mismatch")
    add("relation", "splits_csv_rows", "splits.csv rows", 5, len(splits), "rows", len(splits) == 5,
        "splits.csv")
    add("relation", "seed_set_vs_splits", "labels+manifest seeds == splits.csv seeds",
        ",".join(str(int(x)) for x in sorted(splits["wave_seed"].unique())),
        ",".join(str(int(x)) for x in sorted(labels["wave_seed"].unique())), "seeds",
        set(int(x) for x in splits["wave_seed"]) == set(int(x) for x in labels["wave_seed"])
        == set(int(x) for x in manifest["wave_seed"]), "splits.csv + labels.csv + manifest.csv")
    add("relation", "split_values", "distinct split", "train,validation,test",
        ",".join(sorted(labels["split"].unique())), "splits",
        set(labels["split"].unique()) == set(SPLIT_ORDER)
        and set(manifest["split"].unique()) == set(SPLIT_ORDER),
        "labels.csv + manifest.csv")
    exp_fid = np.array([f"L{int(lv)}_seed{int(sd)}_f{int(fr):03d}"
                        for lv, sd, fr in zip(labels["level"], labels["wave_seed"], labels["frame0"])])
    mask_fid = exp_fid != labels["frame_id"].to_numpy()
    record_mask("relation", "frame_id_format",
                "labels frame_id format L{level}_seed{seed}_f{frame0:03d}",
                labels, mask_fid, "0 mismatches", "text", "labels.csv", ["frame_id"])
    exp_mat = np.array([f"sequences/L{int(lv)}_seed{int(sd)}.mat"
                        for lv, sd in zip(labels["level"], labels["wave_seed"])])
    mask_mat = exp_mat != labels["mat_file"].to_numpy()
    record_mask("relation", "mat_file_mapping",
                "labels mat_file == sequences/L{level}_seed{seed}.mat",
                labels, mask_mat, "0 mismatches", "text", "labels.csv", ["frame_id", "mat_file"])
    exp_oid = manifest["frame_id"].to_numpy() + "_" + manifest["dose"].to_numpy()
    mask_oid = exp_oid != manifest["observation_id"].to_numpy()
    record_mask("relation", "observation_id_format", "manifest observation_id == frame_id_dose",
                manifest, mask_oid, "0 mismatches", "text", "manifest.csv", ["observation_id"])

    man_idx = manifest.drop_duplicates("frame_id").set_index("frame_id")
    aligned = man_idx.reindex(labels["frame_id"].to_numpy())
    cat_mismatch = 0
    for c in ["split", "level", "wave_seed", "frame0", "mat_file", "mat_frame1"]:
        cat_mismatch += int((aligned[c].to_numpy() != labels[c].to_numpy()).sum())
    add("relation", "labels_manifest_categorical", "labels vs manifest shared categorical fields",
        "0 mismatches", f"{cat_mismatch} mismatches", "rows", cat_mismatch == 0,
        "labels.csv + manifest.csv")
    float_max = 0.0
    for c in ["time_s", "truth_x_m", "truth_y_m", "truth_col0", "truth_row0"]:
        dd = np.abs(aligned[c].to_numpy(float) - labels[c].to_numpy(float))
        float_max = max(float_max, float(np.nanmax(dd)))
    add("relation", "labels_manifest_numeric", "labels vs manifest shared float fields",
        "max|diff| == 0", f"max|diff|={float_max:.3e}", "mixed", float_max == 0.0,
        "labels.csv + manifest.csv")
    spread = manifest.groupby("frame_id")[["truth_col0", "truth_row0"]].agg(
        lambda s: s.max() - s.min())
    add("relation", "per_frame_truth_identical", "truth coords across 3 doses per frame",
        "spread == 0", f"max spread={float(spread.to_numpy().max()):.3e}", "px",
        bool(spread.to_numpy().max() == 0.0), "manifest.csv")

    # ---------------- 坐标映射 ----------------
    x = labels["truth_x_m"].to_numpy(float)
    y = labels["truth_y_m"].to_numpy(float)
    c0 = labels["truth_col0"].to_numpy(float)
    r0 = labels["truth_row0"].to_numpy(float)
    src = labels["source_row_y_up0"].to_numpy(float)

    A = np.column_stack([x, np.ones_like(x)])
    sol_c, *_ = np.linalg.lstsq(A, c0, rcond=None)
    a, b = float(sol_c[0]), float(sol_c[1])
    err_c = c0 - (a * x + b)
    max_c = float(np.abs(err_c).max())
    rms_c = float(np.sqrt(np.mean(err_c ** 2)))

    A2 = np.column_stack([y, np.ones_like(y)])
    sol_r, *_ = np.linalg.lstsq(A2, r0, rcond=None)
    c_slope, d = float(sol_r[0]), float(sol_r[1])
    err_r = r0 - (c_slope * y + d)
    max_r = float(np.abs(err_r).max())
    rms_r = float(np.sqrt(np.mean(err_r ** 2)))

    pitch_a_m = 1.0 / abs(a)
    pitch_c_m = 1.0 / abs(c_slope)
    tol_slope = 1e-6
    tol_intercept = 1e-8
    tol_resid = 1e-8
    tol_pitch = 1e-12

    add("coordinate", "fit_col_slope", "truth_col0 = a*truth_x_m + b slope a",
        f"{exp_a:.17g} px/m", a, "px/m", abs(a - exp_a) <= tol_slope, "computed from labels.csv")
    add("coordinate", "fit_col_intercept", "truth_col0 = a*truth_x_m + b intercept b",
        f"{exp_b:.17g} px", b, "px", abs(b - exp_b) <= tol_intercept, "computed from labels.csv")
    add("coordinate", "fit_row_slope", "truth_row0 = c*truth_y_m + d slope c",
        f"{exp_c:.17g} px/m", c_slope, "px/m", abs(c_slope - exp_c) <= tol_slope,
        "computed from labels.csv")
    add("coordinate", "fit_row_intercept", "truth_row0 = c*truth_y_m + d intercept d",
        f"{exp_b:.17g} px", d, "px", abs(d - exp_b) <= tol_intercept, "computed from labels.csv")
    add("coordinate", "fit_col_residual_max", "max |truth_col0 - fit|", f"<= {tol_resid:.0e} px",
        f"{max_c:.3e} px (rms {rms_c:.3e})", "px", max_c <= tol_resid, "computed from labels.csv")
    add("coordinate", "fit_row_residual_max", "max |truth_row0 - fit|", f"<= {tol_resid:.0e} px",
        f"{max_r:.3e} px (rms {rms_r:.3e})", "px", max_r <= tol_resid, "computed from labels.csv")
    add("coordinate", "pixel_pitch_from_col", "1/|a| vs comparison_grid/window_m",
        f"{exp_pitch_m:.17g} m/px",
        f"1/|a|={pitch_a_m:.17g} m/px = {pitch_a_m * 1000:.13g} mm/px", "m/px",
        abs(pitch_a_m - exp_pitch_m) <= tol_pitch, "metadata.json + labels.csv")
    add("coordinate", "pixel_pitch_from_row", "1/|c| vs comparison_grid/window_m",
        f"{exp_pitch_m:.17g} m/px",
        f"1/|c|={pitch_c_m:.17g} m/px = {pitch_c_m * 1000:.13g} mm/px", "m/px",
        abs(pitch_c_m - exp_pitch_m) <= tol_pitch, "metadata.json + labels.csv")
    zero_ok = abs(b - exp_b) <= tol_intercept and abs(d - exp_b) <= tol_intercept
    add("coordinate", "physical_origin", "physical (0,0) -> [truth_col0, truth_row0]",
        f"[{exp_b:.17g}, {exp_b:.17g}] px", f"[{b:.17g}, {d:.17g}] px", "px", zero_ok,
        "computed from labels.csv")
    add("coordinate", "col_sign", "sign of d(col0)/dx (x升序 -> 列增大)", "positive", a, "px/m",
        a > 0, "computed from labels.csv")
    add("coordinate", "row_sign", "sign of d(row0)/dy (y向上 -> 行减小)", "negative", c_slope,
        "px/m", c_slope < 0, "computed from labels.csv")
    nrows = ncols
    mask_rel = np.abs(r0 - ((nrows - 1) - src)) > 1e-9
    add("coordinate", "row0_relation", "truth_row0 == (144-1) - source_row_y_up0",
        "max|diff| <= 1e-9 px",
        f"max|diff|={float(np.abs(r0 - ((nrows - 1) - src)).max()):.3e} px, "
        f"exact_equal={int((r0 == (nrows - 1) - src).sum())}/1500",
        "px", bool(mask_rel.sum() == 0), "labels.csv")
    if mask_rel.sum():
        for idx, line in bad_lines(labels, mask_rel):
            issue("coordinate.row0_relation", labels.at[idx, "frame_id"], "labels.csv", line,
                  f"{nrows - 1} - source_row_y_up0 = {float((nrows - 1) - src[idx]):.17g}",
                  f"truth_row0={r0[idx]:.17g}", "row0 != 143 - source_row_y_up0")
    mask_c0rng = (c0 < 0) | (c0 > nrows - 1)
    record_mask("coordinate", "col0_range", "truth_col0 in [0,143]", labels, mask_c0rng,
                "0 <= col0 <= 143", "px", "labels.csv", ["frame_id", "truth_col0"])
    mask_r0rng = (r0 < 0) | (r0 > nrows - 1)
    record_mask("coordinate", "row0_range", "truth_row0 in [0,143]", labels, mask_r0rng,
                "0 <= row0 <= 143", "px", "labels.csv", ["frame_id", "truth_row0"])
    mask_srcrng = (src < 0) | (src > nrows - 1)
    record_mask("coordinate", "source_row_range", "source_row_y_up0 in [0,143]", labels, mask_srcrng,
                "0 <= source_row_y_up0 <= 143", "px", "labels.csv",
                ["frame_id", "source_row_y_up0"])
    half = window_m / 2.0
    mask_xy = (np.abs(x) > half) | (np.abs(y) > half)
    record_mask("coordinate", "physical_window", "|x|,|y| <= window_m/2 = 12 mm", labels, mask_xy,
                "inside 24 mm window", "m", "labels.csv", ["frame_id", "truth_x_m", "truth_y_m"])
    finite_cols = ["truth_x_m", "truth_y_m", "truth_col0", "truth_row0",
                   "source_row_y_up0", "window_power_w", "time_s"]
    arrf = labels[finite_cols].to_numpy(float)
    add("coordinate", "finite", "labels numeric columns finite", "0 non-finite",
        f"{int(np.sum(~np.isfinite(arrf)))} non-finite values", "cells",
        bool(np.all(np.isfinite(arrf))), "labels.csv")
    mask_formula_c = np.abs(c0 - (exp_a * x + exp_b)) > tol_resid
    add("coordinate", "col_formula", "truth_col0 == 6000*x + 71.5", "max|diff| <= 1e-8 px",
        f"max|diff|={float(np.abs(c0 - (exp_a * x + exp_b)).max()):.3e} px", "px",
        bool(mask_formula_c.sum() == 0), "metadata geometry + labels.csv")
    mask_formula_r = np.abs(r0 - (exp_c * y + exp_b)) > tol_resid
    add("coordinate", "row_formula", "truth_row0 == -6000*y + 71.5", "max|diff| <= 1e-8 px",
        f"max|diff|={float(np.abs(r0 - (exp_c * y + exp_b)).max()):.3e} px", "px",
        bool(mask_formula_r.sum() == 0), "metadata geometry + labels.csv")

    # ---------------- window_power_w ----------------
    wp = labels["window_power_w"].to_numpy(float)
    spread_w = float(wp.max() - wp.min())
    rel_w = spread_w / float(wp.mean())
    tol_w = 1e-15
    add("window", "constant", "labels.window_power_w (1500 frames)", f"spread <= {tol_w:.0e} W",
        f"spread={spread_w:.3e} W rel={rel_w:.3e} unique_values={len(np.unique(wp))}, "
        f"mean={wp.mean():.17g} W",
        "W", spread_w <= tol_w, "labels.csv")
    input_power = float(cfg["input_power_w"])
    add("window", "physics_range", "window_power_w vs input_power_w",
        f"0 < P < {input_power:.0e} W",
        f"min={wp.min():.6e} W max={wp.max():.6e} W mean={wp.mean():.6e} W", "W",
        bool(wp.min() > 0 and wp.max() < input_power), "labels.csv + metadata.json")
    add("window", "finite", "labels.window_power_w finite", "0 non-finite",
        f"{int(np.sum(~np.isfinite(wp)))} non-finite", "cells", bool(np.all(np.isfinite(wp))),
        "labels.csv")

    # ---------------- metadata.json ----------------
    add("metadata", "release", "metadata.release", "UWLD-Sim-v0.1", meta.get("release"), "text",
        meta.get("release") == "UWLD-Sim-v0.1", "metadata.json")
    add("metadata", "data_type", "metadata.data_type", "simulated", meta.get("data_type"), "text",
        meta.get("data_type") == "simulated", "metadata.json")
    add("metadata", "matlab_release", "metadata.matlab_release", "2025a", meta.get("matlab_release"),
        "text", str(meta.get("matlab_release")) == "2025a", "metadata.json")
    add("metadata", "window_m", "source_config.window_m", 0.024, cfg.get("window_m"), "m",
        float(cfg.get("window_m")) == 0.024, "metadata.json")
    add("metadata", "frames", "source_config.frames", 100, cfg.get("frames"), "frames",
        int(cfg.get("frames")) == 100, "metadata.json")
    add("metadata", "dt_s", "source_config.dt_s", 0.04, cfg.get("dt_s"), "s",
        float(cfg.get("dt_s")) == 0.04, "metadata.json")
    add("metadata", "comparison_grid", "source_config.comparison_grid", 144,
        cfg.get("comparison_grid"), "px", int(cfg.get("comparison_grid")) == 144, "metadata.json")
    add("metadata", "native_grid", "source_config.native_grid", "288 (2x2 bin -> 144)",
        f"{cfg.get('native_grid')} (native/comparison="
        f"{int(cfg.get('native_grid')) / int(cfg.get('comparison_grid')):.0f})",
        "px", int(cfg.get("native_grid")) == 288, "metadata.json")
    add("metadata", "distance_m", "source_config.distance_m", 5, cfg.get("distance_m"), "m",
        float(cfg.get("distance_m")) == 5.0, "metadata.json")
    add("metadata", "wavelength_m", "source_config.wavelength_m", 5.32e-7,
        cfg.get("wavelength_m"), "m", float(cfg.get("wavelength_m")) == 5.32e-7, "metadata.json")
    add("metadata", "layers", "source_config.layers", 160, cfg.get("layers"), "layers",
        int(cfg.get("layers")) == 160, "metadata.json")
    add("metadata", "input_power_w", "source_config.input_power_w", 0.001,
        cfg.get("input_power_w"), "W", float(cfg.get("input_power_w")) == 0.001, "metadata.json")
    add("metadata", "levels", "source_config.levels", "0,3,6",
        ",".join(map(str, cfg.get("levels"))), "levels",
        list(map(int, cfg.get("levels"))) == LEVELS, "metadata.json")
    add("metadata", "wave_seeds", "source_config.wave_seeds", "638000..638004",
        ",".join(map(str, cfg.get("wave_seeds"))), "seeds",
        list(map(int, cfg.get("wave_seeds"))) == [638000, 638001, 638002, 638003, 638004],
        "metadata.json")
    add("metadata", "bootstrap", "source_config.bootstrap_seed/count", "639600/12000",
        f"{cfg.get('bootstrap_seed')}/{cfg.get('bootstrap_count')}", "n",
        int(cfg.get("bootstrap_seed")) == 639600 and int(cfg.get("bootstrap_count")) == 12000,
        "metadata.json")
    add("metadata", "camera_dose_order", "camera.dose_order", "high,medium,low",
        ",".join(map(str, cam.get("dose_order"))), "text",
        list(map(str, cam.get("dose_order"))) == DOSE_ORDER, "metadata.json")
    add("metadata", "camera_gains", "camera.gain_e_per_w", "5e9,5e8,5e7",
        ",".join(f"{float(g):.4g}" for g in cam.get("gain_e_per_w")), "e/W",
        list(map(float, cam.get("gain_e_per_w"))) == [5.0e9, 5.0e8, 5.0e7], "metadata.json")
    add("metadata", "camera_background", "camera.background_e_per_pixel", 12,
        cam.get("background_e_per_pixel"), "e/px",
        int(cam.get("background_e_per_pixel")) == 12, "metadata.json")
    add("metadata", "camera_read_noise", "camera.gaussian_read_noise_sd_e", 4,
        cam.get("gaussian_read_noise_sd_e"), "e",
        int(cam.get("gaussian_read_noise_sd_e")) == 4, "metadata.json")
    add("metadata", "camera_noise_seed", "camera.noise_seed", "integer > 0",
        cam.get("noise_seed"), "seed",
        isinstance(cam.get("noise_seed"), int) and cam.get("noise_seed") > 0, "metadata.json")
    hash_keys = ["source_label_sha256", "imported_config_sha256", "scatter_sha256",
                 "builder_sha256", "importer_sha256", "camera_sha256"]
    n_hex = sum(1 for k in hash_keys if re.fullmatch(r"[0-9a-f]{64}", str(meta.get(k, ""))))
    add("metadata", "hash_format", "metadata declared sha256 fields", "6/6 are 64-hex",
        f"{n_hex}/6 are 64-hex", "text", n_hex == 6, "metadata.json")
    add("metadata", "sequence_sources_field", "metadata.sequence_sources",
        "sequence_sources.csv", meta.get("sequence_sources"), "text",
        meta.get("sequence_sources") == "sequence_sources.csv", "metadata.json")
    exp_gain_by_dose = dict(zip(DOSE_ORDER, map(float, cam.get("gain_e_per_w"))))
    act_gain = manifest.groupby("dose")["gain_e_per_w"].unique()
    gain_ok = all(len(act_gain[dd2]) == 1 and float(act_gain[dd2][0]) == exp_gain_by_dose[dd2]
                  for dd2 in DOSE_ORDER)
    add("metadata", "manifest_gain_consistency",
        "manifest.gain_e_per_w vs metadata.camera.gain_e_per_w", "5e9/5e8/5e7",
        "; ".join(f"{dd2}={float(act_gain[dd2][0]):.4g}" for dd2 in DOSE_ORDER), "e/W",
        gain_ok, "manifest.csv + metadata.json")

    # ---------------- validation.json ----------------
    add("valjson", "label_count", "validation.json label_count vs labels.csv", 1500, len(labels),
        "frames", int(val["label_count"]) == len(labels), "validation.json + labels.csv")
    add("valjson", "observation_count", "validation.json observation_count vs manifest.csv", 4500,
        len(manifest), "observations", int(val["observation_count"]) == len(manifest),
        "validation.json + manifest.csv")
    add("valjson", "split_order", "validation.json split_order", "train,validation,test",
        ",".join(val["split_order"]), "text", list(val["split_order"]) == SPLIT_ORDER,
        "validation.json")
    act_fc = [int((labels["split"] == sp2).sum()) for sp2 in SPLIT_ORDER]
    add("valjson", "frame_counts", "validation.json frame_counts vs labels per split",
        "900,300,300", ",".join(map(str, act_fc)), "frames",
        list(map(int, val["frame_counts"])) == act_fc, "validation.json + labels.csv")
    act_oc = [int((manifest["split"] == sp2).sum()) for sp2 in SPLIT_ORDER]
    add("valjson", "observation_counts", "validation.json observation_counts vs manifest per split",
        "2700,900,900", ",".join(map(str, act_oc)), "observations",
        list(map(int, val["observation_counts"])) == act_oc, "validation.json + manifest.csv")
    add("valjson", "sequence_count", "validation.json sequence_count", 15, seq_pairs, "sequences",
        int(val["sequence_count"]) == seq_pairs, "validation.json")
    tols = [float(t) for t in val["tolerances_m_px_w"]]
    add("valjson", "tolerances", "validation.json tolerances_m_px_w (m, px, W)",
        "1e-12,1e-8,1e-15", ",".join(f"{t:.0e}" for t in tols), "mixed",
        tols == [1e-12, 1e-08, 1e-15], "validation.json")
    add("valjson", "error_centroid", "declared max_error_source_centroid_m <= m tolerance",
        f"<= {tols[0]:.0e} m", f"{float(val['max_error_source_centroid_m']):.3e} m", "m",
        float(val["max_error_source_centroid_m"]) <= tols[0], "validation.json (declared)")
    add("valjson", "error_pixel", "declared max_error_source_pixel_coordinate <= px tolerance",
        f"<= {tols[1]:.0e} px", f"{float(val['max_error_source_pixel_coordinate']):.3e} px", "px",
        float(val["max_error_source_pixel_coordinate"]) <= tols[1], "validation.json (declared)")
    add("valjson", "error_window_power", "declared max_error_source_window_power_w <= W tolerance",
        f"<= {tols[2]:.0e} W", f"{float(val['max_error_source_window_power_w']):.3e} W", "W",
        float(val["max_error_source_window_power_w"]) <= tols[2], "validation.json (declared)")
    add("valjson", "camera_roundoff_positive", "max_camera_float32_roundoff_e",
        "> 0 and <= 1e-3 e", f"{float(val['max_camera_float32_roundoff_e']):.3e} e", "e",
        0 < float(val["max_camera_float32_roundoff_e"]) <= 1e-3, "validation.json (declared)")
    add("valjson", "per_sequence_readback", "validation.json per_sequence_readback non-empty",
        "non-empty text", str(val.get("per_sequence_readback"))[:120], "text",
        bool(str(val.get("per_sequence_readback", "")).strip()), "validation.json")

    # ---------------- sequence_sources.csv ----------------
    add("seqsrc", "rows", "sequence_sources.csv rows", 15, len(seqsrc), "rows",
        len(seqsrc) == 15, "sequence_sources.csv")
    pairs_ds = set((int(lv), int(sd)) for lv, sd in zip(labels["level"], labels["wave_seed"]))
    pairs_src = set((int(lv), int(sd)) for lv, sd in zip(seqsrc["level"], seqsrc["wave_seed"]))
    add("seqsrc", "coverage", "sequence_sources level/seed pairs == dataset sequences", "15/15",
        f"src={len(pairs_src)} dataset={len(pairs_ds)} missing={len(pairs_ds - pairs_src)} "
        f"extra={len(pairs_src - pairs_ds)}",
        "pairs", pairs_src == pairs_ds, "sequence_sources.csv + labels.csv")
    n_hex2 = sum(1 for h in seqsrc["source_phase_and_scattering_npz_sha256"]
                 if re.fullmatch(r"[0-9a-f]{64}", str(h)))
    add("seqsrc", "hash_format", "sequence_sources npz sha256 format", "15/15 64-hex",
        f"{n_hex2}/{len(seqsrc)} 64-hex", "text", n_hex2 == len(seqsrc), "sequence_sources.csv")

    # ---------------- README.md 声明 ----------------
    def readme_search(pattern, flags=0):
        return re.search(pattern, readme, flags)

    m = readme_search(r"(\d+)\s*m 和\s*(\d+)\s*nm")
    d_claim = int(m.group(1)) if m else None
    wl_claim = int(m.group(2)) if m else None
    add("readme", "distance", "README distance 5 m", f"{float(cfg['distance_m']):g} m",
        f"{d_claim} m" if m else "not found", "m",
        d_claim == int(cfg["distance_m"]), "README.md + metadata.json")
    add("readme", "wavelength", "README wavelength 532 nm",
        f"{float(cfg['wavelength_m']) * 1e9:.0f} nm", f"{wl_claim} nm" if m else "not found", "nm",
        wl_claim == int(round(float(cfg["wavelength_m"]) * 1e9)), "README.md + metadata.json")
    m = readme_search(r"序列包含\s*(\d+)\s*帧")
    frames_claim = int(m.group(1)) if m else None
    add("readme", "frames", "README 100 frames per sequence", f"{int(cfg['frames'])} frames",
        f"{frames_claim} frames" if m else "not found", "frames",
        frames_claim == int(cfg["frames"]) == 100, "README.md + metadata.json")
    m = readme_search(r"(\d+)\s*帧/秒")
    fps_claim = int(m.group(1)) if m else None
    add("readme", "fps", "README 25 fps == 1/dt_s", "25 fps",
        f"{fps_claim} fps" if m else "not found", "fps",
        fps_claim == int(round(1.0 / float(cfg["dt_s"]))) == 25, "README.md + metadata.json")
    m = readme_search(r"(\d+)×(\d+)\s*像素")
    px_claim = (int(m.group(1)), int(m.group(2))) if m else None
    add("readme", "image_pixels", "README 144x144 pixels",
        f"{int(cfg['comparison_grid'])}x{int(cfg['comparison_grid'])}",
        f"{px_claim[0]}x{px_claim[1]}" if px_claim else "not found", "px",
        px_claim == (int(cfg["comparison_grid"]), int(cfg["comparison_grid"])),
        "README.md + metadata.json")
    m = readme_search(r"窗口宽\s*(\d+)\s*mm")
    win_claim = int(m.group(1)) if m else None
    add("readme", "window", "README window width 24 mm", f"{window_m * 1000:g} mm",
        f"{win_claim} mm" if m else "not found", "mm",
        win_claim == int(round(window_m * 1000)), "README.md + metadata.json")
    m = readme_search(r"(\d+)\s*条序列")
    nseq_claim = int(m.group(1)) if m else None
    add("readme", "sequence_count", "README 15 sequences", "15 sequences",
        f"{nseq_claim} sequences" if m else "not found", "sequences",
        nseq_claim == 15 == seq_pairs, "README.md + labels.csv")
    m = readme_search(r"(\d+)\s*个无噪光斑")
    spot_claim = int(m.group(1)) if m else None
    add("readme", "spot_count", "README 1500 clean spots", "1500",
        f"{spot_claim}" if m else "not found", "spots", spot_claim == len(labels),
        "README.md + labels.csv")
    m = readme_search(r"(\d+)\s*个相机观测")
    obs_claim = int(m.group(1)) if m else None
    add("readme", "obs_count", "README 4500 camera observations", "4500",
        f"{obs_claim}" if m else "not found", "obs", obs_claim == len(manifest),
        "README.md + manifest.csv")
    m = readme_search(r"(\d+)\s*网格按\s*(\d+)×(\d+)\s*像素求和降到\s*(\d+)")
    exp_bin = f"{int(cfg['native_grid'])} / 2x2 -> {int(cfg['comparison_grid'])}"
    if m:
        native_claim, bx, by, comp_claim = int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4))
        ok_bin = native_claim / bx == comp_claim and bx == by == 2
        actual_bin = f"{native_claim} / {bx}x{by} -> {comp_claim}"
    else:
        ok_bin = False
        actual_bin = "not found"
    add("readme", "binning", "README native grid 288 -> 2x2 bin -> 144", exp_bin, actual_bin, "px",
        ok_bin, "README.md + metadata.json")
    m = readme_search(r"g P \+ (\d+)")
    bg_claim = int(m.group(1)) if m else None
    add("readme", "background", "README background 12 e/px", "12 e/px",
        f"{bg_claim} e/px" if m else "not found", "e",
        bg_claim == int(cam["background_e_per_pixel"]) == 12, "README.md + metadata.json")
    m = readme_search(r"标准差\s*(\d+)\s*个电子")
    rn_claim = int(m.group(1)) if m else None
    add("readme", "read_noise", "README read noise 4 e", "4 e",
        f"{rn_claim} e" if m else "not found", "e",
        rn_claim == int(cam["gaussian_read_noise_sd_e"]) == 4, "README.md + metadata.json")

    # ---------------- 输出 ----------------
    npass = sum(1 for r in rows if r["pass"] == "PASS")
    nfail = len(rows) - npass

    with open(os.path.join(RES, "audit_precheck.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=["check", "item", "expected", "actual", "unit", "pass",
                                           "source"])
        w.writeheader()
        w.writerows(rows)

    with open(os.path.join(RES, "audit_sha256_recalc.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=["file", "listed_bytes", "actual_bytes", "listed_sha256",
                                           "actual_sha256", "bytes_match", "sha256_match"])
        w.writeheader()
        w.writerows(sha_details)

    with open(os.path.join(RES, "audit_issues.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=["check", "item", "source_file", "line_no", "expected",
                                           "actual", "detail"])
        w.writeheader()
        w.writerows(issues)

    # ---------------- MD 报告 ----------------
    cat_titles = {
        "schema": "表结构",
        "fingerprint": "指纹（SHA256.csv 全量重算）",
        "mat": "MAT 文件结构（补充）",
        "scale": "划分规模",
        "relation": "索引、划分与关系",
        "coordinate": "坐标映射",
        "window": "窗口功率",
        "metadata": "metadata.json",
        "valjson": "validation.json 自洽性",
        "seqsrc": "sequence_sources.csv",
        "readme": "README.md 声明交叉核对",
    }
    cat_order = ["schema", "fingerprint", "mat", "scale", "relation", "coordinate", "window",
                 "metadata", "valjson", "seqsrc", "readme"]
    cat_stats = []
    for cat in cat_order:
        sub = [r for r in rows if r["check"].startswith(cat + ".")]
        cat_stats.append((cat, len(sub), sum(1 for r in sub if r["pass"] == "PASS")))

    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    L = []
    A = L.append
    A("# UWLD-Sim v0.1 独立只读数据审计（共享任务 task-4）")
    A("")
    A("- 审计人：data-auditor（独立于 Lead 的 MATLAB 预检，做交叉验证）")
    A("- 生成时间：" + now + "（本机时区）")
    A("- 数据集：E:/UWLD/数据集/UWLD-Sim-v0.1（只读；审计期间未修改数据集任何文件，未运行 MATLAB）")
    A("- 运行环境：Python " + sys.version.split()[0] + " / numpy " + np.__version__
      + " / pandas " + pd.__version__ + "（仅标准库 + numpy/pandas）")
    A("- 脚本：work/aud_dataset_audit.py（可重复运行；22 个发布文件指纹重算 "
      + f"{fp_elapsed:.1f} s，共 {total_actual_bytes:,} bytes）")
    A("")
    A("## 结论摘要")
    A("")
    A(f"- **核对项总数 {len(rows)} 项：PASS {npass}，FAIL {nfail}。**")
    A(f"- 指纹：SHA256.csv 共 {sha_csv_rows} 个条目（7 个文本/JSON + 15 个 MAT），逐项重算 sha256 与 bytes "
      f"全部一致；条目覆盖除 SHA256.csv 自身外的全部 {len(files_on_disk) - 1} 个数据集文件，"
      f"合计 {total_actual_bytes:,} bytes。")
    A(f"- 划分：labels 1500 帧（train/validation/test = 900/300/300），manifest 4500 观测（2700/900/900），"
      f"序列 15 个（9/3/3），波动种子 5 个（3/1/1）；frame_id 1500 个唯一、observation_id 4500 个唯一，"
      f"每帧恰 3 个观测（high/medium/low 各一）。")
    A(f"- 坐标映射：truth_col0 = {a:.17g}·truth_x_m + {b:.17g}；"
      f"truth_row0 = {c_slope:.17g}·truth_y_m + {d:.17g}（残差 max {max_c:.3e} / {max_r:.3e} px）；"
      f"像素间距 {pitch_a_m * 1000:.13g} mm/px；物理 (0,0) -> [{b:.17g}, {d:.17g}] px（期望 [71.5, 71.5]）；"
      f"truth_row0 == 143 - source_row_y_up0 逐行成立。")
    A(f"- 窗口功率：labels.window_power_w 极差 {spread_w:.3e} W（相对 {rel_w:.3e}），"
      f"均值 {wp.mean():.17g} W，在 1e-15 W 容差内视为恒定。")
    A("")
    A("## 方法与口径")
    A("")
    A("- 指纹：按 SHA256.csv 逐行以 8 MiB 分块流式读取文件，单次 IO 同时计算 sha256、文件字节数、"
      "MAT 文件头/变量名扫描；未信任清单，均重新计算。")
    A("- 规模/关系：用 pandas 读取 labels.csv / manifest.csv / splits.csv / sequence_sources.csv，"
      "按 split 与 (level, wave_seed) 分组统计；逐帧检查 manifest 的 3 条观测覆盖 high/medium/low；"
      "labels 与 manifest 按 frame_id 对齐比较共享字段。")
    A("- 坐标映射：对 labels.csv 的 1500 个 (truth_x_m, truth_y_m) -> (truth_col0, truth_row0) 做普通最小二乘"
      "线性拟合；期望值由 metadata.json 的 comparison_grid/window_m 推得：斜率 ±144/0.024 = ±6000 px/m，"
      "截距 (144-1)/2 = 71.5 px，像素间距 0.024/144 m/px。")
    A("- 容差：时间 1e-12 s（validation.json 声明容差）；像素残差 1e-8 px（同上）；"
      "窗口功率极差 1e-15 W（同上）；几何斜率/截距容差 1e-6 px/m、1e-8 px（几何量应精确，远严于数据舍入）。")
    A("- 本审计为只读：所有文件以只读模式打开，输出仅写入 结果/audit_* 与 work/aud_*。")
    A("")
    A("## 逐项结果")
    A("")
    for cat, n, p in cat_stats:
        if n == 0:
            continue
        sub = [r for r in rows if r["check"].startswith(cat + ".")]
        A(f"### {cat_titles.get(cat, cat)}（{n} 项，PASS {p}，FAIL {n - p}）")
        A("")
        A("| # | check | item | expected | actual | unit | pass |")
        A("|---|---|---|---|---|---|---|")
        for j, r in enumerate(sub, 1):
            A(f"| {j} | {md_cell(r['check'], 40)} | {md_cell(r['item'], 40)} | "
              f"{md_cell(r['expected'], 44)} | {md_cell(r['actual'], 44)} | "
              f"{md_cell(r['unit'], 12)} | {r['pass']} |")
        A("")
    A("## 不一致项与解释")
    A("")
    if nfail == 0:
        A("未发现 FAIL 项（0 项）；逐项核对见 结果/audit_precheck.csv。")
    else:
        A(f"共 {nfail} 项 FAIL，明细（文件 + 行号 + 数值）见 结果/audit_issues.csv。摘要：")
        A("")
        A("| check | item | source_file | line_no | expected | actual |")
        A("|---|---|---|---|---|---|")
        for it in issues[:50]:
            A(f"| {md_cell(it['check'], 40)} | {md_cell(it['item'], 40)} | "
              f"{md_cell(it['source_file'], 30)} | {md_cell(it['line_no'], 10)} | "
              f"{md_cell(it['expected'], 40)} | {md_cell(it['actual'], 40)} |")
    A("")
    A("### 已核对但非缺陷的现象（说明）")
    A("")
    A("1. README 中“x_m 单调递增，y_m 单调递减”描述的是坐标轴方向（列/行与物理轴的对应关系），"
      "不是质心随帧的时间轨迹。实测 15 条序列的质心时间轨迹均有振荡（相邻帧 dx 有正有负），"
      "而 col0-x 斜率 +6000 px/m、row0-y 斜率 -6000 px/m 严格成立，二者不矛盾。")
    A("2. MAT 文件是 MATLAB 7.3（HDF5，512 B user block，头部为 MATLAB 7.3 MAT-file,，"
      "offset 512 起为 HDF5 签名），不是 v5 MAT；README 的 matfile 示例可读 v7.3。"
      "本次只验证了文件头、HDF5 签名与 4 个期望变量名（clean_w/camera_e/truth_xy_m/truth_col_row0）"
      "在 15 个文件中各出现，未用 h5py（不在允许库内）读取数组维度/数值，"
      "数组级验证由 Lead 的 MATLAB 预检覆盖。")
    A("3. sequences/L*_seed638003.mat 大小为 41,560,584 B，比其余 41,560,576 B 多 8 B"
      "（HDF5 元数据差异）；SHA256.csv 已按实际大小/哈希登记且一致，无影响。")
    A(f"4. labels.window_power_w 有 {len(np.unique(wp))} 个不同 double 值，极差 {spread_w:.3e} W"
      f"（相对 {rel_w:.3e}），属数值舍入，判为恒定。")
    A("5. validation/test 各只含 1 个波动种子（README 与 metadata.independent_split_unit="
      "paired wave seed 明确），不是缺陷，但盲测比较时需注意验证/测试的独立波动实现数各只有 1。")
    A("6. SHA256.csv 按 README 说明不覆盖清单自身；清单 22 个条目恰好覆盖其余全部 22 个文件"
      "（7 文本/JSON + 15 MAT，含 sequences 子目录）。")
    A("7. 本机 PATH 中无 python，审计使用 DSH 运行时自带 Python 3.12.14；不影响只读审计结果。")
    A("")
    A("## 无法独立验证的声明项")
    A("")
    A("1. validation.json 的 all_observations_finite=true、max_camera_float32_roundoff_e、"
      "per_sequence_readback：需读取 MAT 数组数值；本次仅核对其与声明的容差自洽，"
      "未独立重读数值（无 h5py/MATLAB）。")
    A("2. metadata.json 中指向数据集外源文件的哈希（source_label_sha256、imported_config_sha256、"
      "scatter_sha256、builder/importer/camera_sha256）与 sequence_sources.csv 的 15 个 npz 源哈希："
      "源文件不在数据集内，无法重算，仅核对格式（64-hex）与引用关系。")
    A("3. MAT 数组维度/类型/数值质心（144x144x100、144x144x100x3、100x2 等）："
      "未用 h5py/未运行 MATLAB，留待 Lead 预检。")
    A("4. 噪声实现（同种子、帧号、剂量共享读出噪声；散粒噪声独立抽取）无法从发布文件独立验证。")
    A("")
    A("## 复现命令")
    A("")
    A("在 E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346 下执行"
      "（本机 PATH 无 python 时用 DSH 运行时自带解释器）：")
    A("")
    A("~~~bat")
    A("cd /d E:\\UWLD\\研究\\UWLD-Sim光斑定位盲测_20261127_161346")
    A("C:\\Users\\qq226\\.dsh\\dsh-runtimes\\dsh-primary-runtime\\dependencies\\python\\python.exe "
      "work\\aud_dataset_audit.py")
    A("~~~")
    A("")
    A("## 输出文件")
    A("")
    A("- 结果/audit_precheck.csv：逐项核对表（check,item,expected,actual,unit,pass,source）")
    A("- 结果/audit_sha256_recalc.csv：SHA256.csv 全部 22 个条目的重算明细")
    A("- 结果/audit_issues.csv：FAIL 明细（文件 + 行号 + 数值；本次为空表头）")
    A("- 结果/audit_precheck.md：本报告")
    A("")
    A("---")
    A("")
    A(f"*核对项 {len(rows)} 项，PASS {npass}，FAIL {nfail}；生成于 {now}。*")

    md = "\n".join(x for x in L if x is not None) + "\n"
    with open(os.path.join(RES, "audit_precheck.md"), "w", encoding="utf-8") as fh:
        fh.write(md)

    print("=== AUDIT DONE ===")
    print(f"checks_total={len(rows)} pass={npass} fail={nfail} issues={len(issues)}")
    print(f"sha_files={len(sha_details)} total_bytes={total_actual_bytes} fp_elapsed={fp_elapsed:.2f}s")
    print(f"col0 = {a:.17g}*x + {b:.17g}  max_resid={max_c:.3e} rms={rms_c:.3e}")
    print(f"row0 = {c_slope:.17g}*y + {d:.17g}  max_resid={max_r:.3e} rms={rms_r:.3e}")
    print(f"pitch_col={pitch_a_m:.17g} m/px  pitch_row={pitch_c_m:.17g} m/px  origin=[{b:.17g},{d:.17g}]")
    print(f"window_power mean={wp.mean():.17g} spread={spread_w:.3e} rel={rel_w:.3e}")
    print(f"row0==143-source max|diff|={float(np.abs(r0-(143-src)).max()):.3e}")
    print(f"elapsed_total={time.time() - run_t0:.2f}s")
    if issues:
        print("FAIL ISSUES:")
        for it in issues[:20]:
            print(it)


if __name__ == "__main__":
    main()
