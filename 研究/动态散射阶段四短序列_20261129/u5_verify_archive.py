from u5_statistics import ROOT, mat
import json
import numpy as np


def native(value):
    if isinstance(value, np.ndarray):
        return value.tolist()
    if isinstance(value, np.generic):
        return value.item()
    raise TypeError(type(value))


path = ROOT / "原始帧"
rel = []
for seed in (638000, 638001, 638002):
    p0 = None
    for frame in range(1, 21):
        run = mat(path / f"wave{seed}_frame{frame:03d}.mat")
        p = run["p"]
        assert p["wave_seed"] == seed and run["frame"] == frame
        assert int(p["packets"]) == 16384 and abs(run["t"] - (frame-1)/25) < 1e-15
        assert run["families"].tolist() == [656101, 656102, 656103]
        for ray in run["rays"]:
            rel.append(abs(ray["closure_rel"]))
            assert len(ray["first_flight_m"]) == int(p["packets"])
    if seed == 638000:
        (ROOT / "运行实参_波动638000.json").write_text(
            json.dumps(p, ensure_ascii=False, indent=2, default=native) + "\n", encoding="utf-8")
print(f"PASS 60 raw MATLAB snapshots, 180 ensembles, worst closure {max(rel):.9g}.")
