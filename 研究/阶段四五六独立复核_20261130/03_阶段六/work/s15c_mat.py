
import scipy.io as sio, numpy as np, os, json, csv
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
RES=os.path.join(ROOT,'结果')
q=sio.loadmat(os.path.join(RES,'动态CIR抽头与动态空间图.mat'), squeeze_me=True, struct_as_record=False)
gain=q['gain']; lab=[tuple(x) for x in np.atleast_1d(q['labels'])]
NAMES=['全窗口','R3mm','R055mm']; ORDERS=['弹道','1','2','3','4+']
rows=list(csv.DictReader(open(os.path.join(RES,'CIR逐阶抽头.csv'),encoding='utf-8-sig')))
edges=np.atleast_1d(q['delay_edges_ps']).astype(float)
mxg=0; mxse=0; n=0
for r in rows:
    w=int(r['wave_seed']); f=int(r['frame']); de=r['design']
    i=[k for k,l in enumerate(lab) if int(l[0])==w and int(l[1])==f and str(l[3])==de][0]
    ri=NAMES.index(r['region']); oi=ORDERS.index(r['scatter_order'])
    left=float(r['delay_left_ps'])
    z=0 if not np.isfinite(left) else (1 if left==-1.0 else int(np.where(np.isclose(edges,left))[0][0]))
    col=gain[i,:,ri,oi,z]
    mxg=max(mxg, abs(col.mean()-float(r['bin_gain'])))
    mxse=max(mxse, abs(col.std(ddof=1)/2-float(r['bin_gain_se']))); n+=1
print('MAT group-mean vs CSV: n=%d max|dmean|=%.3e max|dse|=%.3e'%(n,mxg,mxse))
# group-mean total per case/region vs CIR_total_W
cons={(int(r['wave_seed']),int(r['frame']),r['design'],r['region']):float(r['CIR_total_W']) for r in csv.DictReader(open(os.path.join(RES,'逐组接收时延与功率闭合.csv'),encoding='utf-8-sig'))}
tx=1e-3; mx=0
for i,l in enumerate(lab):
    w=int(l[0]); f=int(l[1]); de=str(l[3])
    for ri,rg in enumerate(NAMES):
        m=gain[i,:,ri,:,:].sum((1,2)).mean()*tx
        # CIR_total_W in CSV is per group; use mean of 4 groups
        vals=[cons[(w,f,de,rg)] ]
        mx=max(mx, abs(m-vals[0]))
print('max |tx*MAT group-mean total - mean CIR_total of group1| =', mx, '(单组对比仅供量级检查)')
print('ballistic gain group0 vs ball_w/tx:', gain[0,0,0,0,4]*tx, 'ball_w[0]=', float(sio.loadmat(os.path.join(ROOT,'原始','wave_638000_001.mat'),squeeze_me=True,struct_as_record=False)['ball_w'][0]))
