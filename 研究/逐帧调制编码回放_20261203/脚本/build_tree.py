"""Build the regression test tree T = current work-tree code, for running acceptance scripts whose
outputs must not land in the committed research records.

T contains: top-level *.m and 参数/ copied from E:/UWLD, an empty 缓存/, junctions (links only) to the
large data folders the scripts read, and copies of the acceptance scripts. Each script finds the
project root from its own location, so its root is T and its outputs go to the copies."""
import _winapi
import hashlib
import os
import shutil
import stat
from pathlib import Path

src = Path(r"E:/UWLD")
T = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/frame/T")
links = ["结果", "研究/5m与10m同条件验证_20261127", "研究/动态散射阶段四短序列_20261129",
         "研究/10m通信工作区间_20261128"]
copies = ["研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_legacy.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_integration.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/verify_comoving_gui.m",
          "研究/生产光晕与真值修正方案_20261201/接入验收/旧口径冻结输出.mat",
          "研究/verify_gui_20261127.m",
          "研究/10m滤波保护修复_20261128/verify_protected_receiver.m"]


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


assert not T.exists(), f"{T} exists; remove it with remove_tree.py first"
T.mkdir(parents=True)
(T / "缓存").mkdir()
for f in sorted(src.glob("*.m")):
    shutil.copy2(f, T / f.name)
shutil.copytree(src / "参数", T / "参数")
for l in links:
    link = T / l
    link.parent.mkdir(parents=True, exist_ok=True)
    _winapi.CreateJunction(str(src / l), str(link))
    assert os.lstat(link).st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT
for c in copies:
    (T / c).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src / c, T / c)
mfiles = sorted(src.glob("*.m"))
same = all(sha(f) == sha(T / f.name) for f in mfiles)
print(f"T: {len(mfiles)} top-level .m copied, identical to work tree: {same}")
print("junctions:", ", ".join(f"{l} ({len(os.listdir(T / l))} entries)" for l in links))
print("script copies:", len(copies))
