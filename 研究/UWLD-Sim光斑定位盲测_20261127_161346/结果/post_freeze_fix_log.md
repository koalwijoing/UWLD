# 测试揭晓后的程序错误与更正记录（post-freeze fix log）

> 本文件按方案 §6「出错时怎么重跑」第 3 条记录：测试集揭晓后发现程序错误时，保留原结果、记录错误原因与更正版本，并说明是否影响已揭晓方法。**本文件在 test 预测与评分完成之后写入，不改变冻结协议，不改变任何测试数值。**

## 1. 时间线（以日志与文件指纹为证）

| 阶段 | 时间 | 关键产物 / 指纹 | 日志 |
| --- | --- | --- | --- |
| freeze（读取任何 test 图像之前） | 2026-11-27 16:23:10 | frozen_protocol.json sha256 = `6F9DDF0B03A0BC9324B0D60DA0827CBDE21DAD3EEC9B16B103F6F967980A6436`；冻结代码：driver `908572DC…A4A2F4`、helper `C901CF24…2471BE` | [run_freeze_20261127_162307.log](../日志/run_freeze_20261127_162307.log) |
| test 盲测推理 | 16:23:29–16:24:17 | test_predictions.csv 3600 行，sha256 = `C7DD9BA640E472440EE9A3498BF5763BA783D42378A7A140E1CF62437BF0C00A`；阶段内断言冻结协议与代码指纹一致通过 | [run_test_20261127_162329.log](../日志/run_test_20261127_162329.log) |
| score 评分（首次读取真值） | 16:25:24–16:25:35 | test_scores.csv 3600 行，sha256 = `DA72C23E369AF4A067CB33F6F91CB13FDEA1D41DAB7DCE223DD2F273F3AE8FC6`；阶段内断言预测指纹一致通过 | [run_score_20261127_162523.log](../日志/run_score_20261127_162523.log) |
| summary 首次失败 | 16:26:01 | 错误：`Sum(Sum.group_type=="all")` 对 table 单下标行索引非法 | [run_summary_20261127_162601.log](../日志/run_summary_20261127_162601.log) |
| summary 第二次失败 | 16:26:26 | 错误：`prow` 初始化 struct 末字段缺值（字段/值不成对） | [run_summary_20261127_162626.log](../日志/run_summary_20261127_162626.log) |
| summary 第三次失败（同一 struct 错误，修表后重跑） | 16:26:51 | 同一 `prow` 字段/值不成对 | [run_summary_20261127_162651.log](../日志/run_summary_20261127_162651.log) |
| summary 修复后成功 | 16:27:13 | test_summary.csv（64 行）与 paired_comparison.csv（96 行） | [run_summary_20261127_162713.log](../日志/run_summary_20261127_162713.log) |
| figures 首版 | 16:28:19 | 5 张图；图3/图4 标题用 TeX 解释器把文件名下划线排成下标且文字过长 | [run_figures_20261127_162734.log](../日志/run_figures_20261127_162734.log) |
| figures 修复后成功 | 16:30:16 | 5 张图重绘（Interpreter=none、短标题、去掉 sequences/ 前缀） | [run_figures_20261127_162934.log](../日志/run_figures_20261127_162934.log) |

## 2. 三处错误与更正

1. **phase_summary 表行索引**：`writetable(Sum(Sum.group_type=="all"),…)` 把逻辑向量当单下标，MATLAB 对 table 不允许；改为 `Sum(cond,:)`（3 处）。只影响汇总表的写出，不改任何计数。
2. **paired_comparison 的 struct 初始化**：`prow = struct(...,'n_B_only_success_le_1px')` 末尾少一个 `{}`，字段与值不成对；补 `,{}`。只影响配对表的写出。
3. **figures 标题排版**：MATLAB title 默认 TeX 解释器把 `L6_seed638004.mat` 的 `_` 排成下标，且三列图标题过长互相重叠；改为 `Interpreter='none'`、缩短标题（文件去 `sequences/` 前缀）、字号调小。只影响图面排版。

## 3. 影响范围判定

| 文件 | 是否受 post-freeze 修改影响 | 证据 |
| --- | --- | --- |
| test_predictions.csv | **否**（未重写） | sha256 仍等于预测指纹 `C7DD9BA6…C00A` |
| test_scores.csv | **否**（未重写） | sha256 仍等于评分指纹 `DA72C23E…8FC6` |
| lsb_localize.m（定位算法） | **否**（未修改） | sha256 `C901CF24…2471BE` 与冻结值一致 |
| run_localization_benchmark.m | 是（仅 phase_summary 与 phase_figures） | 冻结时 `908572DC…A4A2F4` → 当前 `952CAB2E…46F0F`；推理/评分函数（predict_rows、final_configs、phase_test、phase_score）未改动，test/score 阶段在修改前已用冻结版本完成并通过指纹断言 |
| test_summary.csv / paired_comparison.csv / 图3/图4 | 是（由修复后的汇总/绘图代码生成） | 均由既有 test_scores.csv 复算，未重新运行定位 |

**结论：错误位于汇总与绘图代码，不在推理或评分路径，方法性能数值与盲测流程不受影响，无需整批复算任何方法。** 若审核人要求，可仅重跑 `run_localization_benchmark('summary')` 与 `('figures')`（只读既有 CSV，不读 test 图像）复现全部汇总与图。

## 4. 当前文件指纹（2026-11-27 16:32 左右）

- run_localization_benchmark.m：`952CAB2EF72719AD644848FCA011F86CEFFFDAB4D665F07FD4C87F0AB00E46F0`
- lsb_localize.m：`C901CF24A0A7029C4377B7F5213F6F752876B7E00F594498450235EF852471BE`
- test_predictions.csv：`C7DD9BA640E472440EE9A3498BF5763BA783D42378A7A140E1CF62437BF0C00A`
- test_scores.csv：`DA72C23E369AF4A067CB33F6F91CB13FDEA1D41DAB7DCE223DD2F273F3AE8FC6`
- frozen_protocol.json：`6F9DDF0B03A0BC9324B0D60DA0827CBDE21DAD3EEC9B16B103F6F967980A6436`

最终全量指纹见 [SHA256.csv](../SHA256.csv)（报告定稿后生成）。
