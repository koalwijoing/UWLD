# -*- coding: utf-8 -*-
import os, hashlib
BASE = r"E:/UWLD/研究/阶段四配对功率矩独立验收_20261130"
def sha(p):
    h = hashlib.sha256(); h.update(open(p,"rb").read()); return h.hexdigest()
for rel in ["冻结协议.json", "相机协议.json"]:
    print(rel, "now:", sha(os.path.join(BASE, rel)))
print("-- 指纹文件 --")
for line in open(os.path.join(BASE,"输入指纹_运行前.csv"), encoding="utf-8-sig"):
    print(line.rstrip()[:200])
print("-- SHA256.csv 冻结协议/指纹行 --")
for line in open(os.path.join(BASE,"SHA256.csv"), encoding="utf-8-sig"):
    if "冻结协议" in line or "输入指纹" in line: print(line.rstrip()[:220])
print("-- 输入保护复核 相关行 --")
for line in open(os.path.join(BASE,"输入保护复核.csv"), encoding="utf-8-sig"):
    if "冻结协议" in line or "输入指纹" in line:
        print(line.rstrip()[:240])
