
import scipy.io as sio, numpy as np, os, csv, json
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
cfg = json.load(open(r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\冻结协议.json', encoding='utf-8'))
# ---- protocol/structure: K, branch, order, history ----
f='legacy_638000_001_681001.mat'
d=sio.loadmat(os.path.join(RAW,f), squeeze_me=True, struct_as_record=False)
ev=np.atleast_2d(d['events']); h=np.atleast_2d(d['history'])
br=ev[:,2].astype(int); od=ev[:,1].astype(int); cand=ev[:,3]
print('branch counts', np.bincount(br), 'cand-1 range', np.nanmin(cand[br==2])-1, np.nanmax(cand[br==2])-1, 'unique', np.unique(cand[br==2]).size)
print('order counts', np.bincount(od))
print('cand NaN for ordinary:', np.all(np.isnan(cand[br==1])), 'prefix fields NaN for ordinary:', np.all(np.isnan(ev[br==1,13])), np.all(np.isnan(ev[br==1,21])))
print('col3 nans?', np.isnan(ev[:,3]).sum())
print('history shape', h.shape, 'cols uniq parent', np.unique(h[:,0]).size, 'order range', h[:,1].min(), h[:,1].max())
# check prefix reconstruction: for branch-2 events, prefix arc/ddelta at order k should equal history cum at order k-1
hs={}
for row in h:
    hs[(int(row[0]),int(row[1]))]=(row[7],row[8])  # cum arc, cum delta ?
print('history row sample', h[0])
# verify col mapping for history: try cum arc = col7, cum delta=col8
for name,ci in (('arc7',7),('arc6',6),('d8',8),('d9',9)):
    print('  hist col',name, h[0,ci])
# check consistency: for events branch2 order k, prefix_arc(13) vs history(parent,k-1) cum arc
idx2 = np.where((br==2)&(od>=2))[0][:2000]
ok=0; bad=0; maxd=0
for i in idx2:
    key=(int(ev[i,0]),int(ev[i,1])-1)
    if key in hs:
        ha,hd = hs[key]
        dv=abs(ev[i,13]-ha); maxd=max(maxd,dv)
        if dv<1e-12: ok+=1
        else: bad+=1
print('prefix arc match via history(parent,k-1): ok',ok,'bad',bad,'maxdiff',maxd)
# also parent exists in history at its own order with full arc = event total
maxd2=0
for i in idx2[:500]:
    key=(int(ev[i,0]),int(ev[i,1]))
    if key in hs: maxd2=max(maxd2, abs(ev[i,15]-hs[key][0]))
print('event total arc vs history cum at same order maxdiff', maxd2)
# closure_rel max over 48
mx=0; mxnet=0
for fn in sorted(os.listdir(RAW)):
    if not fn.endswith('.mat'): continue
    if fn.startswith(('legacy_','region_')):
        q=sio.loadmat(os.path.join(RAW,fn), squeeze_me=True, struct_as_record=False)
        mx=max(mx, float(q['closure_rel']))
    elif fn.startswith('depth_'):
        q=sio.loadmat(os.path.join(RAW,fn), squeeze_me=True, struct_as_record=False)
        mxnet=max(mxnet, abs(float(q['net_closure'])))
print('max closure_rel over 48 =', mx, '   max |net_closure| depth =', mxnet)
c=[]; 
with open(os.path.join(RES,'逐快照散射精度.csv'), encoding='utf-8-sig') as fh: c=list(csv.DictReader(fh))
print('reported transport_closure_max values:', sorted({float(r['transport_closure_max']) for r in c}))
# analytic MAT
for fn in ('解析光程核验.mat','旧估计器一致性.mat','加密步长对照.mat'):
    q=sio.loadmat(os.path.join(RAW,fn), squeeze_me=True, struct_as_record=False)
    print('###',fn, {k:(np.shape(v) if hasattr(v,'shape') else v) for k,v in q.items() if not k.startswith('__')})
