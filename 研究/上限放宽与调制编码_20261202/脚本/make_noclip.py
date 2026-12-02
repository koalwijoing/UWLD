"""Test-only variant: DCO-OFDM without clipping, to separate clipping distortion from the LLR/theory check."""
from pathlib import Path

BS = chr(92)
here = Path(r"C:/Users/qq226/AppData/Local/Temp/aud/modem")
src = Path(r"E:/UWLD/uwld_imdd_waveform.m").read_bytes().decode("utf-8")
a = "        tx = max(0,min(2,raw(:)));"
assert src.count(a) == 1
(here / "noclip").mkdir(exist_ok=True)
(here / "noclip" / "uwld_imdd_waveform.m").write_bytes(src.replace(a, "        tx = raw(:);  % TEST ONLY: no clipping").encode("utf-8"))

t = (here / "modem_theory.m").read_text(encoding="utf-8")
reps = [
    ("function modem_theory()", "function modem_noclip()"),
    ("addpath('E:" + BS + "UWLD');",
     "addpath('E:" + BS + "UWLD'); addpath(fullfile(fileparts(mfilename('fullpath')),'noclip'),'-begin');\n"
     "assert(contains(which('uwld_imdd_waveform'),'noclip'));"),
    ('modes = ["OOK","4-PAM","8-PAM","2-PPM","4-PPM","8-PPM","16-PPM","DCO-OFDM","DCO-OFDM-16QAM"];',
     'modes = ["DCO-OFDM","DCO-OFDM-16QAM"];'),
    ("fprintf(['THEORY %-15s", "fprintf(['NOCLIP %-15s"),
    ("fprintf('THEORY all within tolerance %d" + BS + "n',allOk);", "fprintf('NOCLIP all within tolerance %d" + BS + "n',allOk);"),
    ("max(4e5,2000/target)", "max(4e5,5000/target)"),
]
for old, new in reps:
    assert t.count(old) == 1, old
    t = t.replace(old, new)
(here / "modem_noclip.m").write_text(t, encoding="utf-8", newline="\n")
print("written modem_noclip.m and noclip/uwld_imdd_waveform.m")
