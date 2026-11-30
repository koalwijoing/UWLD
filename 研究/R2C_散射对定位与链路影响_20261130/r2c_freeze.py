"""R2-C 冻结：写 运行前输入指纹.csv（正式运行开始时由 r2c_run.m 逐项复核）与 运行前冻结清单.csv。

在回归、分析自检与演练都通过之后、提交预注册之前运行一次。
"""
from pathlib import Path
import csv
import datetime
import hashlib
import json

HERE = Path(__file__).resolve().parent
RESEARCH = HERE.parent
PROJECT = RESEARCH.parent
PROTO = json.loads((HERE / "冻结协议.json").read_text(encoding="utf-8"))


def sha(p):
    return hashlib.sha256(Path(p).read_bytes()).hexdigest()


def main():
    reg = json.loads((HERE / "回归核对.json").read_text(encoding="utf-8"))
    assert reg["passed"], "回归未通过，不能冻结"
    inp = PROTO["inputs"]
    files = [("light_fields", RESEARCH / inp["light_fields"]),
             ("camera_protocol", RESEARCH / inp["camera_protocol"]),
             ("camera_reference_code", RESEARCH / inp["camera_reference_code"]),
             ("localization_reference_code", RESEARCH / inp["localization_reference_code"]),
             ("stage5_protocol", RESEARCH / inp["stage5_protocol"]),
             ("link_reference_code", RESEARCH / inp["link_reference_code"]),
             ("static_cir", RESEARCH / inp["static_cir"]),
             ("ten_metre_report", RESEARCH / inp["ten_metre_report"])]
    files += [(f"camera_archive_{i + 1}", RESEARCH / p) for i, p in enumerate(inp["camera_archive"])]
    files += [(f"camera_reference_results_{i + 1}", RESEARCH / p) for i, p in enumerate(inp["camera_reference_results"])]
    files += [(f"link_series_{i + 1}", RESEARCH / p) for i, p in enumerate(inp["link_series"])]
    files += [(f"link_reference_results_{i + 1}", RESEARCH / p) for i, p in enumerate(inp["link_reference_results"])]
    files += [(f"production_{Path(p).stem}", PROJECT / p) for p in inp["production"]]
    own = ["冻结协议.json", "冻结协议说明.md", "R2C_协议草案_20261130.md", "r2c_run.m", "r2c_analyze.py", "r2c_freeze.py",
           "回归核对.json", "日志/启动器_run_r2c.m"]
    files += [(f"own_{n}", HERE / n) for n in own]
    with (HERE / "运行前输入指纹.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["name", "path", "sha256"])
        for name, p in files:
            w.writerow([name, str(p.resolve()), sha(p)])
    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    freeze = own + ["运行前输入指纹.csv"]
    with (HERE / "运行前冻结清单.csv").open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.writer(f, quoting=csv.QUOTE_ALL)
        w.writerow(["file", "bytes", "sha256", "frozen_at"])
        for n in freeze:
            b = (HERE / n).read_bytes()
            w.writerow([n, len(b), hashlib.sha256(b).hexdigest().upper(), now])
    print("FREEZE", len(files), "fingerprint entries;", len(freeze), "frozen files at", now)


if __name__ == "__main__":
    main()
