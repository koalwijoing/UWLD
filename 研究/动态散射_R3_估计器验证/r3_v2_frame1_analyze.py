import glob, os, numpy as np
from scipy.io import loadmat
from scipy import stats
S6=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130/原始'
R3=r'E:/UWLD/研究/动态散射_R3_估计器验证/原始'
grid=288; dx=24.0/grid; half=12.0
cent=-half+(np.arange(grid)+0.5)*dx; X,Y=np.meshgrid(cent,cent)
m3=(X*X+Y*Y)<=3.0**2; m055=(X*X+Y*Y)<=0.55**2
# coarsen 144
c144=-12+(np.arange(144)+0.5)*(2*dx); X4,Y4=np.meshgrid(c144,c144)
cm=(np.abs(X4)<=3)&(np.abs(Y4)<=3); fm=np.ones((144,144),bool)
def coarsen(a): return np.asarray(a,float).reshape(144,2,144,2).sum(axis=(1,3))
def load(root,pat):
    fs=sorted(glob.glob(os.path.join(root,pat))); maps=[];cpus=[]
    for f in fs:
        d=loadmat(f); maps.append(np.asarray(d['map_w'],float)); cpus.append(float(d['cpu_s'][0,0]))
    return maps,cpus
leg,lcp=load(S6,'legacy_638000_001_*.mat')
r3,rcp=load(R3,'r3v2_*_638000_001_*.mat')
assert len(leg)==4 and len(r3)==4, (len(leg),len(r3))
def sums(maps):
    return np.array([[m.sum(),m[m3].sum(),m[m055].sum()] for m in maps])
a=sums(leg); b=sums(r3)
names=['window','R3mm','R055mm']
tcrit=stats.t.ppf(0.975,3)
print('CPU legacy %.3f r3v2 %.3f ratio %.2f'%(np.mean(lcp),np.mean(rcp),np.mean(rcp)/np.mean(lcp)))
for j,n in enumerate(names):
    d=b[:,j]-a[:,j]; mu=d.mean(); se=d.std(ddof=1)/np.sqrt(4); lo=mu-tcrit*se; hi=mu+tcrit*se
    within=abs(lo)<=0.05*a[:,j].mean() and abs(hi)<=0.05*a[:,j].mean()
    print('%s legacy=%.6e r3v2=%.6e diff=%.3e CI95=[%.3e,%.3e] equiv5pct=%s'%(n,a[:,j].mean(),b[:,j].mean(),mu,lo,hi,within))
def l2(maps):
    arr=np.stack([coarsen(m) for m in maps]); mean=arr.mean(0); se=arr.std(0,ddof=1)/2
    return 100*np.linalg.norm(se[fm])/np.linalg.norm(mean[fm]), 100*np.linalg.norm(se[cm])/np.linalg.norm(mean[cm])
print('legacy L2 full/center %.2f/%.2f'%l2(leg))
print('r3v2 L2 full/center %.2f/%.2f'%l2(r3))
