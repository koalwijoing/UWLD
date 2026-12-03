# UWLD 主工程变更说明

**日期：** 2026-11-27  
**操作人：** Claude Fable 5.2（代理）  
**任务编号：** 2026AFC0611

---

## 1. 变更背景

`E:/UWLD` 中 5 个 `.m` 文件与整改前冷备份 `E:/UWLD_代码审查_20261126/baseline/UWLD`
逐字节相同，整改版新增 `uwld_view_reference.m`。
本次将第二轮验收认可的 6 个文件合入主工程，使快捷方式 `UWLD.lnk` 启动的是验收版代码。

**合并前完整备份：** `E:/UWLD_合并前备份_20261127`（536 个文件，SHA256 逐一核对一致）

---

## 2. 文件改动（整改前 → 整改后 SHA256）

| 文件 | 整改前 SHA256 | 整改后 SHA256 | 类型 |
|------|--------------|--------------|------|
| `uwld_tracking.m` | A3E79BFB8DACE1276EF350C02A523A23D6EE2D53D216FDF83197ED3A192DA7CF | 78C6E1F1A858B7078F217677EF7F63C7BA0616065EFD9EEB0FD4BD61FC8AD6BE | 修改 |
| `uwld_current_replay_data.m` | 8B4AEB7F35AACB37FACEEFF930735533FF0DBAC2141B97CC229F20E7C35A9179 | A6181E4AAC3F81E0D3C664F64DB1B1782F9B6DBA686914F3D30ED929DDC50D72 | 修改 |
| `uwld_receiver_session.m` | 0DBBD9B38B7CA4884ABEF979955D1A2923A0366120ADD3444DB3CB899EAC2205 | FE34FBEB2503A1E2F572D1BEE9BDC1F2229CF29641B321756D873409C26BB877 | 修改 |
| `uwld_load_results.m` | 12102E3C5A6D6F4C663129981059DC30557D7F5CF13499B7FF14AC544597B488 | 7B9DA23B1131AB4AE8148344F77DC434C579F65475F643746417FC0D7DB594A5 | 修改 |
| `uwld_scatter.m` | 98A4CA1C8F1C98D7DB0EB5ADCFC3D07A8C4398E294809A82EA496F0B7202283F | BFD13E6EB1410908586CF1731D7F59856E37CACEE7441479C2608543F74168DB | 修改 |
| `uwld_view_reference.m` | （不存在） | 1E42EDF45C2E90CF078F6290F813553F8785D3034A20EF990CF439F03738FBB7 | 新增 |

来源：`E:/UWLD_代码审查_20261126/整改版/UWLD`，SHA256 与 `phase2/整改源码对照SHA256.csv` 逐项核对一致。

---

## 3. 新增研究入口

| 路径 | SHA256 | 说明 |
|------|--------|------|
| `研究/末端散射分层_frozen/terminal_scatter_experiment.m` | E38D7A5A00C4B333AB1B6E35FEC1DC0B8176DEB33FB5D5D39F0EA8F1BBE36935 | 含 accumarray 零贡献防护，10 m 光晕验收版，触发种子 798002 |
| `研究/末端散射分层_frozen/first_flight_strata.m` | C940453D99858A760116F168C89EB9C7B76A381B724761DCAE5508668B66256D | 首次碰撞分层辅助函数 |

---

## 4. 新增版本管理

- `E:/UWLD/.gitignore`：排除 `结果/`、`缓存/`、`数据集/`、`*.mat`、`*.asv`
- git 仓库已初始化，两次提交：
  - `36dc8cd`：合并前原样代码基线
  - `01e6809`：合入整改版 6 个文件
- 未修改任何审查或实验归档目录

---

## 5. 回归验收结果（2026-11-27，E:/UWLD，MATLAB R2025a 25.1.0.2943329）

| 验证函数 | 结论 |
|----------|------|
| `verify_import_and_ook('after')` | PASS — 含 archived Python case import |
| `verify_app_import()` | PASS — R2025a 主界面导入拒绝保留既有图像，5 m 归档回放 |
| `verify_scatter_origin()` | PASS — 旧偏移静默，新偏移拒绝，居中 MC/NEE 逐项一致 |

**10 m 旧回放（`verify_import_and_ook('after')` 内部）：**  
96 个共同帧，载荷 3,827,712 比特，  
固定光轴 / 上一帧 / 匀速预测误码数：**1,565,384 / 1,555,405 / 1,569,290**（与验收归档一致）

---

## 6. 未改动项

- 审查归档目录（`E:/UWLD_代码审查_20261126`、`E:/UWLD_第二轮技术验收_20261126` 等）均未修改
- `uwld_scatter.m` 不含首次碰撞分层；生产散射入口行为与整改版相同
- `uwld_build_dataset.m`、`uwld_localize.m`、`uwld_import_python.m` 等未改动文件保持不变

---

# 2026-12-02 运行速度优化

**操作人：** Claude Fable 5.2（代理）

波动传播按帧并行、散射 NEE 打分按块并行，都在线程池上运行；输出与改前逐位相同。验证与计时见 [运行速度优化报告](研究/运行速度优化_20261202/运行速度优化报告_20261202.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_wave.m` | E8648C197E922EA085FBEA03B5C0ABE4DCD8AC2B760DB8826F04EB7D02370DD3 | 1846207CC9354B6437AB1DE8BE32DD84354848036A4C3C7A378828CAA73251CC | 修改 |
| `uwld_scatter.m` | BEA488FF6FB1734DDE6D17775F91E2B55DB36B201237A0F124768907D8644E71 | 80A5B83BF7FF48D7AE3262DA8C022A3189E7F985B19F966AAECA139F5B1B74D6 | 修改 |
| `uwld_parallel_pool.m` | （不存在） | 8460506652D249BA6F8D02A86663BF02E1E33366CB3A5350EDD4DDE32F2477EF | 新增 |

- 环境变量 `UWLD_WORKERS=1` 强制串行，大于 1 时按该线程数新建线程池。
- 源码变动使波动与散射的缓存键改变：旧缓存不再命中，同一配置首次重跑会重新计算。
- 历史研究目录中记录的这两个文件的输入指纹会显示已变；输出逐位相同。
- 两个文件保持原来的 LF 行尾。生成脚本初版在 Windows 上把整个文件写成了 CRLF，已改回，上表为改回后的 SHA256。MATLAB 解析不受行尾影响，改回后又做了一次逐位冒烟回归（见报告第 3 节）。

# 2026-12-02 100 Mb/s 接收回放

**操作人：** Claude Fable 5.2（代理）

未编码与 LDPC 接收回放支持单帧超过 200 万比特（如 25 帧/s 下的 100 Mb/s）。原有范围内执行原代码，输出与改前逐位相同；超出时分段计算，与整段计算逐位相同。核对与计时见 [100 Mb/s 回放与 100 m 层数核对报告](研究/100Mbps回放与100m层数核对_20261202/100Mbps回放与100m层数核对报告_20261202.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_replay_ook.m` | B16F980F82284234E103487E124FA9E11DC83E7545714EBA9782C1AB85881AD2 | 1FA8D90A06F69D404238B9F5B3A8534CA061694502EDB30C9B7DBA13455360AC | 修改 |
| `uwld_replay_ook_ldpc.m` | 858C4F87B9A9B85CDF0C4577F82BA4222A3AF9018CAF26530B3AED9DE4615096 | D7ABECFE835CB38F0BDF9B766EC89E4BFDA8A3C3755C0565B66E49103DBCAFF6 | 修改 |

- `uwld_replay_ook.m`：删去单帧 200 万比特的断言。超出时由局部函数 `chunked_frame` 每段至多 2²⁰ 比特计算。
- `uwld_replay_ook_ldpc.m`：总载荷槽超过 3×10⁷ 时不再报错，由局部函数 `stream_ldpc` 按码字流式编码、分段算 LLR、逐码字译码。
- 100 Mb/s 下 LDPC 译码每个码字 27–76 ms；100 帧单孔径约 6,000 个码字，需 3–8 分钟。界面没有帧数上限或取消按钮，本次未改界面。

# 2026-12-02 上限放宽与调制编码

**操作人：** Claude Fable 5.2（代理）

距离、“1”电平发射功率与计算窗口的输入上限放宽，并新增接收面束半径检查。「分析工具 → 研究工具 → 调制与编码」可运行 OOK、M-PAM、M-PPM、DCO-OFDM 与未编码、RS、Turbo、LDPC 的组合。旧范围内的仿真输出与改前逐位相同。核对见 [上限放宽与调制编码报告](研究/上限放宽与调制编码_20261202/上限放宽与调制编码报告_20261202.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_run.m` | 2CF52FB6947C4E2F83AC58FE12E96426A55C147F4455B4073226CB56753B8AF4 | 5019EDE19332BA6A4F240F4F37C0A46EBF16A3C92A4BADC6348945F998245080 | 修改 |
| `uwld_parameter_help.m` | F243AC54E8E1F8A59CF384CF5D46E26A83E4E4CD88FB95FC5616CD178D3CEF3A | 9872BA34E3757C34B5C9D417286B11E1B4BCD924F961F6905D874FEE0C13173A | 修改 |
| `uwld_research_panel.m` | 64D4ED05724833CF27ED8593E8864B6F550E46A8E27AEBB181BFE6B87774F52B | AAA412461E5247849DAA058BF71DFC6EAA66E706FA727A821AC85D1D43C3B10F | 修改 |
| `uwld_imdd_waveform.m` | 43422251016EF18E9D916349A7A6491601A35A88383C152013147EF96E1845D9 | 78AFFCB191297F8A955560C3B8DD53DDE53F873E52AE961CAB2E8819CCEBE4AD | 修改 |
| `uwld_modem_codec.m` | C6E8D27903D8E18A009C2AF91B637CEAF3E46B686200A771D583D44E0A10EC94 | 1EC83233ACCD3D96F636BC1525CBE45469DC2CE9F58FF29491E263C0709192C9 | 修改 |
| `使用说明.md` | FBD82D9A733C445347FCDA33B89D519DCCCA8DE77246CA2A2AC4F701387F3CFF | 466309645B5CF8D45B8ACC203BE5058ED4D359815623A0CA3BB6F3DCD3EADF6F | 修改 |
| `uwld_modem_format.m` | （不存在） | 78210F789A26B806A737F80766B52AB88229C88ECC154072E6E8E365CC52E609 | 新增 |
| `uwld_modem_replay.m` | （不存在） | 7A25B248AB22CC7C82F40E5566CA82DA3CBE2F8860A688CB6AB41E37BBB3591B | 新增 |

- **改前状态：** `uwld_parameter_help.m` 的改前状态是已提交版本。其余文件的改前状态含 2026-12-01 已有的未提交工作，不是本次操作：
  - `uwld_run.m`、`使用说明.md`：随动光晕与弹道定位参考的接入。已提交版本的 SHA256 分别为 1D05C98FA0F0E80B8BBAB87CFDFF006BA5BB810E3FEDBAB736D2191C68811C10、F9DC2EFD8BDB55F7A71BCF26EE8A15F6EC7971E8BF3CE91F801A49D99049E191。
  - `uwld_research_panel.m`：「调制与编码」子页。已提交版本为 8D1FB26E1CDECA8687A90F3D346CA08A9C02B661EFCF309765270BCD0B05B5CA。
  - `uwld_imdd_waveform.m`、`uwld_modem_codec.m`：未跟踪的新文件。
  - 本节只记录本次改动，上述已有工作的验证不在本次范围内。
- **上限（`uwld_run.m` 的 `check_config`）：** `distance_m` 0.01–1000 m（原 100 m），`input_w` 1 nW–1000 W（原 1 W），`window_m` 2 mm–2 m（原 0.2 m）。网格仍不超过 576。
- **新检查：** 物理仿真模式下，接收面高斯束半径 w₀·√(1+(L/z_R)²) 超过半窗口时报错 `UWLD:BeamWindow`。
  - 界面默认的 0.8 mm 束腰、24 mm 窗口直接改成 100 m 会被拒绝。
  - 运行速度优化中两个 100 m 默认水体诊断脚本（`check_100m.m`、`scatter_check.m` 的 turbid100 算例）重跑时会报这个错误。正式研究算例不受影响。
- **调制与编码：**
  - `uwld_imdd_waveform.m` 推广到 4/8-PAM、2–16-PPM，并增加 16-QAM DCO-OFDM。已有方式的运算不变。
  - `uwld_modem_codec.m` 增加 RS(255,223) 硬判决译码。
  - 新增 `uwld_modem_format.m`（各方式的格式参数）与 `uwld_modem_replay.m`（回放入口）。改前子页调用的 `uwld_modem_replay` 不存在，点击运行即报错。
- **界面（`uwld_research_panel.m`）：**
  - 研究工具的子页组改放 1×1 网格。改前只占左下角 250 像素见方，「案例研究」页也随之变小。
  - 下拉框加入新方式与 RS，信息块上限 64 → 1000，运行时显示进度，状态栏显示线路速率与噪声带宽倍数。
  - 统计表改用文本显示，种子显示整数。
- 所有改动文件保持 LF 行尾。新结果的源码指纹（`uwld_version_stamp` 中的 `uwld_run` 一项）随之改变。

# 2026-12-01 5 m 随动光晕与弹道定位参考（2026-12-03 入库）

**来源：** 2026-12-01 已在工作区中的未提交改动，不是本代理所写。它按 [生产光晕与真值修改方案](研究/生产光晕与真值修正方案_20261201/生产光晕与真值修改方案_20261201.md) 接入生产代码，接入时的验收见 [5 m 随动光晕接入验收](研究/生产光晕与真值修正方案_20261201/接入验收/5m随动光晕接入验收.md)。入库前，本代理把它与 2026-12-02 的各批改动分开，并在只含这一批改动的代码上重跑了验收。

新运行的 5 m 物理仿真让平均散射光晕随弹道光斑质心逐帧平移，光斑定位与对准误差以弹道质心为参考。其他距离、解析预览和缺少这两个字段的旧结果仍用固定光晕与联合质心。脚本可用 `halo_motion`（`auto`、`fixed`、`comoving`）和 `truth_reference`（`auto`、`joint`、`ballistic`）指定。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_camera_model.m` | （不存在） | 44AEF3A10AA4970683634475D74D5A6B9F3ADEBC8DE32D17F50FA1375FC68826 | 新增 |
| `uwld_halo_frame.m` | （不存在） | B5F4A83A4D55BF0A87F555ECCD50B72DF77B4181A845D18D31FEA275A60A54FE | 新增 |
| `uwld_run.m` | 67CE2B4729017635F121B3D9C7119B330A581DB0A5753775ACB547F8023259E3 | 5019EDE19332BA6A4F240F4F37C0A46EBF16A3C92A4BADC6348945F998245080 | 修改 |
| `uwld_defaults.m` | BF0D99356F2E39C993F4DF9603BA405493C705653890FCF1701EC2FEFD0DAAE4 | D476E6039133363141D3D7EF8E4F00DDB8283C8DD6A9DED1687F8818A5ECE7D6 | 修改 |
| `uwld_version_stamp.m` | B13865613D29D340379B3A9A1E03C11396B47C06D7917E2A37E99EF5CA2B1244 | 231DAF11F4674AF7D9CEB3036053912C1EB4D30FABEACE9793FAFA2CD1D37487 | 修改 |
| `uwld_load_results.m` | 356BAA7167E19C2ED64978164ACD5DF5D3C3987A182DAABD85773AD4685247B4 | 1EC2DC08B87D1389FEDBAADC4D027092A0BE9F88548AF3D9C9C16B6CC691827E | 修改 |
| `uwld_import_python.m` | B4AF071E5206436A1C7E823873163BAEEA14F90744CF01138061D0FB6CC289CA | 226F6E6839AD67A62C4306FEA678E4B243CEEC060B7AF7344AB941549C2E1FB5 | 修改 |
| `uwld_tracking.m` | 78C6E1F1A858B7078F217677EF7F63C7BA0616065EFD9EEB0FD4BD61FC8AD6BE | 7474BFF07D6013F6635DC020BA9D66808A9A27A11CA0031CDB7F565DB96956C5 | 修改 |
| `uwld_view_reference.m` | 1E42EDF45C2E90CF078F6290F813553F8785D3034A20EF990CF439F03738FBB7 | 398192AE53F5119A84C393649390C38E22F1A6418AF5B4C71A8DB4EFC29243F4 | 修改 |
| `uwld_centered_aperture_power.m` | B3F0B028BA39AC366D148D64A89C63C8E99FF61C2A6E63CB1DE6DEF68AAC2D76 | 4E89C99ADCB684C446580546C337A0882B4A9DCA59E833487B086D7E2B2A9D51 | 修改 |
| `uwld_compare_tracking.m` | 37818D95ED017276474749243BF38E1F21BD2EC34C21E516A047B8CFEAEFF852 | 8D7E962293E6A36876B685A715AFE267C6C53086C571435021D91A1576FF1D55 | 修改 |
| `uwld_guarded_scores.m` | 88E94B232CB62639AE1825FA9CE2E893FCA87EEF529B24CE6751F7A0AB467B8C | 0D7FEA9F950995CA1C9D850FBBE0765F7803523D42FD7B943CB9EF75AD341BA4 | 修改 |
| `uwld_protected_receiver_stream.m` | 2546229F040656545B9FB64CAD59867D813C3E05F60DDD6A3987FF95E8E8D381 | F034358FAA8B5CF6CF3D125F14A79539F4F5D9CDE290D29CDC58538C295B928C | 修改 |
| `uwld_export_dataset.m` | E5A7300A99D98B05D775DB42FE8280155582E4F79CF3368D3E5621344B5AE19D | 95033700CAED62395EDBFC8AB621617FDF06672B1B9414177FB25CF67D5C215A | 修改 |
| `uwld_app.m` | FE357CB1DBA7CC3CEC01692DF20CA8F6870D506562D456F6CCE72F8ED92476B5 | DA3035C70F46C0E3D6CA1C2C0907DC5BCFEC4FE759A132FBF2E418A42DDB7706 | 修改 |
| `使用说明.md` | 140512D874613001A672B01373C8B2149D4D37E8718F2C318A11AB6E9403C1C6 | 466309645B5CF8D45B8ACC203BE5058ED4D359815623A0CA3BB6F3DCD3EADF6F | 修改 |

- **改前状态：** 提交 54827b9 中的版本，已含 12-02 的各批改动。
- **结果与指纹：** 新运行的 5 m 物理仿真结果与改前不同（光晕位置、散射孔径功率、定位参考）。散射缓存键不受这两个口径影响。`uwld_version_stamp` 增加 `uwld_camera_model`、`uwld_halo_frame` 两项，新结果的源码指纹随之改变。
- **入库前重跑（2026-12-03）：** 在只含这一批改动的代码上（54827b9 加本批文件，导出到临时目录）运行，全部通过：
  - `接入验收/` 的三个脚本：旧口径输出与 12-01 冻结记录逐项相同，10 m 历史回放 96 帧、3,827,712 比特、误码 1,565,384 / 1,555,405 / 1,569,290；60 个归档光场的独立双线性对照最大差 3.74×10⁻²³ W，最低保留比例 98.50%；5 m 端到端与界面检查通过。
  - `研究/verify_gui_20261127.m` 历史界面回归通过。
  - 10 m 湍流、100 m 深海静态、5 m 解析预览三个算例与改前代码对比：口径为固定光晕与联合质心，输出除新增的两个参数字段外逐位相同。
- **研究目录：** `研究/生产光晕与真值修正方案_20261201/` 一并入库。`接入验收/旧口径冻结输出.mat`（2.4 MB）按 .gitignore 留在本地，旧口径对照要用它。`接入验收/SHA256.csv`（12-01 10:09）没有列入 `历史GUI独立回归.log`（10:08）和 `附加历史入口回归.log`（10:06）。

# 2026-12-02 界面整理

**操作人：** Claude Fable 5.2（代理）

各页只留参数名、单位和结果数值，说明句移到悬停提示和「参数说明」页；依赖开关的输入框随开关变灰；结果卡片改为短数值与表格；约 20 条参数说明改写成白话。仿真输入与计算代码不变。核对与改前改后截图见 [界面整理报告](研究/界面整理_20261202/界面整理报告_20261202.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_app.m` | DA3035C70F46C0E3D6CA1C2C0907DC5BCFEC4FE759A132FBF2E418A42DDB7706 | E074BF3FC42B7A6C812874AF11AD4AB78BE7C07A5F3B8ECD7302CD3BFCAAFA3B | 修改 |
| `uwld_receiver_replay.m` | ACE73AE84FD0F23CD67ADBD65250B9534834F06A799109BC4CA560E902414778 | 1DC53969E5FFC4719B064F1863C7D9F14FA36EE2795A0E7EA425941D33D682C0 | 修改 |
| `uwld_link_panel.m` | 411201425096A74AE18E6D195402EA1F7D288C197A209A08A680AE9A2A6D065E | F788A96EFE3000F2BA41E6258C13B8EB8CE51EDD493C34264E5A382B8D36F3D7 | 修改 |
| `uwld_research_panel.m` | AAA412461E5247849DAA058BF71DFC6EAA66E706FA727A821AC85D1D43C3B10F | C2E413E0E772365DB12ED9B3B4C89F30313378CF0B392282A4175D890E1555E1 | 修改 |
| `uwld_parameter_help.m` | 9872BA34E3757C34B5C9D417286B11E1B4BCD924F961F6905D874FEE0C13173A | A2D4FEB2FF342DFA2B8E31BFC8DD3FD741C6BD0FCE7E95D57CB69289547DBF51 | 修改 |
| `使用说明.md` | 466309645B5CF8D45B8ACC203BE5058ED4D359815623A0CA3BB6F3DCD3EADF6F | E5CFD4409879193BFFA1C8346F364EE4F83E93AC4752BBEE3E0D199EE8728E67 | 修改 |

- **改前状态：** 各文件的改前状态即上一节入库后的版本：`uwld_receiver_replay.m`、`uwld_link_panel.m`、`uwld_research_panel.m`、`uwld_parameter_help.m` 来自 54827b9 及更早的提交，`uwld_app.m`、`使用说明.md` 含上一节的随动光晕接入。本次改写的光斑与功率概要文字就建立在随动光晕接入之上，所以两批按先后顺序提交。
- **仿真输入不变：** 默认值与改动 15 个参数后，改前与改后界面收集到的参数结构逐项相同。`uwld_version_stamp` 不记录界面文件，新结果的源码指纹不受影响。
- **控件名称：** 部分按钮与参数名改了（如“载入时变平台指向”→“时变平台指向 · 载入 CSV…”，“静态时延与链路误码”→“计算静态时延与误码”）。所有控件的 Tag 和各页标签标题不变，按 Tag 查找控件的脚本不受影响；历史脚本按文字查找的按钮（“▶ 运行多场景扫描”“▶ 计算所有方案”“功率-BER 曲线扫描”“▶ 计算湍流统计”“载入结果”“导出结果”）都没有改名。
- **已有的验收失败：** `研究/各向异性与Málaga验收_20261128/verify_ui.m` 第 34 行在改前、改后界面都失败：该算例样本闪烁指数 0.004471 低于 11-28 整改后加入的 Málaga 搜索下限 0.0708。脚本早于这条下限，没有改。

# 2026-12-03 逐帧衰落下的调制与编码回放

**操作人：** Claude Fable 5.2（代理）

「仿真结果 → 接收波形回放」新增「调制与编码」页签：在当前案例的逐帧信道上回放 OOK、4/8-PAM、2–16-PPM、DCO-OFDM（4/16-QAM）× 未编码、RS(255,223)、Turbo 1/3、DVB-S2 LDPC 1/2，给出所选孔径下四种对准方法的译码前后误码率和含错信息块数。每帧的信道由该帧孔径收到的弹道光（零时延）和散射光（按静态 MC 到达时延展开）组成，湍流衰落、对准误差和散射时延扩展都进入统计。光学仿真、缓存和原有页签不变。核对见 [逐帧调制编码回放报告](研究/逐帧调制编码回放_20261203/逐帧调制编码回放报告_20261203.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_replay_modem.m` | （不存在） | 02CCF03F189F9235EFC27D3583283A9783C6AFE3F761B3B24C1F9073628CC0AE | 新增 |
| `uwld_replay_channel.m` | （不存在） | F85E438BAEA32A8C5F8C7367EA11988A145B64AC59E7C7137BB5591EDE14A07E | 新增 |
| `uwld_receiver_replay.m` | 1DC53969E5FFC4719B064F1863C7D9F14FA36EE2795A0E7EA425941D33D682C0 | F92D4CE0252E84C66B6AF8DDE41444EBD7870844374BB20744C07DDA7985479E | 修改 |
| `uwld_research_panel.m` | C2E413E0E772365DB12ED9B3B4C89F30313378CF0B392282A4175D890E1555E1 | AEB03642BD27F29EB98B456AC8129A9FBFCFFAB6634A5C9C2FB1B9D6A62E0367 | 修改 |
| `使用说明.md` | E5CFD4409879193BFFA1C8346F364EE4F83E93AC4752BBEE3E0D199EE8728E67 | D79569AEA184E5ACFCE75920D53C6C4BD7D38B067E43F7934E29BF1BFE963100 | 修改 |

- **与静态调制页一致：** 新回放调用与「研究工具 → 调制与编码」相同的成形、噪声折算和编解码代码。只有一帧且信道恒定时，两者的误码数逐位相同（214/214 种组合，含 2–34 个抽头的多径信道）。
- **约定：** 每个有效帧独立发送设定数目的信息块，块数不超过一帧时长内能传的码块数；接收端已知每帧信道，不计导频开销；四种对准方法共用同一组信息位和噪声（种子 671281 + 波动种子）。
- **没有改的部分：** `uwld_current_replay_data.m`、`uwld_protected_receiver_stream.m` 的输出字段不变（随动光晕接入验收用冻结输出逐字段比较）；滤波保护的弹道光、散射光拆分在 `uwld_replay_channel.m` 中按同样方式重新积分，并核对两部分之和与原回放功率逐位相同。`uwld_version_stamp` 不记录调制编码回放文件，新结果的源码指纹不变。

# 2026-12-03 接收回放按需计算 OOK、光斑播放改用定时器（CODEX，按用户要求）

**操作人：** CODEX（用户要求）。代码单独提交，在下一节之前；Claude Fable 5.2 的核对与本说明随下一节的提交入库。

- `uwld_receiver_session.m`：新增 `ComputeOOK` 选项（默认开），关闭时只准备相机帧与孔径功率。
- `uwld_receiver_replay.m`：每帧比特数 × 方法帧数 × 孔径数不超过 3.2×10⁷ 时载入后照常自动算 OOK；更大的算例（如 100 Mb/s）先显示相机与功率，统计表的 OOK 列为“—”，点「计算 OOK」后逐比特回放。LDPC 与调制编码页签改用页面保存的接收机设置。
- `uwld_app.m`：光斑与功率页的「播放」由 `pause` 循环改为定时器，切页、切结果、开始仿真时停止；进入接收回放前显示“正在准备相机帧和接收功率…”。
- **核对：** 1 Mb/s 算例载入时照常自动算 OOK；100 Mb/s 算例按下按钮后 1.2 s 算完，全段 BER 与直接调用 `uwld_replay_ook` 相同（`研究/通信设置_调制编码基带_20261203/脚本/codex_ook_check.m`）。已有验收 8 项在含这批改动的代码上都通过（见下一节报告第 2 节）。

# 2026-12-03 通信设置：调制方式、纠错编码与 OFDM 基带参数进入案例

**操作人：** Claude Fable 5.2（代理）

「仿真设置 → 通信与噪声」新增「调制与编码」卡：调制方式、纠错编码、净信息速率与 DCO-OFDM 的子载波点数、循环前缀、直流偏置，随案例保存，不进入光学仿真和缓存；卡片底部即时显示线路速率、采样率与噪声带宽倍数。两个调制编码回放页从案例取初值，OFDM 参数取自案例。默认设置下结果与改前逐位相同。核对见 [通信设置报告](研究/通信设置_调制编码基带_20261203/通信设置报告_20261203.md)。

| 文件 | 改前 SHA256 | 改后 SHA256 | 类型 |
|------|------|------|------|
| `uwld_link_settings.m` | （不存在） | 8B8D30EBAA20837B85183739B1A06A5183942E06EF7FBB3D9FBE850C23299BD9 | 新增 |
| `uwld_defaults.m` | D476E6039133363141D3D7EF8E4F00DDB8283C8DD6A9DED1687F8818A5ECE7D6 | A3D8D9D6A5FAE0A84C993FF631F3450589CFB30125339B115B26DC8155E77F5C | 修改 |
| `uwld_modem_format.m` | 78210F789A26B806A737F80766B52AB88229C88ECC154072E6E8E365CC52E609 | D67F6B308B3C93B3FE939B84ACA0C33EFEEDD968D4FFC63858C01E46300B46BB | 修改 |
| `uwld_imdd_waveform.m` | 78AFFCB191297F8A955560C3B8DD53DDE53F873E52AE961CAB2E8819CCEBE4AD | 3138FB8FD334DCEE8EA2F6DE8745FE217860900E2BB09247565B21D1EBA3A96F | 修改 |
| `uwld_modem_replay.m` | 7A25B248AB22CC7C82F40E5566CA82DA3CBE2F8860A688CB6AB41E37BBB3591B | 5201A70292AB3DBAE29A2CB0A001F4FDB8B86A80C17EA8B7706E826C4589AC0D | 修改 |
| `uwld_replay_modem.m` | 02CCF03F189F9235EFC27D3583283A9783C6AFE3F761B3B24C1F9073628CC0AE | 68F1A5CF657DD67DDD9D911355224AA3764177BE05EF1219E6FB56E11F28C7D1 | 修改 |
| `uwld_run.m` | 5019EDE19332BA6A4F240F4F37C0A46EBF16A3C92A4BADC6348945F998245080 | 4832CD2EAC15F7302326F473F94F293E3F793A2744725872F376CB0D0FE2377A | 修改 |
| `uwld_app.m` | E074BF3FC42B7A6C812874AF11AD4AB78BE7C07A5F3B8ECD7302CD3BFCAAFA3B | B181E58A2E6501017D6C1D4D3F87E9F6F0184A5B21921477AAF405DBAE54C22D | 修改（含上一节） |
| `uwld_receiver_replay.m` | F92D4CE0252E84C66B6AF8DDE41444EBD7870844374BB20744C07DDA7985479E | 78A20A71E4C857FAC0902BEC41F31B1F14CC030BBFBDBD94352B46A0647C90A3 | 修改（含上一节） |
| `uwld_receiver_session.m` | 9F3C8C75BBF3BFCF376DB77C5CEA81EF414E875FBE16BA375A96661C9F2E191A | 2EF7832303DC0667B9BFAE942AA779FB00571B0B4AC4D1DABAA852673FCBD3FC | 修改（上一节） |
| `uwld_research_panel.m` | AEB03642BD27F29EB98B456AC8129A9FBFCFFAB6634A5C9C2FB1B9D6A62E0367 | DEA01F42F13D7B0BC4108BCEDE5446BA3D6CBB11A4AF68EC91C406BAC3F9E8B7 | 修改 |
| `uwld_parameter_help.m` | A2D4FEB2FF342DFA2B8E31BFC8DD3FD741C6BD0FCE7E95D57CB69289547DBF51 | B9A66B2B08C86EBB2DD66E991CE6F614D56F9097088E4A23B7389C43CFA19913 | 修改 |
| `uwld_parameter_equations.m` | 59FB08D93A87EA4B7DAF32CBE1A54E2F739BE7656F88A386626156C4A869C12D | 88A69C5EC0D86B7C94FD2A4D989302E51A48240E28E63BC07ACDA4FC869DEE11 | 修改 |
| `使用说明.md` | D79569AEA184E5ACFCE75920D53C6C4BD7D38B067E43F7934E29BF1BFE963100 | 7F97D71B0FD37FEEAD2E1DDA637E4BDFD1B74ACE161C6949D32BC82B721C9278 | 修改 |

- **改前 SHA256：** 取 HEAD `4c274f7`。`uwld_app.m`、`uwld_receiver_replay.m`、`uwld_receiver_session.m` 的改后值含上一节 CODEX 的改动；逐位核对用的“改前”是 HEAD 加 CODEX 版本的这三份文件（报告第 1.4 节）。
- **`bit_rate` 改为净信息速率：** 未编码时与原来的线路比特率相同。原有未编码 OOK 与 LDPC 1/2 回放仍把它当作线路速率，结果不变。
- **控件名称：** “线路比特率”改名“净信息速率”，“每比特采样数”“每帧导频比特数”加“OOK”前缀，“光电转换与 OOK”卡改名“光电转换”。参数键与控件 Tag 不变。
- **源码指纹：** `uwld_run.m`、`uwld_defaults.m` 在 `uwld_version_stamp` 清单内，新结果的源码指纹随之改变；波动与散射的缓存键不含新增参数，已有缓存仍可用。
