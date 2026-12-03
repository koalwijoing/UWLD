"""Assemble 研究/逐帧调制编码回放_20261203: scripts, logs (MATLAB console GBK -> UTF-8, LF), screenshots,
and SHA256.csv (UTF-8 with BOM, CRLF, same layout as the earlier records). The report is written separately."""
import csv
import hashlib
import io
import shutil
from pathlib import Path

work = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/frame")
rec = Path(r"E:/UWLD/研究/逐帧调制编码回放_20261203")
(rec / "脚本").mkdir(parents=True, exist_ok=True)
(rec / "日志").mkdir(exist_ok=True)

scripts = ["frame_check.m", "frame_gui.m", "frame_gui6f.m", "regress_check.m", "build_tree.py",
           "remove_tree.py", "bench_codec.m", "lint.m", "export_a.m", "make_record.py"]
for s in scripts:
    data = (work / s).read_bytes().replace(b"\r\n", b"\n")
    (rec / "脚本" / s).write_bytes(data)

note = "MATLAB 控制台为 GBK，已转为 UTF-8；µ 等符号在控制台显示为 ?，界面中显示正常（见截图）"
logs = {
    "check.log": ("引擎核对.log", "frame_check.m 输出（报告第 2 节 A–F）"),
    "gui.log": ("界面核对.log", "frame_gui.m 输出（报告第 2 节 G1、G2）"),
    "g3.log": ("6F归档界面.log", "frame_gui6f.m 输出（报告第 2 节 G3）"),
    "regress.log": ("已有验收回归.log", "regress_check.m 输出：测试树上的随动光晕接入验收、11-27 历史界面回归、10m 滤波保护界面验收"),
    "legacy.log": ("历史界面验收.log", "export_a.m 与 研究/界面整理_20261202/脚本/run_legacy.m('after') 输出：四个历史界面验收脚本"),
    "bench.log": ("编解码用时.log", "bench_codec.m 输出：每块编解码与 64,800 位成形用时"),
    "lint.log": ("静态检查.log", "lint.m 输出：Code Analyzer（uwld_receiver_replay.m 的两条在改前已有）"),
}
for src, (dst, title) in logs.items():
    text = (work / src).read_bytes().decode("gbk", errors="replace").replace("\r\n", "\n").replace("\r", "\n")
    lines = [l.rstrip() for l in text.split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    body = "\n".join(lines) + "\n"
    (rec / "日志" / dst).write_bytes(f"# {title}（{note}）\n{body}".encode("utf-8"))

shutil.copy2(work / "A_逐组对照.csv", rec / "日志" / "A_逐组对照.csv")
for png in ["调制与编码页签.png", "主界面_调制与编码页签.png"]:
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
