"""Remove a test tree built by build_tree.py: junctions are removed with os.rmdir (link only, target
untouched) after checking the reparse attribute; the tree is deleted only after a scan finds no reparse
point left. usage: remove_tree.py <tree_dir>"""
import os
import shutil
import stat
import sys
from pathlib import Path

src = Path(r"E:/UWLD")
T = Path(sys.argv[1])
assert T.parent == Path(r"C:/Users/qq226/AppData/Local/Temp/aud/link"), T
links = ["结果", "研究/5m与10m同条件验证_20261127", "研究/动态散射阶段四短序列_20261129",
         "研究/10m通信工作区间_20261128"]
REPARSE = stat.FILE_ATTRIBUTE_REPARSE_POINT


def is_reparse(p):
    return bool(os.lstat(p).st_file_attributes & REPARSE)


targets = {l: sorted(os.listdir(src / l)) for l in links}
for l in links:
    p = T / l
    if os.path.lexists(p):
        assert is_reparse(p), f"{p} is not a junction; not touching it"
        os.rmdir(p)
        print("removed junction", l)
for l in links:
    assert sorted(os.listdir(src / l)) == targets[l], f"target changed: {l}"
print("targets unchanged:", {l: len(v) for l, v in targets.items()})
left = [p for p in T.rglob("*") if is_reparse(p)]
assert not left, left
shutil.rmtree(T)
print("deleted", T)
