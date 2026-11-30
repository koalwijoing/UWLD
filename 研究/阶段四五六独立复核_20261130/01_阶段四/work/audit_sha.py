# -*- coding: utf-8 -*-
"""阶段四复核 item SHA: 独立逐行重算 SHA256.csv 的 sha256 与 bytes"""
import csv, hashlib, os, sys, json, time

BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
CSV = os.path.join(BASE, "SHA256.csv")

def sha256_file(p, bufsize=1 << 20):
    h = hashlib.sha256()
    n = 0
    with open(p, "rb") as f:
        while True:
            b = f.read(bufsize)
            if not b:
                break
            n += len(b)
            h.update(b)
    return h.hexdigest(), n

rows = []
with open(CSV, newline="", encoding="utf-8-sig") as f:
    rd = csv.reader(f)
    header = next(rd)
    for rec in rd:
        if len(rec) < 3:
            continue
        rows.append((rec[0], rec[1], rec[2]))

print("header:", header)
print("data_rows:", len(rows))

t0 = time.time()
tot_bytes = 0
n_ok = n_bad_sha = n_bad_bytes = n_missing = 0
bad = []
seen = set()
for rel, size_s, shas in rows:
    rel_n = rel.replace("\\", "/").strip()
    seen.add(rel_n)
    p = os.path.join(BASE, rel_n.replace("/", os.sep))
    if not os.path.exists(p):
        n_missing += 1
        bad.append((rel_n, "MISSING", "", ""))
        continue
    st = os.path.getsize(p)
    tot_bytes += st
    calc, cnt = sha256_file(p)
    ok_b = (int(size_s) == st)
    ok_h = (calc.lower() == shas.strip().lower())
    if ok_h and ok_b:
        n_ok += 1
    else:
        if not ok_b:
            n_bad_bytes += 1
        if not ok_h:
            n_bad_sha += 1
        bad.append((rel_n, "MISMATCH", "%s/%s vs %s/%s" % (size_s, shas[:12], st, calc[:12]), ""))

# extra files under BASE (excluding SHA256.csv itself)
extra = []
for root, dirs, files in os.walk(BASE):
    for fn in files:
        p = os.path.join(root, fn)
        rel = os.path.relpath(p, BASE).replace(os.sep, "/")
        if rel == "SHA256.csv":
            continue
        if rel not in seen:
            extra.append((rel, os.path.getsize(p)))

print("elapsed_s: %.1f" % (time.time() - t0))
print("sum_bytes_checked: %d (%.1f MB)" % (tot_bytes, tot_bytes / 1048576))
print("ok:", n_ok, "bad_sha:", n_bad_sha, "bad_bytes:", n_bad_bytes, "missing:", n_missing)
print("extra_files_not_in_csv:", len(extra))
for e in extra[:20]:
    print("  EXTRA", e)
if bad:
    print("BAD rows:")
    for x in bad[:50]:
        print("  ", x)
json.dump({"rows": len(rows), "ok": n_ok, "bad_sha": n_bad_sha, "bad_bytes": n_bad_bytes,
           "missing": n_missing, "extra": extra, "bad": bad[:200],
           "sum_bytes": tot_bytes, "elapsed_s": time.time() - t0},
          open(os.path.join(r"E:/UWLD/研究/阶段四五六独立复核_20261130/01_阶段四", "work", "sha_result.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
