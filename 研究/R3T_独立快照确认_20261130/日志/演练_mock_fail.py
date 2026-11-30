import os, shutil, subprocess, sys
from pathlib import Path
MOCK = Path(r"E:/r3tc_mock_tmp/R3T_独立快照确认_20261130")
SRC = Path(r"E:/UWLD/研究/R3T_独立快照确认_20261130")
shutil.copy2(SRC / "r3tc_analyze.py", MOCK)
env = dict(os.environ, PYTHONIOENCODING="utf-8")
def run(label):
    (MOCK / "判定.json").unlink(missing_ok=True)
    r = subprocess.run([sys.executable, str(MOCK / "r3tc_analyze.py"), "final"], capture_output=True, text=True,
                       encoding="utf-8", errors="replace", env=env)
    lines = [l for l in r.stdout.splitlines() if l.startswith(("VERDICT", "INTEGRITY"))]
    print(label, "exit", r.returncode, *lines, r.stderr[-300:], sep="\n  ")
run("BASELINE")
log = MOCK / "日志" / "运行_stage1.log"; text = log.read_text(encoding="utf-8")
lines = text.splitlines(); first = lines[0]; bad = first[:-1] + ("0" if first[-1] != "0" else "1")
log.write_text("\n".join([bad] + lines[1:]) + "\n", encoding="utf-8")
run("SHA-MISMATCH")
log.write_text(text, encoding="utf-8")
fc = MOCK / "冻结场核对.csv"; ft = fc.read_text(encoding="utf-8")
fc.write_text(ft.replace("S3,638001,51,2.00,0,", "S3,638001,51,2.00,5e-18,"), encoding="utf-8")
run("FIELD-FAIL")
fc.write_text(ft, encoding="utf-8")
run("RESTORED")
