
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射阶段三预算补充_20261129'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
print('--- per-family R3mm 768000 ---')
for r in rd('权重与分区/预算区域功率.csv'):
    if r['design']=='legacy' and r['n_per_family']=='768000' and r['region']=='R3mm':
        print(f"  family={r['family']:<8} mean={float(r['mean_w'])*1e6:.5f}uW rse={r['mc_rse_pct']} seed_se={r.get('seed_se_w')} lo={r.get('mc_lo95_w')} hi={r.get('mc_hi95_w')}")
print('--- 追加种子确认 ---')
for r in rd('权重与分区/追加种子确认.csv'):
    print('  ', {k:r[k] for k in list(r)[:9]})
print('--- 增加预算后配对区间 ---')
for r in rd('代理场配对/增加预算后配对区间.csv'):
    print('  ', {k:r[k] for k in list(r)[:10]})
