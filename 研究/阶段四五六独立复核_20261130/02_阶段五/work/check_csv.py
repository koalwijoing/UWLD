
import csv
p=r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/audit_阶段五.csv'
rows=list(csv.reader(open(p,encoding='utf-8-sig')))
print('rows(incl header)',len(rows),'cols',len(rows[0]))
from collections import Counter
print('grade',dict(Counter(r[7] for r in rows[1:])))
print('ids',len({r[0] for r in rows[1:]}))
print('empty cells',sum(1 for r in rows for c in r if c.strip()==''))
print('header',rows[0])
print('last',rows[-1][0],rows[-1][2])
mods=Counter(r[1] for r in rows[1:]); print('modules',dict(mods))
