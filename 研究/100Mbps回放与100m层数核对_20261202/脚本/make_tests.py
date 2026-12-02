"""Build test copies of the new replay files: force the chunked/streaming path and set the chunk size.
Production files use LF line ends. Every replacement must match exactly once."""
from pathlib import Path

root = Path(r"C:\Users\qq226\AppData\Local\Temp\aud\mbps")
prod = Path(r"E:\UWLD")
LF = chr(10)
edits = {
    "uwld_replay_ook.m": [("chunked = c.bits_per_frame>2e6;", "chunked = c.bits_per_frame>0;"),
                          ("if ~chunked" + LF + "    payloadIdx", "if true" + LF + "    payloadIdx"),
                          ("chunk = 2^20;", "chunk = CHUNK;")],
    "uwld_replay_ook_ldpc.m": [("if streamBits*M*A > 3e7", "if streamBits*M*A > 0"),
                               ("chunk = 2^20;", "chunk = CHUNK;")],
}
for label, chunk in [("t100", "100"), ("t50000", "50000"), ("t1M", "2^20")]:
    d = root / label
    d.mkdir(exist_ok=True)
    for name, reps in edits.items():
        text = (prod / name).read_bytes().decode("utf-8")
        assert chr(13) not in text, name
        for old, new in reps:
            assert text.count(old) == 1, (name, old, text.count(old))
            text = text.replace(old, new.replace("CHUNK", chunk))
        (d / name).write_bytes(text.encode("utf-8"))
    print(label, "written")
