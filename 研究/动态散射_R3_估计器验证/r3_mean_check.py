import glob, os
import numpy as np
from scipy.io import loadmat
S6=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/原始'
R2=r'E:/UWLD/研究/阶段六第二轮_20261130/原始'
R3=r'E:/UWLD/研究/动态散射_R3_估计器验证/原始'
def stats(root,pat):
    vals=[]
    for f in sorted(glob.glob(os.path.join(root,pat))):
        d=loadmat(f); vals.append(float(np.asarray(d['map_w'],float).sum()))
    return np.array(vals)
for frame in [1,2,51]:
    a=stats(S6,'legacy_638000_%03d_*.mat'%frame); b=stats(R2,'outer_638000_%03d_*.mat'%frame); c=stats(R3,'r3_638000_%03d_*.mat'%frame)
    def ci(x): return (x.mean(), x.std(ddof=1)/np.sqrt(len(x)))
    ma,sa=ci(a); mb,sb=ci(b); mc,sc=ci(c)
    print('frame%d totalW legacy=%.4e±%.2e outer=%.4e±%.2e r3=%.4e±%.2e | r3-legacy=%.2e±%.2e' % (frame,ma,sa,mb,sb,mc,sc,mc-ma,np.hypot(sc,sa)))
# inspect one r3 events structure
d=loadmat(sorted(glob.glob(os.path.join(R3,'r3_638000_001_*.mat')))[0])
ev=d.get('events'); print('events shape', None if ev is None else ev.shape)
if ev is not None:
    print('event cols 0-5 sample', ev[:3,:6])
    print('event col2 values', np.unique(ev[:,2])[:10])
