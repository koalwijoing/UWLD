
import scipy.io as sio, numpy as np, os
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
f='legacy_638000_001_681001.mat'
d=sio.loadmat(os.path.join(RAW,f), squeeze_me=True, struct_as_record=False)
ev=np.atleast_2d(d['events']); h=np.atleast_2d(d['history'])
br=ev[:,2].astype(int); od=ev[:,1].astype(int)
hs={}
for row in h:
    hs.setdefault((int(row[0]),int(row[1])),(row[8],row[9],row[2:5]))
# prefix arc at order k should equal history cum arc at order k-1
for shift,label in ((-1,'k-1'),(0,'k')):
    ok=0;bad=0;mx=0;mxd=0
    for i in np.where(br==2)[0][:5000]:
        k=int(ev[i,1])
        key=(int(ev[i,0]),k+shift)
        if key in hs:
            ha,hd,_=hs[key]
            dv=abs(ev[i,13]-ha); mxd=max(mxd, abs(ev[i,21]-hd))
            mx=max(mx,dv)
            if dv<1e-9: ok+=1
            else: bad+=1
    print('prefix vs history order',label,'ok',ok,'bad',bad,'max arc diff',mx,'max delta diff',mxd)
# total arc vs history at same order
ok=0;bad=0;mx=0
for i in np.where(br==2)[0]:
    key=(int(ev[i,0]),int(ev[i,1]))
    if key in hs:
        dv=abs(ev[i,15]-hs[key][0])
        if dv<1e-9: ok+=1
        else: bad+=1; mx=max(mx,dv)
print('total arc vs history same order: ok',ok,'bad',bad,'max',mx)
# terminal leg: prefix+terminal = total?
print('arc identity max err:', np.nanmax(np.abs(ev[:,13]+ev[:,14]-ev[:,15])), 'delta identity maxerr:', np.nanmax(np.abs(ev[:,21]+ev[:,22]-ev[:,16])))
# ordinary hits across all files
tot1=0;tot2=0; per_ord=[]
for fn in sorted(os.listdir(RAW)):
    if fn.startswith(('legacy_','region_')) and fn.endswith('.mat'):
        q=sio.loadmat(os.path.join(RAW,fn), squeeze_me=True, struct_as_record=False)
        e=np.atleast_2d(q['events']); b=e[:,2].astype(int)
        tot1+=(b==1).sum(); tot2+=(b==2).sum()
        per_ord.append((fn, int((b==1).sum()), int((b==2).sum()), float(q['closure_rel'])))
print('TOTAL ordinary(branch1)=',tot1,' conditional(branch2)=',tot2)
print('files with ordinary>0:', [p[0] for p in per_ord if p[1]>0][:5], 'count', sum(1 for p in per_ord if p[1]>0))
print('distinct closure_rel:', sorted({p[3] for p in per_ord}))
