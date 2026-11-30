import glob, os
import numpy as np
from scipy.io import loadmat
S6=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/原始'
R2=r'E:/UWLD/研究/阶段六第二轮_20261130/原始'
R3=r'E:/UWLD/研究/动态散射_R3_估计器验证/原始'
grid=288;dx=24.0/grid;half=12.0
cent=-half+(np.arange(144)+0.5)*(2*dx); X,Y=np.meshgrid(cent,cent)
cm=(np.abs(X)<=3)&(np.abs(Y)<=3); fm=np.ones((144,144),bool)
def coarsen(m): return np.asarray(m,float).reshape(144,2,144,2).sum(axis=(1,3))
def calc(root,pat):
    files=sorted(glob.glob(os.path.join(root,pat))); maps=[];cpus=[];closures=[]
    for f in files:
        d=loadmat(f); maps.append(np.asarray(d['map_w'],float)); cpus.append(float(d['cpu_s'][0,0])); closures.append(float(d['closure_rel'][0,0]))
    if len(maps)!=4: return None
    arr=np.stack([coarsen(m) for m in maps]); mean=arr.mean(0); se=arr.std(0,ddof=1)/2
    full=100*np.linalg.norm(se[fm])/np.linalg.norm(mean[fm]); center=100*np.linalg.norm(se[cm])/np.linalg.norm(mean[cm])
    return full,center,float(np.mean(cpus)),closures
for frame in [1,2,51]:
    out=[]
    for name,root,pat in [('legacy',S6,'legacy_638000_%03d_*.mat'%frame),('outer',R2,'outer_638000_%03d_*.mat'%frame),('r3',R3,'r3_638000_%03d_*.mat'%frame)]:
        v=calc(root,pat)
        if v: out.append('%s full=%.2f center=%.2f cpu=%.2f closure=[%.2e,%.2e]'%(name,v[0],v[1],v[2],min(v[3]),max(v[3])))
        else: out.append(name+' missing')
    print('frame',frame,' | '.join(out))
