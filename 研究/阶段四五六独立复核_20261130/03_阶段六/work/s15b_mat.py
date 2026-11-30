
import scipy.io as sio, numpy as np, os, json, csv
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
RES=os.path.join(ROOT,'结果')
q=sio.loadmat(os.path.join(RES,'动态CIR抽头与动态空间图.mat'), squeeze_me=True, struct_as_record=False)
edges=np.atleast_1d(q['delay_edges_ps']).astype(float)
gain=q['gain']; sp=np.atleast_1d(q['spatial']); lab=[tuple(x) for x in np.atleast_1d(q['labels'])]
print('gain shape', gain.shape, ' spatial len', sp.size)
for i in (0,1,11):
    s=sp[i]
    print(' spatial[%d]'%i, {f:np.shape(getattr(s,f)) for f in s._fieldnames})
NAMES=['全窗口','R3mm','R055mm']; ORDERS=['弹道','1','2','3','4+']
rows=list(csv.DictReader(open(os.path.join(RES,'CIR逐阶抽头.csv'),encoding='utf-8-sig')))
mx=0; n=0; miss=0
for r in rows:
    w=int(r['wave_seed']); f=int(r['frame']); de=r['design']
    cand=[i for i,l in enumerate(lab) if int(l[0])==w and int(l[1])==f and str(l[3])==de]
    if not cand: miss+=1; continue
    i=cand[0]; ri=NAMES.index(r['region']); oi=ORDERS.index(r['scatter_order'])
    left=float(r['delay_left_ps'])
    if not np.isfinite(left): z=0
    elif left==-1.0: z=1
    else: z=int(np.where(np.isclose(edges,left))[0][0])
    mx=max(mx, abs(float(gain[i,0,ri,oi,z])-float(r['bin_gain']))); n+=1
print('rows compared', n, 'missing', miss, 'max abs diff', mx)
print('ballistic nonzero bins per label0 region0:', [int(x) for x in np.where(gain[0,0,0,0,:]>0)[0]])
print('sum over all bins/orders per (case,group,region) min/max:', float(gain.sum((3,4)).min()), float(gain.sum((3,4)).max()))
