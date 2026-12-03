"""独立复核 T0：预注册时序与文件指纹（只读）。

对 R3T、R2C、R2Cp 三项（审计无预注册，只核对提交与输入指纹）：
1. 冻结清单中每个文件：当前 SHA-256、预注册提交中的 git blob SHA-256、与清单值三者是否一致；预注册提交到 HEAD 是否改动。
2. 时序：冻结时刻（清单 frozen_at）、预注册提交时刻（commit 与 reflog）、运行日志 START、原始 MAT 文件头
   “Created on” 时刻、分析日志、结果提交时刻。
3. 运行前输入/源码指纹：逐项重算当前 SHA-256；R3T 另核对 25 项与 R3T 末段消融逐项相同。
4. 原始 MAT：当前 SHA-256 与运行日志 SHA 行、与原始数据清单一致。
输出：../T0_时序与指纹核对.csv（逐项）与 ../日志/T0_timeline.log（由调用方重定向）。
"""
from pathlib import Path
import csv
import datetime as dt
import hashlib
import re
import subprocess
import sys

OUT = Path(__file__).resolve().parents[1]
RES = OUT.parent
ROOT = RES.parent
GIT = r"E:/Git/cmd/git.exe"
ROWS = []


def sha_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 22), b""):
            h.update(chunk)
    return h.hexdigest()


def git(*args, binary=False):
    r = subprocess.run([GIT, "-C", str(ROOT), *args], capture_output=True)
    if r.returncode != 0:
        raise RuntimeError(r.stderr.decode("utf-8", "replace"))
    return r.stdout if binary else r.stdout.decode("utf-8", "replace")


def blob_sha(commit, relpath):
    try:
        data = git("show", f"{commit}:{relpath}", binary=True)
    except RuntimeError:
        return None
    return hashlib.sha256(data).hexdigest()


def commit_time(c):
    s = git("log", "-1", "--format=%H|%aI|%cI", c).strip()
    full, a, cm = s.split("|")
    return full, dt.datetime.fromisoformat(a), dt.datetime.fromisoformat(cm)


def reflog_times():
    out = {}
    for line in git("reflog", "--date=iso-strict", "--format=%H|%gd").splitlines():
        h, gd = line.split("|", 1)
        m = re.search(r"\{(.+)\}", gd)
        if m:
            out.setdefault(h, dt.datetime.fromisoformat(m.group(1)))
    return out


def changed_since(commit, relpath):
    r = subprocess.run([GIT, "-C", str(ROOT), "diff", "--quiet", commit, "HEAD", "--", relpath])
    return r.returncode != 0


def mat_created(p):
    head = Path(p).open("rb").read(128).decode("latin-1")
    m = re.search(r"Created on:\s+\w{3}\s+(\w{3})\s+(\d+)\s+(\d\d:\d\d:\d\d)\s+(\d{4})", head)
    if not m:
        return None
    return dt.datetime.strptime(f"{m[1]} {m[2]} {m[3]} {m[4]}", "%b %d %H:%M:%S %Y").replace(
        tzinfo=dt.timezone(dt.timedelta(hours=8)))


def read_csv(p):
    with open(p, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def add(study, item, reported, recomputed, ok, note=""):
    ROWS.append(dict(study=study, item=item, reported=reported, recomputed=recomputed,
                     result="一致" if ok else "不一致", note=note))
    print(("OK  " if ok else "BAD ") + f"[{study}] {item}: reported={reported} recomputed={recomputed} {note}")


def log_time(path, key):
    for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
        m = re.match(rf"^{key}\S*\s.*?(\d{{4}}-\d\d-\d\d \d\d:\d\d:\d\d)", line)
        if m:
            return dt.datetime.strptime(m[1], "%Y-%m-%d %H:%M:%S").replace(tzinfo=dt.timezone(dt.timedelta(hours=8)))
    return None


def logged_sha(logs, prefix):
    """返回 {文件名: [按日志开始时刻排序的 SHA 列表]}；同名文件被后一次运行覆盖时取最后一次。"""
    pat = re.compile(rf"^{prefix} SHA(?:\(existing\))? (\S+) ([0-9a-f]{{64}})\s*$")
    seen = {}
    dated = []
    for lg in logs:
        t = log_time(lg, "START") or dt.datetime.fromtimestamp(Path(lg).stat().st_mtime, dt.timezone(dt.timedelta(hours=8)))
        dated.append((t, lg))
    for _, lg in sorted(dated):
        for line in Path(lg).read_text(encoding="utf-8", errors="replace").splitlines():
            m = pat.match(line)
            if m:
                seen.setdefault(m[1], []).append(m[2])
    return seen


def freeze_block(study, d, prereg, result_commit):
    rel = d.relative_to(ROOT).as_posix()
    rows = read_csv(d / "运行前冻结清单.csv")
    frozen_at = {r["frozen_at"] for r in rows}
    bad = 0
    for r in rows:
        p = d / r["file"]
        cur = sha_file(p).upper()
        blob = (blob_sha(prereg, f"{rel}/{r['file']}") or "缺").upper()
        ch = changed_since(prereg, f"{rel}/{r['file']}")
        ok = cur == r["sha256"].upper() == blob and not ch and int(r["bytes"]) == p.stat().st_size
        bad += not ok
        add(study, f"冻结文件 {r['file']}", r["sha256"][:16], f"当前 {cur[:16]} / 提交 {prereg} 中 {blob[:16]}", ok,
            "预注册后改动" if ch else "")
    add(study, "冻结清单文件数与一致数", f"{len(rows)}", f"{len(rows) - bad}/{len(rows)}", bad == 0)
    return sorted(frozen_at), rows


def fingerprint_block(study, csvpath, label):
    rows = read_csv(csvpath)
    bad = []
    for r in rows:
        p = Path(r["path"])
        if not p.is_file():
            bad.append((r["name"], "缺文件"))
            continue
        if sha_file(p) != r["sha256"].lower():
            bad.append((r["name"], "SHA 不同"))
    add(study, f"{label}：{len(rows)} 项当前 SHA-256 重算", f"{len(rows)} 项", f"{len(rows) - len(bad)} 项相同",
        not bad, "; ".join(f"{a}:{b}" for a, b in bad))
    return rows


def raw_block(study, d, logs, prefix, manifest, names=None):
    seen = logged_sha(logs, prefix)
    man = {r["file"].split("/")[-1]: r for r in read_csv(d / manifest)}
    files = sorted((d / "原始").glob("*.mat")) if names is None else [d / "原始" / n for n in names]
    bad, created, overwritten = [], [], []
    for p in files:
        h = sha_file(p)
        lg = seen.get(p.name) or []
        mf = man.get(p.name)
        if len(set(lg)) > 1:
            overwritten.append(f"{p.name}（日志记 {len(set(lg))} 个不同 SHA，取最后一次）")
        ok = bool(lg) and lg[-1] == h and (mf is not None and mf["sha256"].lower() == h and int(mf["bytes"]) == p.stat().st_size)
        if not ok:
            bad.append(p.name)
        created.append(mat_created(p))
    add(study, f"原始 MAT {len(files)} 个：当前 SHA-256 = 运行日志（最后一次）= 原始数据清单", f"{len(files)}",
        f"{len(files) - len(bad)} 一致", not bad, ", ".join(bad[:5] + overwritten))
    return [c for c in created if c is not None]


def dir_sha_block(study, d):
    rows = read_csv(d / "SHA256.csv")
    key = "file" if "file" in rows[0] else list(rows[0].keys())[0]
    listed = {}
    for r in rows:
        listed[r[key].replace("\\", "/")] = r
    bad = []
    for name, r in listed.items():
        p = d / name
        if not p.is_file():
            bad.append(name + " 缺")
            continue
        if sha_file(p) != r["sha256"].lower():
            bad.append(name)
    on_disk = sorted(p.relative_to(d).as_posix() for p in d.rglob("*") if p.is_file() and "原始/" not in p.relative_to(d).as_posix())
    unlisted = [n for n in on_disk if n not in listed and n != "SHA256.csv"]
    note = []
    if bad:
        note.append("不同：" + "; ".join(bad))
    if unlisted:
        note.append("未列入：" + "; ".join(unlisted))
    add(study, f"目录 SHA256.csv {len(listed)} 条当前重算", f"{len(listed)} 条", f"{len(listed) - len(bad)} 条相同",
        not bad, " | ".join(note))


def main():
    refl = reflog_times()
    tz = dt.timezone(dt.timedelta(hours=8))
    commits = {}
    for c in ("6ce7402", "856c08f", "8959020", "ad0602b", "b9566b2", "0bdbb61", "ddeb03b", "ea19de0"):
        full, a, cm = commit_time(c)
        commits[c] = (full, a, cm, refl.get(full))
        add("git", f"提交 {c} 时刻（author / committer / reflog）", "", f"{a:%H:%M:%S} / {cm:%H:%M:%S} / "
            f"{refl.get(full):%Y-%m-%d %H:%M:%S}", a == cm == refl.get(full))
    chain = git("rev-list", "--reverse", "ea19de0..HEAD").split()
    order = [x[:7] for x in chain]
    add("git", "提交链顺序（ea19de0 之后）", "6ce7402→856c08f→8959020→ad0602b→b9566b2→0bdbb61→ddeb03b",
        "→".join(order), order == ["6ce7402", "856c08f", "8959020", "ad0602b", "b9566b2", "0bdbb61", "ddeb03b"])
    ahead = git("rev-list", "--count", "origin/main..HEAD").strip()
    add("git", "上述提交是否已推送（origin/main..HEAD 提交数）", "未推送", f"本地领先 {ahead} 个", True,
        "时刻证据全部来自本地时钟与本地 git，无外部时间戳")

    # ---------------- R3T
    d = RES / "R3T_独立快照确认_20261130"
    fz, _ = freeze_block("R3T", d, "6ce7402", "856c08f")
    stage1 = log_time(d / "日志" / "运行_stage1.log", "START")
    stage0 = log_time(d / "日志" / "运行_stage0_20261130_195730.log", "START")
    final = log_time(d / "日志" / "分析_final.log", "START")
    created = raw_block("R3T", d, sorted((d / "日志").glob("*.log")), "R3TC", "原始数据位置与SHA256.csv")
    t_fz = dt.datetime.strptime(fz[0], "%Y-%m-%d %H:%M:%S").replace(tzinfo=tz)
    pre, res = commits["6ce7402"][2], commits["856c08f"][2]
    seq = [("stage0 指纹", stage0), ("冻结", t_fz), ("预注册提交", pre), ("stage1 START", stage1),
           ("首个原始 MAT 文件头", min(created)), ("末个原始 MAT 文件头", max(created)), ("分析 final", final),
           ("结果提交", res)]
    ok = all(seq[i][1] <= seq[i + 1][1] for i in range(len(seq) - 1))
    add("R3T", "时序 " + " ≤ ".join(n for n, _ in seq), "", " ≤ ".join(f"{t:%H:%M:%S}" for _, t in seq), ok)
    fp = fingerprint_block("R3T", d / "运行前源码指纹.csv", "运行前源码指纹")
    ref = read_csv(RES / "R3T_末段消融_20261130" / "运行前源码指纹.csv")
    mine = [(r["name"], r["path"], r["sha256"]) for r in fp if r["name"] not in ("冻结协议(确认)", "r3tc_run")]
    theirs = [(r["name"], r["path"], r["sha256"]) for r in ref if r["name"] not in ("冻结协议(R3T)", "r3t_run")]
    add("R3T", "25 项共享指纹与 R3T 末段消融逐项相同", "25 项相同", f"{len(mine)} 项，相同={mine == theirs}",
        mine == theirs and len(mine) == 25)
    tag = hashlib.sha256("|".join(r["sha256"] for r in fp).encode()).hexdigest()[:16]
    add("R3T", "源码标签（27 个 SHA 以 | 连接后 SHA-256 前 16 位）", "6d2d24457bf3be00", tag, tag == "6d2d24457bf3be00")
    tag2 = hashlib.sha256("|".join(r["sha256"] for r in ref).encode()).hexdigest()[:16]
    add("R3T", "R3T 末段消融参考标签", "d9f2c11bedd66e8e", tag2, tag2 == "d9f2c11bedd66e8e")
    # 种子是否在预注册提交之前的仓库中出现过（父提交 ea19de0 的全部已跟踪文件）
    pat = r"684[1-6](0[1-9]|1[0-2])"
    r = subprocess.run([GIT, "-C", str(ROOT), "grep", "-l", "-w", "-E", pat, "ea19de0"], capture_output=True)
    hits = [x for x in r.stdout.decode("utf-8", "replace").splitlines() if x]
    r2 = subprocess.run([GIT, "-C", str(ROOT), "grep", "-l", "-E", pat, "ea19de0"], capture_output=True)
    sub = [x for x in r2.stdout.decode("utf-8", "replace").splitlines() if x]
    add("R3T", "MC 种子 684101–684612 作为整词在预注册前（ea19de0）的已跟踪文件中出现", "未出现", f"{len(hits)} 个文件命中",
        not hits, f"作为长数字的子串出现于 {len(sub)} 个数据文件（非种子）；只能查已跟踪文件，本地未跟踪文件无法回溯")
    dir_sha_block("R3T", d)

    # ---------------- R2C
    d = RES / "R2C_散射对定位与链路影响_20261130"
    fz, _ = freeze_block("R2C", d, "8959020", "ad0602b")
    t_fz = dt.datetime.strptime(fz[0], "%Y-%m-%d %H:%M:%S").replace(tzinfo=tz)
    reg2 = log_time(d / "日志" / "运行_regress_20261130_211337.log", "START")
    run1 = log_time(d / "日志" / "运行_run_D0_B.log", "START")
    run2 = log_time(d / "日志" / "运行_run_C_link.log", "START")
    final = log_time(d / "日志" / "分析_final.log", "START")
    diag = log_time(d / "日志" / "运行_diag.log", "START")
    created = raw_block("R2C", d, sorted((d / "日志").glob("*.log")), "R2C", "原始数据位置与SHA256.csv",
                        ["camera_D0.mat", "camera_B.mat", "camera_C.mat"])
    created_rd = raw_block("R2C", d, sorted((d / "日志").glob("*.log")), "R2C", "原始数据位置与SHA256_回归与诊断.csv",
                           ["regress_C.mat", "camera_Btilde.mat"])
    pre, res = commits["8959020"][2], commits["ad0602b"][2]
    seq = [("冻结版回归 START", reg2), ("冻结", t_fz), ("预注册提交", pre), ("运行 START（D0+B）", run1),
           ("运行 START（C+link）", run2), ("首个原始 MAT 文件头", min(created)), ("末个原始 MAT 文件头", max(created)),
           ("分析 final", final), ("诊断 B̃ START", diag), ("结果提交", res)]
    seq_sorted = sorted(seq, key=lambda x: x[1])
    ok = seq[1][1] <= seq[2][1] <= min(run1, run2) <= min(created) and max(created) <= final <= diag <= res
    add("R2C", "时序 " + " ≤ ".join(n for n, _ in seq), "", " ≤ ".join(f"{t:%H:%M:%S}" for _, t in seq), ok)
    fingerprint_block("R2C", d / "运行前输入指纹.csv", "运行前输入指纹")
    rpt_changed = changed_since("ad0602b", f"{d.relative_to(ROOT).as_posix()}/R2C_验收报告_20261130.md")
    diff = git("diff", "ad0602b", "HEAD", "--", f"{d.relative_to(ROOT).as_posix()}/R2C_验收报告_20261130.md")
    removed = [l for l in diff.splitlines() if l.startswith("-") and not l.startswith("---")]
    added = [l for l in diff.splitlines() if l.startswith("+") and not l.startswith("+++")]
    add("R2C", "结果提交后报告改动只为追加（不删改原文）", "第 7 节补记（b9566b2）",
        f"改动={rpt_changed}，删除行 {len(removed)}，追加行 {len(added)}", rpt_changed and not removed)
    dir_sha_block("R2C", d)

    # ---------------- R2Cp
    d = RES / "R2Cp_共动光晕确认_20261130"
    fz, _ = freeze_block("R2Cp", d, "0bdbb61", "ddeb03b")
    t_fz = dt.datetime.strptime(fz[0], "%Y-%m-%d %H:%M:%S").replace(tzinfo=tz)
    reg2 = log_time(d / "日志" / "运行_regress_20261201_003516.log", "START")
    run = log_time(d / "日志" / "运行_run.log", "START")
    created = raw_block("R2Cp", d, sorted((d / "日志").glob("*.log")), "R2CP", "原始数据位置与SHA256.csv",
                        ["camera_Bp.mat"])
    pre, res = commits["0bdbb61"][2], commits["ddeb03b"][2]
    fin_mtime = dt.datetime.fromtimestamp((d / "日志" / "分析_final.log").stat().st_mtime, tz)
    js_mtime = dt.datetime.fromtimestamp((d / "判定.json").stat().st_mtime, tz)
    seq = [("冻结版回归 START", reg2), ("冻结", t_fz), ("预注册提交", pre), ("运行 START", run),
           ("原始 MAT 文件头", min(created)), ("判定.json 修改时刻", js_mtime), ("分析日志修改时刻", fin_mtime),
           ("结果提交", res)]
    ok = all(seq[i][1] <= seq[i + 1][1] for i in range(len(seq) - 1))
    add("R2Cp", "时序 " + " ≤ ".join(n for n, _ in seq), "", " ≤ ".join(f"{t:%H:%M:%S}" for _, t in seq), ok,
        "分析日志无 START 行，以文件修改时刻代替")
    fingerprint_block("R2Cp", d / "运行前输入指纹.csv", "运行前输入指纹")
    # R2C 三个相机 MAT 与 R2C 清单
    man = {r["file"].split("/")[-1]: r["sha256"].lower() for r in read_csv(RES / "R2C_散射对定位与链路影响_20261130" / "原始数据位置与SHA256.csv")}
    okc = all(sha_file(RES / "R2C_散射对定位与链路影响_20261130" / "原始" / f"camera_{c}.mat") == man[f"camera_{c}.mat"]
              for c in ("C", "B", "D0"))
    add("R2Cp", "复用的 R2-C camera_C/B/D0.mat 与 R2-C 清单一致", "一致", str(okc), okc)
    dir_sha_block("R2Cp", d)

    # ---------------- 审计
    d = RES / "生产相机口径审计_20261130"
    rows = read_csv(d / "输入指纹.csv")
    print("审计输入指纹列：", list(rows[0].keys()))
    bad, total = [], 0
    for r in rows:
        p = Path(r.get("path") or r.get("file"))
        if not p.is_absolute():
            p = ROOT / p
        if not p.is_file():
            bad.append(str(p) + " 缺")
            continue
        total += p.stat().st_size
        if sha_file(p) != r["sha256"].lower():
            bad.append(str(p))
    add("审计", f"输入指纹 {len(rows)} 项当前 SHA-256 重算", f"{len(rows)} 项", f"{len(rows) - len(bad)} 项相同，共 {total / 2**30:.2f} GiB",
        not bad, "; ".join(bad[:5]))
    dir_sha_block("审计", d)
    a_mt = max(dt.datetime.fromtimestamp(p.stat().st_mtime, tz) for p in d.rglob("*") if p.is_file())
    add("审计", "目录内最晚文件修改时刻 ≤ 提交 b9566b2", "", f"{a_mt:%Y-%m-%d %H:%M:%S} ≤ {commits['b9566b2'][2]:%Y-%m-%d %H:%M:%S}",
        a_mt <= commits["b9566b2"][2])

    with open(OUT / "T0_时序与指纹核对.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(ROWS[0].keys()))
        w.writeheader()
        w.writerows(ROWS)
    nbad = sum(r["result"] != "一致" for r in ROWS)
    print(f"T0 DONE rows={len(ROWS)} not_ok={nbad}")


if __name__ == "__main__":
    sys.exit(main())
