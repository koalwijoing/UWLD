"""Write 界面整理.diff (before-GUI -> after-GUI for the six files) and check that reversing it
on copies of the current files reproduces the recorded before-SHA256 of each file."""
import hashlib
import shutil
import subprocess
import tempfile
from pathlib import Path

repo = Path(r"E:/UWLD")
before_dir = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/gui/src_before")
out = repo / "研究" / "界面整理_20261202" / "界面整理.diff"
files = ["uwld_app.m", "uwld_receiver_replay.m", "uwld_link_panel.m", "uwld_research_panel.m",
         "uwld_parameter_help.m", "使用说明.md"]
expected_before = {
    "uwld_app.m": "DA3035C70F46C0E3D6CA1C2C0907DC5BCFEC4FE759A132FBF2E418A42DDB7706",
    "uwld_receiver_replay.m": "ACE73AE84FD0F23CD67ADBD65250B9534834F06A799109BC4CA560E902414778",
    "uwld_link_panel.m": "411201425096A74AE18E6D195402EA1F7D288C197A209A08A680AE9A2A6D065E",
    "uwld_research_panel.m": "AAA412461E5247849DAA058BF71DFC6EAA66E706FA727A821AC85D1D43C3B10F",
    "uwld_parameter_help.m": "9872BA34E3757C34B5C9D417286B11E1B4BCD924F961F6905D874FEE0C13173A",
    "使用说明.md": "466309645B5CF8D45B8ACC203BE5058ED4D359815623A0CA3BB6F3DCD3EADF6F",
}
sha = lambda b: hashlib.sha256(b).hexdigest().upper()

# The user guide had no saved copy: rebuild its before-state by undoing this task's five edits.
guide = (repo / "使用说明.md").read_bytes().decode("utf-8")
undo = [
    ("\n\n界面上只放参数名和单位。每个参数的含义、适用条件和公式在鼠标悬停提示和 **参数说明** 页中；只在某个开关打开时才用到的输入框（均匀漂移速度、对照孔径半径、NEE 方向数、物理噪声各项）在开关关闭时变灰。结果页的统计卡片也只显示主要数值，计算口径写在悬停提示里。", ""),
    ("「水体与散射」中「接收面束宽等派生量」的 **查看** 会列出横截面轴比", "信道派生量可查看横截面轴比"),
    ("「发射端 → 时变平台指向」点击 **载入 CSV…**，每行为", "「发射端 → 载入时变平台指向」使用 CSV，每行为"),
    ("| 计算静态时延与误码 |", "| 静态时延与链路误码 |"),
    ("勾选 **强制重算（不用缓存）**，再运行。", "勾选 **强制重算**，再运行。"),
    ("远距离时先在「信道 → 水体与散射」点击「接收面束宽等派生量」旁的 **查看**，再加大束腰或窗口；加大窗口时要同时加大网格（「波动采样」页会即时显示格距）。",
     "远距离时先用「信道派生量」查看束半径，再加大束腰或窗口；加大窗口时要同时加大网格。"),
]
for new, old in undo:
    assert guide.count(new) == 1, new[:40]
    guide = guide.replace(new, old)
guide_before = guide.encode("utf-8")
assert sha(guide_before) == expected_before["使用说明.md"], "rebuilt guide does not match the recorded before-state"

work = Path(tempfile.mkdtemp())
(work / "a").mkdir(); (work / "b").mkdir()
for f in files:
    src = guide_before if f == "使用说明.md" else (before_dir / f).read_bytes()
    assert sha(src) == expected_before[f], f
    (work / "a" / f).write_bytes(src)
    shutil.copy(repo / f, work / "b" / f)
parts = []
for f in files:
    r = subprocess.run(["diff", "-u", "--label", f"a/{f}", "--label", f"b/{f}", f"a/{f}", f"b/{f}"],
                       cwd=work, capture_output=True)
    assert r.returncode == 1, (f, r.stderr)
    parts.append(r.stdout)
patch = b"".join(parts)
assert b"\r" not in patch
out.write_bytes(patch)

# Reverse-apply on fresh copies of the current files and compare with the before-state.
check = Path(tempfile.mkdtemp())
for f in files:
    shutil.copy(repo / f, check / f)
r = subprocess.run(["patch", "-R", "-p1", "-s", "-i", str(out)], cwd=check, capture_output=True)
assert r.returncode == 0, r.stderr
ok = all(sha((check / f).read_bytes()) == expected_before[f] for f in files)
print(f"wrote {out.name}: {len(patch)} bytes, {patch.count(b'@@ ') // 2} hunks; reverse-apply reproduces all before-states: {ok}")
shutil.rmtree(work); shutil.rmtree(check)
