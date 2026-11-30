"""记录本审计读取的全部输入文件（只读）的大小与 SHA-256，写 输入指纹.csv。"""
import csv
import hashlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
R = HERE.parent
P = R.parent
SIX_F = Path(r"E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j")
SAME = R / "5m与10m同条件验证_20261127"

files = [
    SAME / "UWLD_20261127_193539_710_tp1df88d8d_afb4_43f6_9438_9a097a8288b8" / "仿真结果.mat",
    SAME / "UWLD_20261127_193635_522_tp986e20fc_2190_47f1_b5dd_180e18e1f791" / "仿真结果.mat",
    P / "结果" / "UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38" / "仿真结果.mat",
    R / "动态散射阶段四短序列_20261129" / "结果" / "连续光场与统计.mat",
    SIX_F / "共同散射背景.npz",
    P / "数据集" / "UWLD-Sim-v0.1" / "labels.csv",
]
files += sorted((SIX_F / f"L{L}" / f"seed{s}.npz") for L in (0, 3, 6) for s in range(638000, 638005))
for study in ("10m新种子与失光重捕_20261128", "10m重捕后持续跟踪_20261128", "10m重捕定位改进_20261128"):
    files += sorted((R / study).glob("波动_*.mat"))
    files += [R / study / "协议.json", R / study / "frozen" / "案例路径_10m.txt"]
files += [R / "10m跟踪稳定性验证_20261127" / n for n in ("逐帧光心指令与功率.csv", "逐种子有效率与低功率.csv")]
files += [R / "10m新种子与失光重捕_20261128" / n for n in ("逐帧光心指令与功率.csv", "跟踪逐种子.csv", "失光重捕事件.csv")]
files += [R / "10m重捕后持续跟踪_20261128" / n for n in ("逐帧指令与接收功率.csv", "接收逐种子.csv", "持续重捕统计.csv",
                                                     "双光斑压力/逐帧指令与接收功率.csv", "双光斑压力/持续重捕统计.csv")]
files += [R / "10m重捕定位改进_20261128" / n for n in ("逐帧定位与功率.csv", "接收逐种子.csv", "重捕事件.csv")]
files += [R / "10m译码根因_20261128" / "四个深衰落帧.csv"]
files += [R / "UWLD-Sim光斑定位盲测_20261127_161346" / n for n in ("test_scores.csv", "test_summary.csv")]
for study in ("弱光跟踪验证_20261125", "弱光多帧捕获_20261126", "弱光捕获一致性_20261126", "弱光自适应捕获_20261126"):
    files += sorted((P / "结果" / study / "inputs").glob("seed*/仿真结果.mat"))
seen = []
for f in files:
    if f not in seen:
        seen.append(f)


def sha(p):
    h = hashlib.sha256()
    with p.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 22), b""):
            h.update(chunk)
    return h.hexdigest().upper()


with (HERE / "输入指纹.csv").open("w", newline="", encoding="utf-8-sig") as fh:
    w = csv.writer(fh, quoting=csv.QUOTE_ALL)
    w.writerow(["path", "bytes", "sha256"])
    for f in seen:
        assert f.is_file(), f
        w.writerow([str(f).replace("\\", "/"), f.stat().st_size, sha(f)])
print("inputs", len(seen), "total MiB", round(sum(f.stat().st_size for f in seen) / 2 ** 20, 1))
