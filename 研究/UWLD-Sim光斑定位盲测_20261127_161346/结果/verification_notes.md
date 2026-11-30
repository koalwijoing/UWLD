# 盲测结果独立复核说明（verify_localization_results）

- 复核人：Lead 独立脚本（外部复核人未在时间盒内交付，已记录）
- 生成：2026-11-27 16:42:22；MATLAB 25.1.0.2943329 (R2025a)
- 方法：只读 CSV，从 test_predictions + labels.csv 重算误差/成功标记，再从 test_scores 重算 64 行汇总与 96 行配对，并重算验证集选型 6 行；不调用 run_localization_benchmark 的汇总函数。
- 浮点判定：|复算-记录| ≤ 1e-12·max(|记录|,eps)（CSV 约 15 位有效数字）；整数/计数逐项精确；NaN 视为相等。

## 结果

- 检查项总数 **2024**，通过 **2024**，不通过 **0**。
- 分类：C1 行数/分组/唯一性；C2 逐帧误差与成功标记；C3 汇总 64 行；C4 配对 96 行；C5 验证集选型 6 行；C6 指纹与时间顺序。

## 不通过项

无。逐帧误差、汇总计数、配对差值与验证集选型均可由既有 CSV 独立复算；预测/评分文件未被后续修改（sha256 与指纹一致）；预测早于评分的时间顺序成立。

## 复现

在本轮目录运行：matlab -batch "addpath('E:/UWLD','-begin'); verify_localization_results"

明细：[结果/verification_summary.csv](verification_summary.csv)。