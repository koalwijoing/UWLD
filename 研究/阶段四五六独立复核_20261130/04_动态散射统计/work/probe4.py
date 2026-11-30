from scipy.io import loadmat
import numpy as np
d=loadmat(r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/原始/main_638000_021.mat',simplify_cells=True)
print([k for k in d if not k.startswith('__')])
for k in d:
    if k.startswith('__'): continue
    print(k, np.shape(d[k]), getattr(d[k],'dtype',None))
