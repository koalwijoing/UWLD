# UWLD-Sim v0.1 独立只读数据审计（共享任务 task-4）

- 审计人：data-auditor（独立于 Lead 的 MATLAB 预检，做交叉验证）
- 生成时间：2026-11-27 16:19:25（本机时区）
- 数据集：E:/UWLD/数据集/UWLD-Sim-v0.1（只读；审计期间未修改数据集任何文件，未运行 MATLAB）
- 运行环境：Python 3.12.14 / numpy 2.3.5 / pandas 3.0.1（仅标准库 + numpy/pandas）
- 脚本：work/aud_dataset_audit.py（可重复运行；22 个发布文件指纹重算 3.4 s，共 624,566,823 bytes）

## 结论摘要

- **核对项总数 166 项：PASS 166，FAIL 0。**
- 指纹：SHA256.csv 共 22 个条目（7 个文本/JSON + 15 个 MAT），逐项重算 sha256 与 bytes 全部一致；条目覆盖除 SHA256.csv 自身外的全部 22 个数据集文件，合计 624,566,823 bytes。
- 划分：labels 1500 帧（train/validation/test = 900/300/300），manifest 4500 观测（2700/900/900），序列 15 个（9/3/3），波动种子 5 个（3/1/1）；frame_id 1500 个唯一、observation_id 4500 个唯一，每帧恰 3 个观测（high/medium/low 各一）。
- 坐标映射：truth_col0 = 6000.0000000008422·truth_x_m + 71.5；truth_row0 = -6000.0000000008704·truth_y_m + 71.500000000000014（残差 max 5.826e-13 / 5.400e-13 px）；像素间距 0.1666666666666 mm/px；物理 (0,0) -> [71.5, 71.500000000000014] px（期望 [71.5, 71.5]）；truth_row0 == 143 - source_row_y_up0 逐行成立。
- 窗口功率：labels.window_power_w 极差 1.504e-18 W（相对 2.244e-14），均值 6.7033145862655308e-05 W，在 1e-15 W 容差内视为恒定。

## 方法与口径

- 指纹：按 SHA256.csv 逐行以 8 MiB 分块流式读取文件，单次 IO 同时计算 sha256、文件字节数、MAT 文件头/变量名扫描；未信任清单，均重新计算。
- 规模/关系：用 pandas 读取 labels.csv / manifest.csv / splits.csv / sequence_sources.csv，按 split 与 (level, wave_seed) 分组统计；逐帧检查 manifest 的 3 条观测覆盖 high/medium/low；labels 与 manifest 按 frame_id 对齐比较共享字段。
- 坐标映射：对 labels.csv 的 1500 个 (truth_x_m, truth_y_m) -> (truth_col0, truth_row0) 做普通最小二乘线性拟合；期望值由 metadata.json 的 comparison_grid/window_m 推得：斜率 ±144/0.024 = ±6000 px/m，截距 (144-1)/2 = 71.5 px，像素间距 0.024/144 m/px。
- 容差：时间 1e-12 s（validation.json 声明容差）；像素残差 1e-8 px（同上）；窗口功率极差 1e-15 W（同上）；几何斜率/截距容差 1e-6 px/m、1e-8 px（几何量应精确，远严于数据舍入）。
- 本审计为只读：所有文件以只读模式打开，输出仅写入 结果/audit_* 与 work/aud_*。

## 逐项结果

### 表结构（4 项，PASS 4，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | schema.labels_header | labels.csv | frame_id,split,level,wave_seed,frame0,time_… | frame_id,split,level,wave_seed,frame0,time_… | text | PASS |
| 2 | schema.manifest_header | manifest.csv | frame_id,split,level,wave_seed,frame0,time_… | frame_id,split,level,wave_seed,frame0,time_… | text | PASS |
| 3 | schema.labels_no_missing | labels.csv | 0 missing cells | 0 missing cells | cells | PASS |
| 4 | schema.manifest_no_missing | manifest.csv | 0 missing cells | 0 missing cells | cells | PASS |

### 指纹（SHA256.csv 全量重算）（48 项，PASS 48，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | fingerprint.bytes | README.md | 2988 | 2988 | bytes | PASS |
| 2 | fingerprint.sha256 | README.md | 9906e3939e1c2d6115acca4cde64cb98280eafef242… | 9906e3939e1c2d6115acca4cde64cb98280eafef242… | sha256 | PASS |
| 3 | fingerprint.bytes | labels.csv | 283263 | 283263 | bytes | PASS |
| 4 | fingerprint.sha256 | labels.csv | 8a52232aa0d911b374f3058c295131f20a613cca673… | 8a52232aa0d911b374f3058c295131f20a613cca673… | sha256 | PASS |
| 5 | fingerprint.bytes | manifest.csv | 866824 | 866824 | bytes | PASS |
| 6 | fingerprint.sha256 | manifest.csv | e190c32d5e7e3645b5a5c8abc9fdab4e1efa49f79e1… | e190c32d5e7e3645b5a5c8abc9fdab4e1efa49f79e1… | sha256 | PASS |
| 7 | fingerprint.bytes | metadata.json | 3093 | 3093 | bytes | PASS |
| 8 | fingerprint.sha256 | metadata.json | 87ed888c16fd7aeb5d7e9118fd6f3620846e553380d… | 87ed888c16fd7aeb5d7e9118fd6f3620846e553380d… | sha256 | PASS |
| 9 | fingerprint.bytes | sequence_sources.csv | 1181 | 1181 | bytes | PASS |
| 10 | fingerprint.sha256 | sequence_sources.csv | 1ca9dc131c768a930434005d922e9047932877372a6… | 1ca9dc131c768a930434005d922e9047932877372a6… | sha256 | PASS |
| 11 | fingerprint.bytes | splits.csv | 91 | 91 | bytes | PASS |
| 12 | fingerprint.sha256 | splits.csv | e3c377e9a9dcd5514dedb849eefad79ad3be5e0a7ed… | e3c377e9a9dcd5514dedb849eefad79ad3be5e0a7ed… | sha256 | PASS |
| 13 | fingerprint.bytes | validation.json | 719 | 719 | bytes | PASS |
| 14 | fingerprint.sha256 | validation.json | c0e1ac02e437527915e721dd8006ac5965b6576728a… | c0e1ac02e437527915e721dd8006ac5965b6576728a… | sha256 | PASS |
| 15 | fingerprint.bytes | sequences/L0_seed638000.mat | 41560576 | 41560576 | bytes | PASS |
| 16 | fingerprint.sha256 | sequences/L0_seed638000.mat | 20f66971a813f8e2aac918e780298771133099dee6b… | 20f66971a813f8e2aac918e780298771133099dee6b… | sha256 | PASS |
| 17 | fingerprint.bytes | sequences/L0_seed638001.mat | 41560576 | 41560576 | bytes | PASS |
| 18 | fingerprint.sha256 | sequences/L0_seed638001.mat | d1dd1fd6a9d5b42d4ac8a6bef9c786d37776abc0bef… | d1dd1fd6a9d5b42d4ac8a6bef9c786d37776abc0bef… | sha256 | PASS |
| 19 | fingerprint.bytes | sequences/L0_seed638002.mat | 41560576 | 41560576 | bytes | PASS |
| 20 | fingerprint.sha256 | sequences/L0_seed638002.mat | 2399d710715ea1193b7a2c2035115a13f7ee8cfa8eb… | 2399d710715ea1193b7a2c2035115a13f7ee8cfa8eb… | sha256 | PASS |
| 21 | fingerprint.bytes | sequences/L0_seed638003.mat | 41560584 | 41560584 | bytes | PASS |
| 22 | fingerprint.sha256 | sequences/L0_seed638003.mat | 78c9801a0a59f77ca6876509555437d159a8c221873… | 78c9801a0a59f77ca6876509555437d159a8c221873… | sha256 | PASS |
| 23 | fingerprint.bytes | sequences/L0_seed638004.mat | 41560576 | 41560576 | bytes | PASS |
| 24 | fingerprint.sha256 | sequences/L0_seed638004.mat | 7fbd4d1f079f2134040dc247074bd83dc65738d7784… | 7fbd4d1f079f2134040dc247074bd83dc65738d7784… | sha256 | PASS |
| 25 | fingerprint.bytes | sequences/L3_seed638000.mat | 41560576 | 41560576 | bytes | PASS |
| 26 | fingerprint.sha256 | sequences/L3_seed638000.mat | ca6aa94bbf59c30bde6eac8b54cb98fbc03bc7c2c98… | ca6aa94bbf59c30bde6eac8b54cb98fbc03bc7c2c98… | sha256 | PASS |
| 27 | fingerprint.bytes | sequences/L3_seed638001.mat | 41560576 | 41560576 | bytes | PASS |
| 28 | fingerprint.sha256 | sequences/L3_seed638001.mat | 0aad077a3b10ff7725ddee296590925f5b43526e7ca… | 0aad077a3b10ff7725ddee296590925f5b43526e7ca… | sha256 | PASS |
| 29 | fingerprint.bytes | sequences/L3_seed638002.mat | 41560576 | 41560576 | bytes | PASS |
| 30 | fingerprint.sha256 | sequences/L3_seed638002.mat | 51562e3255c4228ddd2ce0a04ca50ca02f5ae051fb4… | 51562e3255c4228ddd2ce0a04ca50ca02f5ae051fb4… | sha256 | PASS |
| 31 | fingerprint.bytes | sequences/L3_seed638003.mat | 41560584 | 41560584 | bytes | PASS |
| 32 | fingerprint.sha256 | sequences/L3_seed638003.mat | 1c4aa4cf5ecb9633c3b22f7d0a707a4399588505dfc… | 1c4aa4cf5ecb9633c3b22f7d0a707a4399588505dfc… | sha256 | PASS |
| 33 | fingerprint.bytes | sequences/L3_seed638004.mat | 41560576 | 41560576 | bytes | PASS |
| 34 | fingerprint.sha256 | sequences/L3_seed638004.mat | 5debc0325653ff663c288efa4720c5f9bd3de5a1419… | 5debc0325653ff663c288efa4720c5f9bd3de5a1419… | sha256 | PASS |
| 35 | fingerprint.bytes | sequences/L6_seed638000.mat | 41560576 | 41560576 | bytes | PASS |
| 36 | fingerprint.sha256 | sequences/L6_seed638000.mat | fab0b999295a6a42798c0f5da3bd05ffaea7daf50c4… | fab0b999295a6a42798c0f5da3bd05ffaea7daf50c4… | sha256 | PASS |
| 37 | fingerprint.bytes | sequences/L6_seed638001.mat | 41560576 | 41560576 | bytes | PASS |
| 38 | fingerprint.sha256 | sequences/L6_seed638001.mat | 30668a8d48a93965b330f167d5a32f1d181fc2a008f… | 30668a8d48a93965b330f167d5a32f1d181fc2a008f… | sha256 | PASS |
| 39 | fingerprint.bytes | sequences/L6_seed638002.mat | 41560576 | 41560576 | bytes | PASS |
| 40 | fingerprint.sha256 | sequences/L6_seed638002.mat | ae285f61f7e84f09a6dd1e5a57dc9e311ee5f695d7e… | ae285f61f7e84f09a6dd1e5a57dc9e311ee5f695d7e… | sha256 | PASS |
| 41 | fingerprint.bytes | sequences/L6_seed638003.mat | 41560584 | 41560584 | bytes | PASS |
| 42 | fingerprint.sha256 | sequences/L6_seed638003.mat | d800292697924f019a0c215dd51ea09c3b0d6c15150… | d800292697924f019a0c215dd51ea09c3b0d6c15150… | sha256 | PASS |
| 43 | fingerprint.bytes | sequences/L6_seed638004.mat | 41560576 | 41560576 | bytes | PASS |
| 44 | fingerprint.sha256 | sequences/L6_seed638004.mat | bd4cbce607de9e09e6b98ec6581e5560cf92eb8761b… | bd4cbce607de9e09e6b98ec6581e5560cf92eb8761b… | sha256 | PASS |
| 45 | fingerprint.listed_row_count | SHA256.csv entries | 22 | 22 | entries | PASS |
| 46 | fingerprint.listed_unique | SHA256.csv unique file entries | 22 | 22 | entries | PASS |
| 47 | fingerprint.file_set | listed files == all dataset files excep… | 22 files | covered=22 missing=0 extra=0 | files | PASS |
| 48 | fingerprint.total_bytes | sum of listed bytes | 624566823 | 624566823 | bytes | PASS |

### MAT 文件结构（补充）（1 项，PASS 1，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | mat.structure | sequences/*.mat (15) | 15/15 v7.3 HDF5 header + 4 expected variabl… | 15/15 valid | files | PASS |

### 划分规模（19 项，PASS 19，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | scale.labels_rows | labels.csv | 1500 | 1500 | frames | PASS |
| 2 | scale.manifest_rows | manifest.csv | 4500 | 4500 | observations | PASS |
| 3 | scale.labels_train | labels split=train | 900 | 900 | frames | PASS |
| 4 | scale.obs_train | manifest split=train | 2700 | 2700 | observations | PASS |
| 5 | scale.sequences_train | label sequences split=train | 9 | 9 | sequences | PASS |
| 6 | scale.seeds_train | wave seeds split=train | 3 | 3 | seeds | PASS |
| 7 | scale.labels_validation | labels split=validation | 300 | 300 | frames | PASS |
| 8 | scale.obs_validation | manifest split=validation | 900 | 900 | observations | PASS |
| 9 | scale.sequences_validation | label sequences split=validation | 3 | 3 | sequences | PASS |
| 10 | scale.seeds_validation | wave seeds split=validation | 1 | 1 | seeds | PASS |
| 11 | scale.labels_test | labels split=test | 300 | 300 | frames | PASS |
| 12 | scale.obs_test | manifest split=test | 900 | 900 | observations | PASS |
| 13 | scale.sequences_test | label sequences split=test | 3 | 3 | sequences | PASS |
| 14 | scale.seeds_test | wave seeds split=test | 1 | 1 | seeds | PASS |
| 15 | scale.sequences_total | distinct (level,wave_seed) | 15 | 15 | sequences | PASS |
| 16 | scale.seeds_total | distinct wave_seed | 5 | 5 | seeds | PASS |
| 17 | scale.levels | distinct level | 0,3,6 | 0,3,6 | levels | PASS |
| 18 | scale.labels_per_level | labels per level | 500,500,500 | 500,500,500 | frames | PASS |
| 19 | scale.labels_per_split_level | labels per (split,level) | train 300 each, val/test 100 each | train=300,300,300 | frames | PASS |

### 索引、划分与关系（22 项，PASS 22，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | relation.frame_id_unique | labels.frame_id | 1500 unique | 1500 unique / 1500 rows | ids | PASS |
| 2 | relation.observation_id_unique | manifest.observation_id | 4500 unique | 4500 unique / 4500 rows | ids | PASS |
| 3 | relation.frame_id_set_equal | labels frame set vs manifest frame set | 1500 == 1500 | labels=1500 manifest=1500 only_labels=0 onl… | frames | PASS |
| 4 | relation.manifest_per_frame | manifest rows per frame_id | exactly 3 | frames_with_3=1500/1500 | rows/frame | PASS |
| 5 | relation.dose_coverage | doses per frame_id | high+medium+low once each | frames_ok=1500/1500 | doses | PASS |
| 6 | relation.mat_dose1_mapping | manifest mat_dose1 vs dose | high->1, medium->2, low->3 | 0 rows | 1-based dos… | PASS |
| 7 | relation.mat_dose1_range | manifest mat_dose1 range | in {1,2,3} | 0 rows | index | PASS |
| 8 | relation.frame0_range | labels+manifest frame0 | 0..99 | labels bad=0 manifest bad=0 | index | PASS |
| 9 | relation.mat_frame1 | labels+manifest mat_frame1 | 1..100 and mat_frame1==frame0+1 | labels bad=0 manifest bad=0 | 1-based ind… | PASS |
| 10 | relation.time_s | labels+manifest time_s == 0.04*frame0 | max\|err\| <= 1e-12 s | max\|err\|=4.441e-16 s | s | PASS |
| 11 | relation.frames_per_sequence | labels frames per (level,wave_seed) | 100 each | min=100 max=100 n_sequences=15 | frames | PASS |
| 12 | relation.frame0_coverage | each sequence frame0 set | 0..99 complete | bad_sequences=0 | sequences | PASS |
| 13 | relation.seed_split_exclusive | each wave_seed belongs to exactly one s… | 5/5 seeds | labels ok=True manifest ok=True matches_spl… | seeds | PASS |
| 14 | relation.splits_csv_rows | splits.csv rows | 5 | 5 | rows | PASS |
| 15 | relation.seed_set_vs_splits | labels+manifest seeds == splits.csv see… | 638000,638001,638002,638003,638004 | 638000,638001,638002,638003,638004 | seeds | PASS |
| 16 | relation.split_values | distinct split | train,validation,test | test,train,validation | splits | PASS |
| 17 | relation.frame_id_format | labels frame_id format L{level}_seed{se… | 0 mismatches | 0 rows | text | PASS |
| 18 | relation.mat_file_mapping | labels mat_file == sequences/L{level}_s… | 0 mismatches | 0 rows | text | PASS |
| 19 | relation.observation_id_format | manifest observation_id == frame_id_dose | 0 mismatches | 0 rows | text | PASS |
| 20 | relation.labels_manifest_categorical | labels vs manifest shared categorical f… | 0 mismatches | 0 mismatches | rows | PASS |
| 21 | relation.labels_manifest_numeric | labels vs manifest shared float fields | max\|diff\| == 0 | max\|diff\|=0.000e+00 | mixed | PASS |
| 22 | relation.per_frame_truth_identical | truth coords across 3 doses per frame | spread == 0 | max spread=0.000e+00 | px | PASS |

### 坐标映射（19 项，PASS 19，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | coordinate.fit_col_slope | truth_col0 = a*truth_x_m + b slope a | 6000 px/m | 6000.0000000008422 | px/m | PASS |
| 2 | coordinate.fit_col_intercept | truth_col0 = a*truth_x_m + b intercept b | 71.5 px | 71.5 | px | PASS |
| 3 | coordinate.fit_row_slope | truth_row0 = c*truth_y_m + d slope c | -6000 px/m | -6000.0000000008704 | px/m | PASS |
| 4 | coordinate.fit_row_intercept | truth_row0 = c*truth_y_m + d intercept d | 71.5 px | 71.500000000000014 | px | PASS |
| 5 | coordinate.fit_col_residual_max | max \|truth_col0 - fit\| | <= 1e-08 px | 5.826e-13 px (rms 1.814e-13) | px | PASS |
| 6 | coordinate.fit_row_residual_max | max \|truth_row0 - fit\| | <= 1e-08 px | 5.400e-13 px (rms 1.828e-13) | px | PASS |
| 7 | coordinate.pixel_pitch_from_col | 1/\|a\| vs comparison_grid/window_m | 0.00016666666666666666 m/px | 1/\|a\|=0.00016666666666664327 m/px = 0.166… | m/px | PASS |
| 8 | coordinate.pixel_pitch_from_row | 1/\|c\| vs comparison_grid/window_m | 0.00016666666666666666 m/px | 1/\|c\|=0.00016666666666664248 m/px = 0.166… | m/px | PASS |
| 9 | coordinate.physical_origin | physical (0,0) -> [truth_col0, truth_ro… | [71.5, 71.5] px | [71.5, 71.500000000000014] px | px | PASS |
| 10 | coordinate.col_sign | sign of d(col0)/dx (x升序 -> 列增大) | positive | 6000.0000000008422 | px/m | PASS |
| 11 | coordinate.row_sign | sign of d(row0)/dy (y向上 -> 行减小) | negative | -6000.0000000008704 | px/m | PASS |
| 12 | coordinate.row0_relation | truth_row0 == (144-1) - source_row_y_up0 | max\|diff\| <= 1e-9 px | max\|diff\|=0.000e+00 px, exact_equal=1500/… | px | PASS |
| 13 | coordinate.col0_range | truth_col0 in [0,143] | 0 <= col0 <= 143 | 0 rows | px | PASS |
| 14 | coordinate.row0_range | truth_row0 in [0,143] | 0 <= row0 <= 143 | 0 rows | px | PASS |
| 15 | coordinate.source_row_range | source_row_y_up0 in [0,143] | 0 <= source_row_y_up0 <= 143 | 0 rows | px | PASS |
| 16 | coordinate.physical_window | \|x\|,\|y\| <= window_m/2 = 12 mm | inside 24 mm window | 0 rows | m | PASS |
| 17 | coordinate.finite | labels numeric columns finite | 0 non-finite | 0 non-finite values | cells | PASS |
| 18 | coordinate.col_formula | truth_col0 == 6000*x + 71.5 | max\|diff\| <= 1e-8 px | max\|diff\|=6.111e-13 px | px | PASS |
| 19 | coordinate.row_formula | truth_row0 == -6000*y + 71.5 | max\|diff\| <= 1e-8 px | max\|diff\|=6.111e-13 px | px | PASS |

### 窗口功率（3 项，PASS 3，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | window.constant | labels.window_power_w (1500 frames) | spread <= 1e-15 W | spread=1.504e-18 W rel=2.244e-14 unique_val… | W | PASS |
| 2 | window.physics_range | window_power_w vs input_power_w | 0 < P < 1e-03 W | min=6.703315e-05 W max=6.703315e-05 W mean=… | W | PASS |
| 3 | window.finite | labels.window_power_w finite | 0 non-finite | 0 non-finite | cells | PASS |

### metadata.json（23 项，PASS 23，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | metadata.release | metadata.release | UWLD-Sim-v0.1 | UWLD-Sim-v0.1 | text | PASS |
| 2 | metadata.data_type | metadata.data_type | simulated | simulated | text | PASS |
| 3 | metadata.matlab_release | metadata.matlab_release | 2025a | 2025a | text | PASS |
| 4 | metadata.window_m | source_config.window_m | 0.024 | 0.024 | m | PASS |
| 5 | metadata.frames | source_config.frames | 100 | 100 | frames | PASS |
| 6 | metadata.dt_s | source_config.dt_s | 0.040000000000000001 | 0.040000000000000001 | s | PASS |
| 7 | metadata.comparison_grid | source_config.comparison_grid | 144 | 144 | px | PASS |
| 8 | metadata.native_grid | source_config.native_grid | 288 (2x2 bin -> 144) | 288 (native/comparison=2) | px | PASS |
| 9 | metadata.distance_m | source_config.distance_m | 5 | 5 | m | PASS |
| 10 | metadata.wavelength_m | source_config.wavelength_m | 5.3200000000000005e-07 | 5.3200000000000005e-07 | m | PASS |
| 11 | metadata.layers | source_config.layers | 160 | 160 | layers | PASS |
| 12 | metadata.input_power_w | source_config.input_power_w | 0.001 | 0.001 | W | PASS |
| 13 | metadata.levels | source_config.levels | 0,3,6 | 0,3,6 | levels | PASS |
| 14 | metadata.wave_seeds | source_config.wave_seeds | 638000..638004 | 638000,638001,638002,638003,638004 | seeds | PASS |
| 15 | metadata.bootstrap | source_config.bootstrap_seed/count | 639600/12000 | 639600/12000 | n | PASS |
| 16 | metadata.camera_dose_order | camera.dose_order | high,medium,low | high,medium,low | text | PASS |
| 17 | metadata.camera_gains | camera.gain_e_per_w | 5e9,5e8,5e7 | 5e+09,5e+08,5e+07 | e/W | PASS |
| 18 | metadata.camera_background | camera.background_e_per_pixel | 12 | 12 | e/px | PASS |
| 19 | metadata.camera_read_noise | camera.gaussian_read_noise_sd_e | 4 | 4 | e | PASS |
| 20 | metadata.camera_noise_seed | camera.noise_seed | integer > 0 | 650671 | seed | PASS |
| 21 | metadata.hash_format | metadata declared sha256 fields | 6/6 are 64-hex | 6/6 are 64-hex | text | PASS |
| 22 | metadata.sequence_sources_field | metadata.sequence_sources | sequence_sources.csv | sequence_sources.csv | text | PASS |
| 23 | metadata.manifest_gain_consistency | manifest.gain_e_per_w vs metadata.camer… | 5e9/5e8/5e7 | high=5e+09; medium=5e+08; low=5e+07 | e/W | PASS |

### validation.json 自洽性（12 项，PASS 12，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | valjson.label_count | validation.json label_count vs labels.c… | 1500 | 1500 | frames | PASS |
| 2 | valjson.observation_count | validation.json observation_count vs ma… | 4500 | 4500 | observations | PASS |
| 3 | valjson.split_order | validation.json split_order | train,validation,test | train,validation,test | text | PASS |
| 4 | valjson.frame_counts | validation.json frame_counts vs labels … | 900,300,300 | 900,300,300 | frames | PASS |
| 5 | valjson.observation_counts | validation.json observation_counts vs m… | 2700,900,900 | 2700,900,900 | observations | PASS |
| 6 | valjson.sequence_count | validation.json sequence_count | 15 | 15 | sequences | PASS |
| 7 | valjson.tolerances | validation.json tolerances_m_px_w (m, p… | 1e-12,1e-8,1e-15 | 1e-12,1e-08,1e-15 | mixed | PASS |
| 8 | valjson.error_centroid | declared max_error_source_centroid_m <=… | <= 1e-12 m | 2.277e-18 m | m | PASS |
| 9 | valjson.error_pixel | declared max_error_source_pixel_coordin… | <= 1e-08 px | 2.842e-14 px | px | PASS |
| 10 | valjson.error_window_power | declared max_error_source_window_power_… | <= 1e-15 W | 3.930e-19 W | W | PASS |
| 11 | valjson.camera_roundoff_positive | max_camera_float32_roundoff_e | > 0 and <= 1e-3 e | 2.441e-04 e | e | PASS |
| 12 | valjson.per_sequence_readback | validation.json per_sequence_readback n… | non-empty text | clean last frame, high-dose first frame, al… | text | PASS |

### sequence_sources.csv（3 项，PASS 3，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | seqsrc.rows | sequence_sources.csv rows | 15 | 15 | rows | PASS |
| 2 | seqsrc.coverage | sequence_sources level/seed pairs == da… | 15/15 | src=15 dataset=15 missing=0 extra=0 | pairs | PASS |
| 3 | seqsrc.hash_format | sequence_sources npz sha256 format | 15/15 64-hex | 15/15 64-hex | text | PASS |

### README.md 声明交叉核对（12 项，PASS 12，FAIL 0）

| # | check | item | expected | actual | unit | pass |
|---|---|---|---|---|---|---|
| 1 | readme.distance | README distance 5 m | 5 m | 5 m | m | PASS |
| 2 | readme.wavelength | README wavelength 532 nm | 532 nm | 532 nm | nm | PASS |
| 3 | readme.frames | README 100 frames per sequence | 100 frames | 100 frames | frames | PASS |
| 4 | readme.fps | README 25 fps == 1/dt_s | 25 fps | 25 fps | fps | PASS |
| 5 | readme.image_pixels | README 144x144 pixels | 144x144 | 144x144 | px | PASS |
| 6 | readme.window | README window width 24 mm | 24 mm | 24 mm | mm | PASS |
| 7 | readme.sequence_count | README 15 sequences | 15 sequences | 15 sequences | sequences | PASS |
| 8 | readme.spot_count | README 1500 clean spots | 1500 | 1500 | spots | PASS |
| 9 | readme.obs_count | README 4500 camera observations | 4500 | 4500 | obs | PASS |
| 10 | readme.binning | README native grid 288 -> 2x2 bin -> 144 | 288 / 2x2 -> 144 | 288 / 2x2 -> 144 | px | PASS |
| 11 | readme.background | README background 12 e/px | 12 e/px | 12 e/px | e | PASS |
| 12 | readme.read_noise | README read noise 4 e | 4 e | 4 e | e | PASS |

## 不一致项与解释

未发现 FAIL 项（0 项）；逐项核对见 结果/audit_precheck.csv。

### 已核对但非缺陷的现象（说明）

1. README 中“x_m 单调递增，y_m 单调递减”描述的是坐标轴方向（列/行与物理轴的对应关系），不是质心随帧的时间轨迹。实测 15 条序列的质心时间轨迹均有振荡（相邻帧 dx 有正有负），而 col0-x 斜率 +6000 px/m、row0-y 斜率 -6000 px/m 严格成立，二者不矛盾。
2. MAT 文件是 MATLAB 7.3（HDF5，512 B user block，头部为 MATLAB 7.3 MAT-file,，offset 512 起为 HDF5 签名），不是 v5 MAT；README 的 matfile 示例可读 v7.3。本次只验证了文件头、HDF5 签名与 4 个期望变量名（clean_w/camera_e/truth_xy_m/truth_col_row0）在 15 个文件中各出现，未用 h5py（不在允许库内）读取数组维度/数值，数组级验证由 Lead 的 MATLAB 预检覆盖。
3. sequences/L*_seed638003.mat 大小为 41,560,584 B，比其余 41,560,576 B 多 8 B（HDF5 元数据差异）；SHA256.csv 已按实际大小/哈希登记且一致，无影响。
4. labels.window_power_w 有 16 个不同 double 值，极差 1.504e-18 W（相对 2.244e-14），属数值舍入，判为恒定。
5. validation/test 各只含 1 个波动种子（README 与 metadata.independent_split_unit=paired wave seed 明确），不是缺陷，但盲测比较时需注意验证/测试的独立波动实现数各只有 1。
6. SHA256.csv 按 README 说明不覆盖清单自身；清单 22 个条目恰好覆盖其余全部 22 个文件（7 文本/JSON + 15 MAT，含 sequences 子目录）。
7. 本机 PATH 中无 python，审计使用 DSH 运行时自带 Python 3.12.14；不影响只读审计结果。

## 无法独立验证的声明项

1. validation.json 的 all_observations_finite=true、max_camera_float32_roundoff_e、per_sequence_readback：需读取 MAT 数组数值；本次仅核对其与声明的容差自洽，未独立重读数值（无 h5py/MATLAB）。
2. metadata.json 中指向数据集外源文件的哈希（source_label_sha256、imported_config_sha256、scatter_sha256、builder/importer/camera_sha256）与 sequence_sources.csv 的 15 个 npz 源哈希：源文件不在数据集内，无法重算，仅核对格式（64-hex）与引用关系。
3. MAT 数组维度/类型/数值质心（144x144x100、144x144x100x3、100x2 等）：未用 h5py/未运行 MATLAB，留待 Lead 预检。
4. 噪声实现（同种子、帧号、剂量共享读出噪声；散粒噪声独立抽取）无法从发布文件独立验证。

## 复现命令

在 E:/UWLD/研究/UWLD-Sim光斑定位盲测_20261127_161346 下执行（本机 PATH 无 python 时用 DSH 运行时自带解释器）：

~~~bat
cd /d E:\UWLD\研究\UWLD-Sim光斑定位盲测_20261127_161346
C:\Users\qq226\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe work\aud_dataset_audit.py
~~~

## 输出文件

- 结果/audit_precheck.csv：逐项核对表（check,item,expected,actual,unit,pass,source）
- 结果/audit_sha256_recalc.csv：SHA256.csv 全部 22 个条目的重算明细
- 结果/audit_issues.csv：FAIL 明细（文件 + 行号 + 数值；本次为空表头）
- 结果/audit_precheck.md：本报告

---

*核对项 166 项，PASS 166，FAIL 0；生成于 2026-11-27 16:19:25。*
