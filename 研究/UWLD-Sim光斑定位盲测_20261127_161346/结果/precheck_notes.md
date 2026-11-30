# UWLD-Sim 光斑定位盲测 · 预检记录（precheck）

- 生成时间：2026-11-27 16:17:44
- 数据集：E:\UWLD\数据集\UWLD-Sim-v0.1
- MATLAB：25.1.0.2943329 (R2025a)（2025a）
- git HEAD：96c5d72763ed7c2f6861800ad1ea23fe478c9a76

## 规模（labels / manifest）

| 划分 | 干净帧数 | 带噪观测数 | 序列数 | 波动种子数 |
| --- | ---: | ---: | ---: | ---: |
| train | 900 | 2700 | 9 | 3 |
| validation | 300 | 900 | 3 | 1 |
| test | 300 | 900 | 3 | 1 |

## 坐标映射

- 像素间距 0.166666666667 mm（24 mm / 144），x_m 由 -0.0119166666667 m 到 0.0119166666667 m，y_m 递减。
- 物理 (0,0) → col0=71.500000000000、row0=71.500000000000（居中 144 网格为 [71.5,71.5]）。
- labels 真值坐标线性映射最大残差：col 5.68e-14 px，row 5.68e-14 px。

## 检查结果

- 检查项总数 **45**，通过 **45**，不通过 **0**。
- 逐项明细：[precheck_summary.csv](结果/precheck_summary.csv)；SHA256 逐文件：[dataset_sha_check.csv](结果/dataset_sha_check.csv)。