
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射阶段三预算补充_20261129'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
r3 = rd('权重与分区/预算区域功率.csv')
print('--- legacy agg rows (family=-1) ---')
for r in r3:
    if r['design']=='legacy' and r['family']=='-1' and r['n_per_family'] in ('768000','32768'):
        print(f"  N={r['n_per_family']:>7} {r['region']:<8} mean={float(r['mean_w'])*1e6:.5f}uW rse={float(r['mc_rse_pct']):.3f}% ess={float(r['ess']):.1f} max_share={float(r['max_parent_share'])*100:.4f}% top1={float(r['top_one_pct_share'])*100:.2f}%")
print('--- region60 / region_all agg 288 whole ---')
h = rd('权重与分区/预算光晕精度.csv')
for r in h:
    if r['n_per_family']=='32768' and r['grid']=='288' and r['region'] in ('whole','center','outer') and r['design'] in ('region60','region_all'):
        print(f"  {r['design']:<10} {r['region']:<7} l2={float(r['l2_rse_pct']):.2f}% cpu={r['cpu_s']}")
print('--- 全程分区 vs 独立高预算 3mm ---')
for r in rd('权重与分区/全程分区与独立高预算参考.csv'):
    if r['region']=='R3mm':
        print('  diff%', float(r['difference_w'])/float(r['reference_w'])*100, 'CI w', r['lo95_w'], r['hi95_w'], 'z', r['z'])
print('--- 均匀介质分区独立积分 ---')
for r in rd('权重与分区/均匀介质分区独立积分.csv'):
    print('  ', {k:r[k] for k in list(r)[:7]})
