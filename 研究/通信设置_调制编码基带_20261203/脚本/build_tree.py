"""Regression test tree for the comm-settings change: a code copy, junctions (links only) to the data
folders the acceptance scripts read, and copies of the acceptance scripts. Outputs go to the copies.

usage: build_tree.py <code_dir> <tree_dir>
  code_dir: folder whose top-level *.m and 参数/ are tested (E:/UWLD for the change, or the
            before-change copy for comparison); tree_dir must not exist yet.
Remove a tree with remove_tree.py <tree_dir>."""
import _winapi
import hashlib
import os
import shutil
import stat
import sys
from pathlib import Path

project = Path(r"E:/UWLD")
code = Path(sys.argv[1])
T = Path(sys.argv[2])
links = ["结果", "研究/5m与10m同条件验证_20261127", "研究/动态散射阶段四短序列_20261129",
         "研究/10m通信工作区间_20261128"]
copies = ["研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_legacy.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_integration.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_gui.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/旧口径冻结输出.mat",
          "研究/verify_gui_20261127.m",
          "研究/10m滤波保护修复_20261128/verify_protected_receiver.m",
          "研究/逐帧调制编码回放_20261203/脚本/frame_check.m",
          "研究/逐帧调制编码回放_20261203/脚本/frame_gui.m",
          "研究/逐帧调制编码回放_20261203/脚本/frame_gui6f.m"]


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


assert not T.exists(), f"{T} exists; remove it with remove_tree.py first"
T.mkdir(parents=True)
(T / "缓存").mkdir()
for f in sorted(code.glob("*.m")):
    shutil.copy2(f, T / f.name)
shutil.copytree(code / "参数", T / "参数")
for l in links:
    link = T / l
    link.parent.mkdir(parents=True, exist_ok=True)
    _winapi.CreateJunction(str(project / l), str(link))
    assert os.lstat(link).st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT
for c in copies:
    (T / c).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(project / c, T / c)
mfiles = sorted(code.glob("*.m"))
same = all(sha(f) == sha(T / f.name) for f in mfiles)
print(f"{T.name}: {len(mfiles)} top-level .m from {code}, identical copies: {same}")
print("junctions:", ", ".join(f"{l} ({len(os.listdir(T / l))} entries)" for l in links))
print("script copies:", len(copies))
