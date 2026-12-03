"""Rebuild the verified uwld_receiver_replay.m of the comm-settings change on top of the CODEX version.

usage: rebuild_replay.py <file>   (file holds the CODEX version; it is edited in place)

The edits are the uwld_receiver_replay.m part of 研究/通信设置_调制编码基带_20261203/脚本/replay_patch.py,
applied to the CODEX version (SHA256 7147E6A3...). The result must be 78A20A71... (commit_two.sh checks).
Every search string must occur exactly once, otherwise nothing is written."""
import hashlib
import sys
from pathlib import Path

CODEX = "7147E6A34F59CABAFE1F2D19325F3EF9B46815D9F19BD7BD2CDD96E0D8151905"
p = Path(sys.argv[1])
data = p.read_bytes()
assert hashlib.sha256(data).hexdigest().upper() == CODEX, "input is not the CODEX version"
src = (Path(__file__).resolve().parents[1] / "通信设置_调制编码基带_20261203" / "脚本" / "replay_patch.py")
code = src.read_text(encoding="utf-8")
code = code.split('patch(r"E:/UWLD/uwld_research_panel.m"')[0]
assert code.count('r"E:/UWLD/uwld_receiver_replay.m"') == 1
code = code.replace('r"E:/UWLD/uwld_receiver_replay.m"', repr(str(p)))
exec(compile(code, str(src), "exec"))
print("rebuilt", p.name, hashlib.sha256(p.read_bytes()).hexdigest().upper())
