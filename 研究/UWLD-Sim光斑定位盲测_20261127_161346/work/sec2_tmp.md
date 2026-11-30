## 2. 最小算例与失败路径（方案 §2）

全部夹具只读数据集与生产代码；脚本 [fixture_synthetic_tests.m](fixture_synthetic_tests.m)，数据 [结果/fixtures_axis_gauss.csv](结果/fixtures_axis_gauss.csv)、[结果/fixtures_coord_roundtrip.csv](结果/fixtures_coord_roundtrip.csv)、[结果/fixtures_background.csv](结果/fixtures_background.csv)、[结果/fixtures_dark_field_100frames.csv](结果/fixtures_dark_field_100frames.csv)、[结果/fixtures_compatibility.csv](结果/fixtures_compatibility.csv)、[结果/fixtures_load_path.csv](结果/fixtures_load_path.csv)、[结果/fixtures_failure_paths.csv](结果/fixtures_failure_paths.csv)；汇总 [结果/fixtures_summary.md](结果/fixtures_summary.md)。**合计 33/34 个判据通过**（唯一未过项见 2.1）。

### 2.1 偏轴高斯：误差方向、像素转换与行方向

合成 144×144 图（背景 12 e + 轴对齐高斯 + 固定种子高斯噪声），中心取非整数位置；无噪与加噪分别验证。误差单位 px（零基连续像素坐标）。

| 用例 | M1 | M2 | M3（ROI 6） | M3（ROI 9） |
| --- | ---: | ---: | ---: | ---: |
| 偏轴 [37.4, 91.7]，无噪 | 0.0297 | 0.0297 | **0.0000** | **0.0000** |
| 偏轴 [37.4, 91.7]，加噪 sd=4 e | 0.0290 | 0.0290 | 0.0055 | 0.0052 |
| 弱光 [120.3, 30.6]，A=80 e，加噪 | 0.1198 | 0.2246 | 0.0324 | 0.0325 |
| 弱光 [40.2, 110.8]，A=80 e，加噪 | 0.0523 | **1.0108** | 0.0063 | 0.0059 |

- 判据：有效且（无噪 <0.1 px、加噪 <1 px）。**15/16 通过**；唯一未过项是“弱光、下方”用例的 M2 = 1.0108 px，仅超出 1 px 判据 0.011 px——与主测试中 M2 在低信号档最弱（66.00%）的结论一致，属方法特性而非程序错误。
- **行方向符号**：下方−上方（真值行差 80.2 px）的四方法预测行差为 80.034 / 79.130 / 80.174 / 80.173 px，符号与量级正确。
- **坐标来回换算**（零基连续 ↔ 1 基索引 ↔ 物理 x_m/y_m）：16 个采样点最大残差 **3.55e-15 px**（判据 1e-8 px），说明像素转换与物理映射无系统性错误。

### 2.2 固定背景与暗场

- **常数图（全 0 e / 全 12 e）**：M1/M2/M3 均返回合法失败 `peak_below_threshold`，**8/8 通过**；不会把 NaN 中心当作成功。
- **暗场 100 帧**（12 e 背景 + 4 e 高斯读出噪声，固定种子；仅观察，不作实测误报率）：误报（返回“有效”中心）为 **M2 54/100、M3(ROI 6) 4/100、M3(ROI 9) 15/100**；M3 的失败原因覆盖 `fit_not_converged`、`invalid_parameters`、`peak_below_threshold`。M2 无连通域/拟合约束，暗场误报最多；该数字仅说明“低信噪比下全图阈值法的风险”，**不能**当实测误报率。

### 2.3 与生产 uwld_localize 的兼容性

用合成功率图 `image_w`（144 网格、24 mm 窗口）调用生产 `uwld_localize`（`noise_enabled=false`）得到 `out.image_e`，再用 `lsb_localize` 的 M1 在相同图像上定位，与生产 `out.estimates_m(2,:)` 对照：

| 图像形式 | 中心与生产差 | 背景差 | 稳健噪声差 | 阈值差 | 成功/失败 |
| --- | ---: | ---: | ---: | ---: | --- |
| double（`out.image_e`） | **0 px** | 0 e | 0 e | 0 e | 一致 |
| single（发布件读数） | 1.84e-9 px | 0 e | 0 e | 4.9e-13 e | 一致（仍有效） |

- 结论：`lsb_localize` 的 M1 与生产定位部分的**中心、背景、稳健噪声、阈值逐位一致**；转为 `single` 后中心变化 ≤2×10⁻⁹ px，不影响成功/失败与后续评分。
- 口径说明：生产 `uwld_localize` 的第二个输出“行”坐标也使用与列相同的升序 `x_m` 作为通用像素坐标（索引空间），因此兼容性对照在**索引空间**换算 `row0 = (est(2)-x_m(1))/pitch`；本盲测的 `row0` 仍按方案定义为图像行（向下增大），两者在评估中已统一到同一图像栅格。该函数从无噪功率图生成相机图并重抽噪声，不能直接用于已存相机帧，因此盲测必须复用它“定位部分”的独立实现。

### 2.4 加载与失败路径

- **训练序列 L6_seed638000**：3 个信号档 × 100 帧 × 4 方法 = **1,200 条预测**，每方法每档恰 100 项（违例 0），失败 0 条；中位耗时 M0 0.05 / M1 1.09 / M2 0.89 / M3 13.50 ms（M3 含拟合）。`mat_frame1` / `mat_dose1` 与文件/档位对应正确（数据集预检已逐项核对，加载夹具再次覆盖）。
- **失败路径（可达分支）**：常数图 → `peak_below_threshold`；拟合预算=1 迭代 → `fit_not_converged`；宽斑 σ=25 px → `invalid_parameters`；目标在图像外（仅噪声）→ `peak_below_threshold`。**4/4 通过**，失败条目不产出伪中心。
- **不可达分支说明**：冻结版 M3 使用有界 `lsqnonlin`（中心限制在 ROI 内、宽度 ∈[0.5, ROI 边长)），且 M1/M2 在峰值过阈值时连通域必非空，因此 `invalid_center` 与 `empty_mask` 是防御性分支，本批夹具未触发；报告中不把它们写成“已验证触发”。

