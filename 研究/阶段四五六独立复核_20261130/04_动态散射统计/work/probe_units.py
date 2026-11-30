# -*- coding: utf-8 -*-
import numpy as np, csv
from pathlib import Path
from scipy.io import loadmat
R4=Path(r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/原始')
L=lambda p: loadmat(str(p),simplify_cells=True)
d=L(R4/'main_638000_021.mat'); rr=d['rays']
print('n rays',len(rr),'keys',rr[0].keys() if hasattr(rr[0],'keys') else type(rr[0]))
N=16384
for i,x in enumerate(rr):
    s=np.asarray(x['score_w'],float); m=np.asarray(x['map_w'],float)
    print(i,'score sum rows',s.sum(0),'x N',s.sum(0)[:3]*N,'map sum',m.sum())
q=list(csv.DictReader(open(r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/结果/序列638000_ABC功率与形态.csv',encoding='utf-8-sig')))
row=[r for r in q if int(r['frame'])==21 and r['case']=='A'][0]
print('CSV frame21 A', row['window_W'],row['R3_W'],row['R055_W'])
t=L(R4/'temporal_638000_042.mat')
print('temporal keys',[k for k in t if not k.startswith('__')],'t',t.get('t'))
o=t['rays']; print('temporal rays',len(o))
for i,x in enumerate(o):
    s=np.asarray(x['score_w'],float); print(' f50 score sum xN',s.sum(0)*N)
