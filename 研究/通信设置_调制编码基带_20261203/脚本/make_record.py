"""Assemble 研究/通信设置_调制编码基带_20261203: scripts, logs (MATLAB console GBK -> UTF-8, LF; crash
dumps are cut at the crash banner because they contain machine details), screenshots, SHA256.csv
(UTF-8 with BOM, CRLF). The report is written separately."""
import csv
import hashlib
import io
import shutil
from pathlib import Path

work = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/link")
rec = Path(r"E:/UWLD/研究/通信设置_调制编码基带_20261203")
for sub in ["脚本", "日志"]:
    (rec / sub).mkdir(parents=True, exist_ok=True)

scripts = ["link_check.m", "codex_ook_check.m", "regress_check.m", "run_one.m", "run_isolated.sh",
           "build_tree.py", "remove_tree.py", "lint.m", "lint_base.m", "replay_patch.py", "imdd_patch.py",
           "make_record.py"]
for s in scripts:
    (rec / "脚本" / s).write_bytes((work / s).read_bytes().replace(b"\r\n", b"\n"))


def gbk_text(path):
    text = (work / path).read_bytes().decode("gbk", errors="replace")
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    cut = text.find("-----------------------------------------------------------------------------")
    if cut >= 0 and "Access violation" in text[cut:]:
        text = text[:cut].rstrip() + "\n[MATLAB 进程在此处崩溃（Access violation），崩溃报告含本机信息，未收录]\n"
    lines = [l.rstrip() for l in text.split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    return "\n".join(lines) + "\n"


note = "MATLAB 控制台为 GBK，已转为 UTF-8"
logs = [
    ("通信设置核对.log", "link_check.m 输出（报告第 2 节 A–D）", ["check.log"]),
    ("静态检查.log", "lint.m（改后）与 lint_base.m（改前）输出", ["lint.log", "lintb.log"]),
    ("已有验收回归.log", "regress_check.m 在改后（T）与改前（TB）测试树上同进程连跑的输出", ["regress.log", "regressB.log"]),
    ("单项验收_改后.log", "run_one.m 在改后测试树上逐项单独运行", ["iso_T_protected.log", "iso_T_frame_check.log",
                                                     "iso_T_frame_gui.log", "iso_T_frame_gui6f.log"]),
    ("单项验收_改前.log", "run_one.m 在改前测试树上逐项单独运行", ["iso_TB_protected.log", "iso_TB_frame_check.log",
                                                     "iso_TB_frame_gui.log", "iso_TB_frame_gui6f.log"]),
    ("历史界面验收.log", "研究/界面整理_20261202/脚本/run_legacy.m('after') 输出", ["legacy.log"]),
    ("按需OOK核对.log", "codex_ook_check.m 输出：第一段为改后代码，第二段为只含 CODEX 改动的代码", ["codex.log", "codexB.log"]),
]
for dst, title, sources in logs:
    parts = [f"# {title}（{note}）\n"]
    for src in sources:
        if len(sources) > 1:
            parts.append(f"\n## {src}\n")
        parts.append(gbk_text(src))
    (rec / "日志" / dst).write_bytes("".join(parts).encode("utf-8"))

for png in ["通信与噪声_默认.png", "通信与噪声_OFDM.png", "接收回放_按需计算OOK.png"]:
    shutil.copy2(work / png, rec / png)

rows = []
for p in sorted(rec.rglob("*")):
    if p.is_file() and p.name != "SHA256.csv":
        rows.append([p.relative_to(rec).as_posix(), str(p.stat().st_size),
                     hashlib.sha256(p.read_bytes()).hexdigest().upper()])
buf = io.StringIO()
w = csv.writer(buf, quoting=csv.QUOTE_ALL, lineterminator="\r\n")
w.writerow(["file", "bytes", "sha256"])
w.writerows(rows)
(rec / "SHA256.csv").write_bytes(b"\xef\xbb\xbf" + buf.getvalue().encode("utf-8"))
total = sum(int(r[1]) for r in rows) + (rec / "SHA256.csv").stat().st_size
print(f"record: {len(rows)} files in SHA256.csv, {len(rows) + 1} files, {total / 1024 / 1024:.2f} MiB")
