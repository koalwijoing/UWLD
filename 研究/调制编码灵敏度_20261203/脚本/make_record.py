"""Assemble 研究/调制编码灵敏度_20261203: scripts, data CSVs, logs (MATLAB console GBK -> UTF-8, LF),
and SHA256.csv (UTF-8 with BOM, CRLF, same layout as the earlier records). The report is written separately."""
import csv
import hashlib
import io
import shutil
from pathlib import Path

work = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/sens")
rec = Path(r"E:/UWLD/研究/调制编码灵敏度_20261203")
for sub in ["脚本", "数据", "日志"]:
    (rec / sub).mkdir(parents=True, exist_ok=True)

for s in ["sensitivity_sweep.m", "trial.m", "analyze.py", "make_record.py"]:
    (rec / "脚本" / s).write_bytes((work / s).read_bytes().replace(b"\r\n", b"\n"))

shutil.copy2(work / "full" / "sensitivity_physical.csv", rec / "数据" / "灵敏度_物理噪声.csv")
shutil.copy2(work / "full" / "sensitivity_equivalent.csv", rec / "数据" / "灵敏度_等效噪声.csv")
for name in ["灵敏度汇总.csv", "解析核对.csv", "链路预算.csv"]:
    shutil.copy2(work / name, rec / "数据" / name)

note = "MATLAB 控制台为 GBK，已转为 UTF-8"
logs = {
    "full_physical.log": ("扫描_物理噪声.log", "sensitivity_sweep.m 物理噪声输出", "gbk"),
    "full_equivalent.log": ("扫描_等效噪声.log", "sensitivity_sweep.m 等效噪声输出", "gbk"),
    "trial.log": ("试算.log", "trial.m 输出：5 条曲线试算", "gbk"),
    "analyze.log": ("后处理.log", "analyze.py 输出：解析核对、一致性与链路预算表", "utf-8"),
}
for src, (dst, title, enc) in logs.items():
    text = (work / src).read_bytes().decode(enc, errors="replace").replace("\r\n", "\n").replace("\r", "\n")
    lines = [l.rstrip() for l in text.split("\n")]
    while lines and not lines[-1]:
        lines.pop()
    head = f"# {title}（{note}）\n" if enc == "gbk" else f"# {title}\n"
    (rec / "日志" / dst).write_bytes((head + "\n".join(lines) + "\n").encode("utf-8"))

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
