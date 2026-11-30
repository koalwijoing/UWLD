
import csv, os
OUT = r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六'
for f in ('audit_阶段六_主表.csv','audit_阶段六_闭合明细.csv','audit_阶段六_时序差明细.csv','audit_阶段六_逐阶时延贡献.csv'):
    rows=list(csv.DictReader(open(os.path.join(OUT,f),encoding='utf-8-sig')))
    print(f, 'rows', len(rows), 'cols', len(rows[0]) if rows else 0)
    print('  fields', list(rows[0].keys()))
m=list(csv.DictReader(open(os.path.join(OUT,'audit_阶段六_主表.csv'),encoding='utf-8-sig')))
from collections import Counter
print(Counter(r['grade'] for r in m))
for r in m[:2]: print({k:r[k][:60] for k in ('item_id','claim','recalc','grade')})
print([r['item_id'] for r in m if r['grade']!='A'])
