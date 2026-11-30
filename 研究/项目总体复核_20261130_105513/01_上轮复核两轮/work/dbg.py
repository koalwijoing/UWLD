# -*- coding: utf-8 -*-
import sys, os
sys.path.insert(0, r"E:\UWLD\研究\项目总体复核_20261130_105513\01_上轮复核两轮\work")
import importlib.util
spec = importlib.util.spec_from_file_location("ar", r"E:\UWLD\研究\项目总体复核_20261130_105513\01_上轮复核两轮\work\audit_rounds.py")
ar = importlib.util.module_from_spec(spec); spec.loader.exec_module(ar)
_, by = ar.read_csv(os.path.join(ar.RECV, "结果", "receiver_noise_by_seed.csv"))
_, by5 = ar.read_csv(os.path.join(ar.RECV, "receiver_noise_5m_by_seed.csv"))
bad = 0
for row in by + by5:
    a = int(ar.num(row["bit_noise_seed"])); b = 817001 + int(ar.num(row["receive_seed"]))
    c = int(ar.num(row["receive_seed"])); d = int(ar.num(row["wave_seed"])) + 1
    if a != b or c != d:
        bad += 1
        print(row["case_id"], "bit", row["bit_noise_seed"], a, b, "recv", row["receive_seed"], c, "wave+1", d)
print("bad rows", bad)
