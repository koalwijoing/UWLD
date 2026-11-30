
import scipy.io as sio, numpy as np, os
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
q=sio.loadmat(os.path.join(RAW,'legacy_638000_001_681001.mat'), squeeze_me=True, struct_as_record=False)
e=np.atleast_2d(q['events']); h=np.atleast_2d(q['history'])
hs={}
for row in h: hs.setdefault((int(row[0]),int(row[1])), row[2:5])
k=e[:,1].astype(int); n=len(e)
V=np.full((n,3), np.nan)
for i in range(n):
    key=(int(e[i,0]),int(k[i]))
    if key in hs: V[i]=hs[key]
rx=e[:,4:7]
chord=np.linalg.norm(rx-V,axis=1); term=e[:,14]
dev=np.abs(term-chord)
print('max |terminal arc - chord| = %.6e m ; max rel %.3e'%(dev.max(), (dev/chord).max()))
print('terminal delta-n (col22): min %.3e max %.3e mean %.3e nonzero frac %.3f'%(e[:,22].min(),e[:,22].max(),e[:,22].mean(),np.mean(e[:,22]!=0)))
print('prefix delta-n (col21): min %.3e max %.3e mean %.3e'%(e[:,21].min(),e[:,21].max(),e[:,21].mean()))
# polyline check: history rows per parent ordered by order
from collections import defaultdict
seq=defaultdict(list)
for row in h: seq[int(row[0])].append(row)
forks=list(range(len(seq)))
diff_arc=[]; diff_chord=[]
for p in list(seq)[:300]:
    rows=sorted(seq[p], key=lambda r:r[1])
    if len(rows)<2: continue
    for a,b in zip(rows[:-1],rows[1:]):
        seg=b[8]-a[8]
        ch=np.linalg.norm(b[2:5]-a[2:5])
        diff_arc.append(seg); diff_chord.append(ch)
da=np.array(diff_arc); dc=np.array(diff_chord)
print('history segments n=%d ; max |seg arc - chord| = %.6e ; mean rel dev %.3e'%(len(da), np.abs(da-dc).max(), np.mean(np.abs(da-dc)/np.maximum(dc,1e-12))))
print('first vertex arc (launch to first collision): sample', [ (rows:=sorted(seq[p],key=lambda r:r[1]))[0][8] for p in list(seq)[:3]])
# check first collision arc == |xyz1 - source| ?
p0=list(seq)[0]; rows=sorted(seq[p0],key=lambda r:r[1])
print('parent',p0,'first xyz',rows[0][2:5],'arc',rows[0][8],'|xyz|',np.linalg.norm(rows[0][2:5]))
