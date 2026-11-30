
import scipy.io as sio, numpy as np, os
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
f='legacy_638000_001_681001.mat'
q=sio.loadmat(os.path.join(RAW,f), squeeze_me=True, struct_as_record=False)
e=np.atleast_2d(q['events']); h=np.atleast_2d(q['history'])
hs={}
for row in h: hs.setdefault((int(row[0]),int(row[1])), row[2:5])
k=e[:,1].astype(int); n=len(e)
V=np.full((n,3), np.nan)
for i in range(n):
    key=(int(e[i,0]),int(k[i]))
    if key in hs: V[i]=hs[key]
rx=e[:,4:7]
dz=5.0-V[:,2]
chord=np.linalg.norm(rx-V,axis=1)
term=e[:,14]
ok=~np.isnan(chord)
print('matched vertices', int(ok.sum()), 'of', n)
print('terminal vertex z: min %.6f max %.6f mean %.6f'%(np.nanmin(V[:,2]),np.nanmax(V[:,2]),np.nanmean(V[:,2])))
print('dz=5-vz: min %.6f max %.6f'%(np.nanmin(dz),np.nanmax(dz)))
print('chord: min %.6f max %.6f ; arc/chord: min %.4f max %.4f mean %.4f'%(np.nanmin(chord),np.nanmax(chord),np.nanmin(term[ok]/chord[ok]),np.nanmax(term[ok]/chord[ok]),np.nanmean(term[ok]/chord[ok])))
print('terminal arc: min %.6f max %.6f mean %.6f'%(term.min(),term.max(),term.mean()))
cosang=np.clip(dz[ok]/chord[ok],-1,1); ang=np.degrees(np.arccos(cosang))
print('chord polar angle: median %.2f  p99 %.2f  max %.2f deg'%(np.median(ang),np.percentile(ang,99),ang.max()))
print('fraction with dz>0.6:', float(np.mean(dz[ok]>0.6001)), ' dz in [0.55,0.6]:', float(np.mean((dz[ok]>0.55)&(dz[ok]<=0.6001))))
n0=1.333; L=5.0; C=299792458.0
tau=n0*(e[:,15]-L)/C+e[:,16]/C
print('tau_ps range %.3f .. %.3f mean %.3f'%(1e12*tau.min(),1e12*tau.max(),1e12*tau.mean()))
print('total arc min %.4f max %.4f'%(e[:,15].min(),e[:,15].max()))
print('theta from ratio 1.00503782 deg:', np.degrees(np.arccos(1/1.00503782)))
