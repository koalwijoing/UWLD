# 最小算例与失败路径结果（方案 §2）

- 生成：2026-11-27 16:39:56；MATLAB 25.1.0.2943329 (R2025a)；只读数据集与生产代码
- 运行：在本轮目录执行 matlab -batch "addpath('E:/UWLD','-begin'); fixture_synthetic_tests"

## 判据与结果

| 夹具 | 判据 | 结果 |
| --- | --- | --- |
| 偏轴高斯 4 场景 × 4 方法 | 有效；无噪误差<0.1px、加噪<1px | 15/16 通过 |
| 坐标往返 16 点（零基↔1基↔物理） | 残差 ≤1e-8 px | 最大 3.55e-15 px |
| 固定背景（全 0 / 全 12 e） | 三方法全部 peak_below_threshold | 8/8 通过 |
| 暗场 100 帧（仅观察，不作实测误报率） | 记录误报 | M2 54/100、M3r6 4/100、M3r9 15/100 |
| 生产 uwld_localize 兼容性 | double 中心差 ≤1e-9px、背景/噪声/阈值一致 | 2/2 通过；double 中心差 0 px、single 差 1.84e-09 px |
| 训练序列加载 L6_seed638000 | 3 档×100 帧×4 法=1200 行、每格 100 行 | 1200 行、违例 0、失败 0 |
| 失败路径（可达分支） | peak_below_threshold / fit_not_converged / invalid_parameters 可复现且原因正确 | 4/4 通过 |

## 关键数值

- 偏轴_无噪：M1 0.0297、M2 0.0297、M3r6 0.0000、M3r9 0.0000 px 误差。
- 偏轴_加噪：M1 0.0290、M2 0.0290、M3r6 0.0055、M3r9 0.0052 px 误差。
- 偏轴_弱光_上：M1 0.1198、M2 0.2246、M3r6 0.0324、M3r9 0.0325 px 误差。
- 偏轴_弱光_下：M1 0.0523、M2 1.0108、M3r6 0.0063、M3r9 0.0059 px 误差。
- 行方向：下方−上方预测行差 [80.034 79.13 80.174 80.173] px（真值差 80.2），符号正确。
- 坐标往返最大残差 3.55e-15 px。
- 兼容性：double 中心差 0 px；背景差 0 e；稳健噪声差 0 e；阈值差 0 e；single 相对 double 中心差 1.84e-09 px。
- 加载路径：1200 行；M1/M3 中位耗时 1.09/13.50 ms（含读盘前的单帧调用）。

## 失败原因可达性说明

- 冻结版实现中可实测触发的失败原因只有 peak_below_threshold、fit_not_converged、invalid_parameters；空掩膜 empty_mask 与中心越界 invalid_center 是有界参数化下的防御性分支，本批夹具未触发，不应写成已验证。

## 数据文件

- fixtures_axis_gauss.csv、fixtures_coord_roundtrip.csv、fixtures_background.csv、fixtures_dark_field_100frames.csv、fixtures_compatibility.csv、fixtures_load_path.csv、fixtures_failure_paths.csv（均位于 结果/）。