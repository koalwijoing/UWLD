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
