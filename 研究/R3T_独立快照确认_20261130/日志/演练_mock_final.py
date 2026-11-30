"""在临时目录模拟 r3tc_analyze.py final 的完整流程（冻结前演练，不触及真实研究目录）。
用 R3-T 末段消融开发快照的 24 个原始 MAT（硬链接）冒充 6 个快照 × 12 组，伪造 27 行指纹、SHA 日志与冻结场核对。"""
import csv, hashlib, json, os, shutil, subprocess, sys
from pathlib import Path

SRC = Path(r"E:/UWLD/研究/R3T_独立快照确认_20261130")
R3T = Path(r"E:/UWLD/研究/R3T_末段消融_20261130")
MOCK = Path(r"E:/r3tc_mock_tmp/R3T_独立快照确认_20261130")
if MOCK.parent.exists():
    shutil.rmtree(MOCK.parent)
(MOCK / "原始").mkdir(parents=True)
(MOCK / "日志").mkdir()
shutil.copy2(SRC / "r3tc_analyze.py", MOCK)
shutil.copy2(SRC / "冻结协议.json", MOCK)
proto = json.loads((SRC / "冻结协议.json").read_text(encoding="utf-8"))
with (MOCK / "运行前源码指纹.csv").open("w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["name", "path", "sha256"])
    for i in range(27):
        w.writerow([f"f{i}", f"p{i}", hashlib.sha256(str(i).encode()).hexdigest()])
rows = list(csv.DictReader((MOCK / "运行前源码指纹.csv").open(encoding="utf-8-sig")))
tag = hashlib.sha256("|".join(r["sha256"] for r in rows).encode()).hexdigest()[:16]
dev = json.loads((R3T / "判定.json").read_text(encoding="utf-8"))
log = []
with (MOCK / "冻结场核对.csv").open("w", encoding="utf-8") as f:
    f.write("snapshot,wave_seed,frame,t_s,B_err_W,ball_err_W,archive\n")
    for s in proto["snapshots"]:
        f.write(f"{s['id']},{s['wave_seed']},{s['frame']},{s['t_s']:.2f},0,2.03e-20,E:\\mock\\{s['id']}.mat\n")
for s in proto["snapshots"]:
    for k, seed in enumerate(s["mc_seeds"]):
        for d in ("legacy", "r3t"):
            src = R3T / "原始" / f"{d}_{dev['tag']}_638000_001_{dev['seeds'][k]}.mat"
            dst = MOCK / "原始" / f"{d}_{tag}_{s['wave_seed']}_{s['frame']:03d}_{seed}.mat"
            os.link(src, dst)
            log.append(f"R3TC SHA {dst.name} {hashlib.sha256(dst.read_bytes()).hexdigest()}")
(MOCK / "日志" / "运行_stage1.log").write_text("\n".join(log) + "\n", encoding="utf-8")
env = dict(os.environ, PYTHONIOENCODING="utf-8")
# 先演练缺文件时的拒绝路径
victim = MOCK / "原始" / f"r3t_{tag}_638002_051_684612.mat"
held = victim.with_suffix(".held")
victim.rename(held)
r = subprocess.run([sys.executable, str(MOCK / "r3tc_analyze.py"), "final"], capture_output=True, text=True, encoding="utf-8", errors="replace", env=env)
print("INCOMPLETE-RUN exit", r.returncode, r.stdout.strip()[:200], r.stderr.strip()[:200])
assert r.returncode == 2 and not (MOCK / "判定.json").exists()
held.rename(victim)
r = subprocess.run([sys.executable, str(MOCK / "r3tc_analyze.py"), "final"], capture_output=True, text=True, encoding="utf-8", errors="replace", env=env)
print("FULL-RUN exit", r.returncode)
print(r.stdout[-3000:])
print(r.stderr[-2000:])
r2 = subprocess.run([sys.executable, str(MOCK / "r3tc_analyze.py"), "final"], capture_output=True, text=True, encoding="utf-8", errors="replace", env=env)
print("RERUN exit", r2.returncode, r2.stderr.strip()[-200:])
print(sorted(p.name for p in MOCK.iterdir()))
