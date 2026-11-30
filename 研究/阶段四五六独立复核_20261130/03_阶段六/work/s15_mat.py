
import scipy.io as sio, numpy as np, os, json, csv
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
RES=os.path.join(ROOT,'结果')
q=sio.loadmat(os.path.join(RES,'动态CIR抽头与动态空间图.mat'), squeeze_me=True, struct_as_record=False)
for k,v in q.items():
    if k.startswith('__'): continue
    print(k, getattr(v,'shape',None), getattr(v,'dtype',None))
g=np.atleast_3d(q['gain'])
print('gain shape', q['gain'].shape)
edges=np.atleast_1d(q['delay_edges_ps']).astype(float)
cfg=json.load(open(os.path.join(ROOT,'冻结协议.json'),encoding='utf-8'))
exp=np.r_[-np.inf,cfg['delay_ps_edges'],np.inf]
print('edges match protocol:', edges.size==exp.size and np.allclose(edges, exp, equal_nan=True), edges.size, exp.size)
print('labels', q['labels'][:3] if hasattr(q['labels'],'__len__') else q['labels'])
print('orders', q['orders'], 'regions', q['regions'], 'mc', q['mc_seeds'])
sp=np.atleast_1d(q['spatial'])
print('spatial len', sp.size, 'fields', sp[0]._fieldnames if hasattr(sp[0],'_fieldnames') else type(sp[0]))
print('spatial[0] shapes', {f:getattr(sp[0],f).shape for f in sp[0]._fieldnames})
# compare MAT gain with CSV taps (mean over groups)
rows=list(csv.DictReader(open(os.path.join(RES,'CIR逐阶抽头.csv'),encoding='utf-8-sig')))
NAMES=['全窗口','R3mm','R055mm']; ORDERS=['弹道','1','2','3','4+']
# build index of labels
lab=[tuple(x) for x in np.atleast_1d(q['labels'])]
print('label sample', lab[0], lab[-1])
mx=0; n=0
for r in rows:
    key=(int(r['wave_seed']),int(r['frame']),r['design'])
    # labels are (wave, frame, t_s, design)
    cand=[i for i,l in enumerate(lab) if int(l[0])==key[0] and int(l[1])==key[1] and str(l[3])==key[2]]
    if not cand: continue
    i=cand[0]; ri=NAMES.index(r['region']); oi=ORDERS.index(r['scatter_order'])
    z=int(np.argmin(np.abs(edges-float(r['delay_left_ps'])))) if np.isfinite(float(r['delay_left_ps'])) else 0
    # find bin index by left edge
    if not np.isfinite(float(r['delay_left_ps'])): z=0
    mx=max(mx, abs(float(q['gain'][i,0,ri,oi,z])-float(r['bin_gain']))); n+=1
print('MAT vs CSV gain rows compared', n, 'max abs diff', mx)
print('ballistic bin index check: gain[i,0,r,0,:] nonzero at', [int(x) for x in np.where(q['gain'][0,0,0,0,:]>0)[0]])
