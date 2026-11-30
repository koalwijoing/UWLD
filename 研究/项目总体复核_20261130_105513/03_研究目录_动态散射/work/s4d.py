
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射阶段三预算补充_20261129'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
hw = rd('权重与分区/最高权重父历史.csv')
print('cols:', list(hw[0].keys()))
print('rows:', len(hw))
rows = hw[:6]
for r in rows:
    print('  ', {k:(v[:22] if isinstance(v,str) else v) for k,v in r.items()})
print('--- 等父历史方向配对 ---')
for r in rd('权重与分区/等父历史方向配对.csv'):
    print('  ', {k:r[k] for k in list(r)[:9]})
