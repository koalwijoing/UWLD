# -*- coding: utf-8 -*-
import sys
from scipy.io import loadmat
import numpy as np
f=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/原始/legacy_638000_001_681001.mat'
d=loadmat(f,simplify_cells=True)
print('KEYS',list(d.keys()))
for k,v in d.items():
    if k.startswith('__'): continue
    try: print(k, np.shape(v), getattr(v,'dtype',type(v)))
    except Exception as e: print(k,type(v))
sp=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/结果/动态CIR抽头与动态空间图.mat'
m=loadmat(sp,simplify_cells=True)
print('MAT KEYS',[k for k in m if not k.startswith('__')])
for k in m:
    if k.startswith('__'): continue
    print(k, np.shape(m[k]), getattr(m[k],'dtype',None))
s=m['spatial']
print('spatial type',type(s),np.shape(s))
print('spatial[0]',type(s[0]), s[0].keys() if hasattr(s[0],'keys') else '')
print('labels',m['labels'])
