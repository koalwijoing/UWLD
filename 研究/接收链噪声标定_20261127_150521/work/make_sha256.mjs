#!/usr/bin/env node
// 生成本轮交付的 SHA256.csv：本轮代码/产出/日志 + 使用的原始档案 + 生产源码指纹。
// 用法（在本轮目录下）：node work/make_sha256.mjs
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync, statSync, readdirSync } from 'node:fs';
import { join, relative } from 'node:path';

const ROOT = process.cwd();
const rows = [];
const sha256 = (p) => createHash('sha256').update(readFileSync(p)).digest('hex').toUpperCase();
const add = (category, role, absPath) => {
  let st;
  try { st = statSync(absPath); } catch { rows.push({ category, role, path: absPath, bytes: 'MISSING', sha256: '' }); return; }
  rows.push({ category, role, path: absPath, bytes: st.size, sha256: sha256(absPath) });
};
const addRel = (category, role, relPath) => add(category, role, join(ROOT, relPath));
const addGlob = (category, dirRel, exts = null) => {
  const dir = join(ROOT, dirRel);
  for (const name of readdirSync(dir).sort()) {
    if (exts && !exts.some((e) => name.toLowerCase().endsWith(e))) continue;
    add(category, dirRel + '/' + name, join(dir, name));
  }
};

// 1) 本轮代码
addRel('code', '驱动脚本（10 m 主工况 + 汇总）', 'run_receiver_noise_validation.m');
addRel('code', '测量函数（功率切片 → LDPC 回放 → 45 列）', 'rnv_measure_methods.m');
addRel('code', '5 m 对照驱动', 'run_5m_validation.m');
addRel('code', 'SHA256 生成脚本', 'work/make_sha256.mjs');
addRel('code', '旧档只读复核脚本（第 0 步）', 'work/rnv_recon.m');
addRel('code', '冒烟测试脚本（对齐原 CSV 两行）', 'work/rnv_smoke_v1.m');
addRel('code', '盲测划分统计脚本', 'work/bm_sim_split_analysis.py');
addRel('code', '盲测功效与置信区间脚本', 'work/bm_split_stat_power_ci.py');
addRel('code', '独立复核脚本（只读 CSV 复算）', 'work/rv_verify.py');
addRel('code', '独立复核机器可读汇总', 'work/rv_summary.json');

// 2) 冻结口径与主报告
addRel('protocol', '冻结口径（物理条件、输入 SHA256、实验数组、验收值）', 'protocol.json');
addRel('report', '主报告', 'RECEIVER_NOISE_REPORT.md');
addRel('report', '第 4 步采集清单', '接收机与水槽采集清单.md');
addRel('report', '第 4 步盲测划分方案', '盲测划分方案.md');

// 3) 结果数据与图
addRel('result', '5 m 逐种子结果', 'receiver_noise_5m_by_seed.csv');
addGlob('result', '结果', ['.csv', '.md']);
addGlob('result', '图', ['.png']);

// 4) 日志
for (const d of ['日志']) addGlob('log', d);

// 5) 使用的原始档案（外部）
const inputs = [
  ['input_archive', '10 m 旧档结果 MAT', 'E:/UWLD/结果/UWLD_20261125_195750_189_tp51364438_0d12_4562_b969_a95bfdb07c38/仿真结果.mat'],
  ['input_archive', '原噪声扫描脚本', 'C:/Users/qq226/Desktop/基金/tmp/uwld_public_noise_sweep_20261127.m'],
  ['input_archive', '原噪声扫描 CSV', 'C:/Users/qq226/Desktop/基金/tmp/10m接收噪声扫描.csv'],
  ['input_archive', '6F config_input.json', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/config_input.json'],
  ['input_archive', '6F provenance.json', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/provenance.json'],
  ['input_archive', '6F delivery_sha256.json', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/delivery_sha256.json'],
  ['input_archive', '6F 共同散射背景.npz', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/共同散射背景.npz'],
  ['input_archive', '6F L6 seed638000.npz', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/L6/seed638000.npz'],
  ['input_archive', '6F L6 seed638001.npz', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/L6/seed638001.npz'],
  ['input_archive', '6F L6 seed638002.npz', 'E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j/L6/seed638002.npz'],
];
for (const [c, r, p] of inputs) add(c, r, p);

// 6) 生产源码指纹
for (const f of ['uwld_replay_ook.m', 'uwld_replay_ook_ldpc.m', 'uwld_ldpc_codec.m', 'uwld_tracking.m',
  'uwld_current_replay_data.m', 'uwld_receiver_session.m', 'uwld_load_results.m', 'uwld_import_python.m',
  'uwld_localize.m', 'uwld_disk_cells.m', 'uwld_replay_data.m']) {
  add('production_code', '生产接收链源码（本轮未修改，仅读取）', join('E:/UWLD', f));
}

const esc = (v) => '"' + String(v).replace(/"/g, '""') + '"';
const header = 'category,role,path,bytes,sha256';
const body = rows.map((r) => [r.category, r.role, r.path, r.bytes, r.sha256].map(esc).join(',')).join('\n');
const out = '\uFEFF' + header + '\n' + body + '\n';
writeFileSync(join(ROOT, 'SHA256.csv'), out, 'utf8');
console.log('SHA256.csv rows:', rows.length);
const missing = rows.filter((r) => r.bytes === 'MISSING');
if (missing.length) console.log('MISSING:', missing.map((m) => m.path).join('\n'));
