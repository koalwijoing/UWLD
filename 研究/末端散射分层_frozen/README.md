# 末端散射分层（首次碰撞分层，冻结研究入口）

## 来源

从 `E:/UWLD_10m散射光晕验证_20261126/正式验证_20261127/frozen/` 复制，
原档 SHA256 记录于同目录 `diagnostic_compatibility.json`。

| 文件 | SHA256 |
|------|--------|
| `terminal_scatter_experiment.m` | E38D7A5A00C4B333AB1B6E35FEC1DC0B8176DEB33FB5D5D39F0EA8F1BBE36935 |
| `first_flight_strata.m` | C940453D99858A760116F168C89EB9C7B76A381B724761DCAE5508668B66256D |

## 验收结论

- 384 种子，144² 全图相对 L2 标准误 **5.20%**（优于 10% 参考线）
- 触发种子 **798002**：某区域候选方向为空，`accumarray` 会对空 0×0 索引报错，
  本文件已加零贡献防护；`E:/UWLD_末端散射分层_20261126/terminal_scatter_experiment.m`
  （SHA256 1B4F3FBD…）无此防护。

## 与主工程的关系

`uwld_scatter.m`（主工程生产入口）**不含**首次碰撞分层，本目录为独立研究入口。
两套代码共用 `uwld_mie_sphere.m`，散射物理模型相同。
任何移植须单独建立回归，重新确认 384 种子 / 5.20% 结果可复现。

## 运行方式

```matlab
cd('E:/UWLD/研究/末端散射分层_frozen')
% 确保 E:/UWLD 已在路径（提供 uwld_mie_sphere 等依赖）
addpath('E:/UWLD', '-begin')
terminal_scatter_experiment   % 完整 384 种子约需数小时
```
