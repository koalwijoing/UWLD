
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射估计器与应用验收_20261129'
with open(os.path.join(R,'代理场/新种子配对等效性.csv'),encoding='utf-8-sig',newline='') as f:
    rows=list(csv.DictReader(f))
cov={('native24','joined24'),('joined24','joined48'),('joined48','joined96')}
ess=[float(r['delta_ESS']) for r in rows if (r['base'],r['candidate']) in cov]
print('coverage/joined delta_ESS range: %.3f ~ %.3f (n=%d)'%(min(ess),max(ess),len(ess)))
for r in rows:
    if r['local_equivalence'].strip().lower()=='true':
        print('  EQUIV:', r['base'],'->',r['candidate'], r['region'], 'ESS',r['delta_ESS'][:6], 'pt%',r['point_pct'][:9])
print('  R3mm coverage ESS:', ['%.2f'%float(r['delta_ESS']) for r in rows if r['region']=='R3mm'])
