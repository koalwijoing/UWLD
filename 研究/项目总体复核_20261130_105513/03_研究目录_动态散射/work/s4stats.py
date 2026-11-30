
# -*- coding: utf-8 -*-
import csv, os
from collections import defaultdict
R = r'E:/UWLD/研究/动态散射阶段三预算补充_20261129'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
h = rd('权重与分区/预算光晕精度.csv')
print('--- legacy 288 whole/center/outer + 144 whole by N ---')
for N in ('32768','128000','256000','768000'):
    row={}
    for r in h:
        if r['design']=='legacy' and r['n_per_family']==N:
            key = f"{r['grid']}-{r['region']}"
            row[key]=r['l2_rse_pct']
    print(f"  N={N:>7}: 288whole={float(row['288-whole']):.2f} 288center={float(row['288-center']):.2f} 288outer={float(row['288-outer']):.2f} 144whole={float(row['144-whole']):.2f}")
print('--- designs / cpu by N ---')
seen={}
for r in h:
    k=(r['design'],r['n_per_family'])
    if k not in seen and r['grid']=='288' and r['region']=='whole':
        seen[k]=r['cpu_s']
for k,v in sorted(seen.items()): print('  ',k,'cpu_s',v)
r3 = rd('权重与分区/预算区域功率.csv')
print('--- 预算区域功率 head ---')
print('   cols:', list(r3[0].keys())[:16])
for r in r3[:3]: print('   ', {k:r[k] for k in list(r)[:10]})
