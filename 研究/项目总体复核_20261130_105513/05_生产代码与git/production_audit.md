# 05 · 生产代码与 git 状态（Lead 复核）

复核时间：2026-11-30 11:00 前后。只读检查，未修改工程文件。

## git 状态
- HEAD：`96c5d72763ed7c2f6861800ad1ea23fe478c9a76`（2026-11-27 后未再提交）
- 工作区：**25 个已跟踪文件被修改**（1863 insertions / 794 deletions，涉及 uwld_app.m +1334/-…、uwld_wave.m、uwld_receiver_replay.m、uwld_scenario_scan.m 等），**49 个未跟踪条目**（其中 22 个新 .m + 参数/petzold_average_particle.csv + 26 个研究目录/文件）
- 提交历史仅 5 条，最后两条为 36dc8cd（基线）与 01e6809（整改合入）；11-27 之后的全部工作**没有任何 git 快照**
- .gitignore 已排除 /结果/ /缓存/ /数据集/ *.mat *.asv；因此研究目录中的 .mat（数 GB）不会进库，但研究目录本身（脚本/CSV/报告/图）为未跟踪状态

## 静态检查
- 对根目录 76 个 *.m 运行 MATLAB checkcode：**未发现语法/解析类错误**（启发式 0 条 syntax_error）；66 条 lint 提示分布在 21 个文件（明细 prod_checkcode.csv）
- 根目录代码中**未发现 addpath(genpath(...))**；research 下 14 个与生产同名的 .m 全部位于各目录的 @frozen/@ 子目录，属"冻结副本"设计，不会自动遮蔽生产函数（但若用户手动 genpath 会冲突，建议保持现状、勿递归 addpath）

## 审查意见整改状态（代码证据）
| 11-27 复核意见 | 现状 | 证据 |
| --- | --- | --- |
| 多场景扫描未使用界面输入 | **已修复** | uwld_app.m 组装 opts_s（距离/功率/孔径/束腰/响应度/耦合/噪声/FEC 阈值）传入 uwld_scenario_scan(options)；求解器内统一 cfg = uwld_receiver_settings(...) |
| 报告把 10 m "1"电平峰值当平均功率 | **已修复（口径层面）** | 新增 uwld_receiver_settings.m / uwld_ook_midpoint_ber.m；文档统一 "1"电平 P1 与比特平均；接收机与 BER 专项报告重算 0.40284 等 |
| BER 页面积比近似/10log10 dB/假"可用" | **已修复** | uwld_app.m 无面积比/10log10/dB 功率惩罚残留（仅 APD 增益参数）；大孔径显示"待积分"；LDPC 行显示"n/N 信息比特错误 · n/N 码字失败" |
| 标定日期字符串把默认值判为实测 | **已修复** | uwld_calibration.m 新增 valid_date()（年月日 + eomday 校验） |

## 需注意
- 11-27 验收时"六个整改文件与验收快照一致"的表述已不成立：今日仅 2/6 仍匹配（详见 04 外部审计），CHANGES.md 仍停在 11-27 旧哈希。
- 项目整改验收_20261128 的 83 项清单中 74 项指向生产源码，其中 15 项因 11-28/29 的后续修改已漂移——该验收报告是**旧版代码的快照**，不能代表当前工作区。
- 建议：立即 git commit + tag（如 `2026-11-30-sim-baseline`），把 frozen/研究目录与 datasets 的 SHA256 索引纳入版本化说明。
