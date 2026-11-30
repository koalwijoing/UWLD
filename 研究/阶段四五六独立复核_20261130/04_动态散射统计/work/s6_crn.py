# -*- coding: utf-8 -*-
import numpy as np, csv
from pathlib import Path
from scipy.io import loadmat
RAW=Path(r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/原始')
L=lambda p: loadmat(str(p),simplify_cells=True)
P={}
for f in (1,2,51):
    P[f]=np.stack([np.asarray(L(RAW/f'legacy_638000_{f:03d}_{g}.mat')['score_w'],float).sum(0) for g in (681001,681002,681003,681004)])
for a,b in ((1,2),(1,51)):
    for j,name in enumerate(('window','R3','R055')):
        print('638000',b,'vs',a,name,'r=%.6f'%np.corrcoef(P[a][:,j],P[b][:,j])[0,1],
              'paired_delta=%.3e W se=%.3e'%( (P[b][:,j]-P[a][:,j]).mean(), (P[b][:,j]-P[a][:,j]).std(ddof=1)/2))
