# -*- coding: utf-8 -*-
"""Independent re-computation of stage-6 snapshot scatter-map L2 and spatial map archive."""
import numpy as np, csv, json
from pathlib import Path
from scipy.io import loadmat
ROOT=Path(r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130')
RAW=ROOT/'原始'; RES=ROOT/'结果'
L=lambda p: loadmat(str(p),simplify_cells=True)
def coarse(m): return m.reshape(144,2,144,2).sum((1,3))

rep=list(csv.DictReader(open(RES/'逐快照散射精度.csv',encoding='utf-8-sig')))
mat=L(RES/'动态CIR抽头与动态空间图.mat')
sp=mat['spatial']; labels=[list(x) for x in mat['labels']]
spmap={(int(a),int(b),str(c)):np.asarray(d['scatter_map_w'],float) for a,b,c,d in [(r[0],r[1],r[3],s) for r,s in zip(labels,sp)]}
# wave snapshots -> x grid
wave={}
for s in (638000,638001,638002):
    for f in (1,2,51):
        wave[(s,f)]=L(RAW/f'wave_{s}_{f:03d}.mat')
x=wave[(638000,1)]['x_m']; print('x_m shape',x.shape)
axis=x.reshape(144,2).mean(1)
core=np.maximum(abs(axis[:,None]),abs(axis[None,:]))<=0.003
print('core pixels',core.sum())

rows=[]
for r in rep:
    s=int(r['wave_seed']); f=int(r['frame']); des=r['design']
    maps=[]; pw=[]; full=[]
    for g in (681001,681002,681003,681004):
        d=L(RAW/f'{des}_{s}_{f:03d}_{g}.mat')
        assert int(d['mc_seed'])==g and int(d['wave_seed'])==s and int(d['frame'])==f
        maps.append(coarse(d['map_w'])); pw.append(np.asarray(d['score_w'],float).sum(0))
        full.append(np.asarray(d['map_w'],float))
    maps=np.stack(maps); pw=np.stack(pw); full=np.stack(full)
    m=maps.mean(0); se=maps.std(0,ddof=1)/np.sqrt(4)
    l2_all=100*np.linalg.norm(se)/np.linalg.norm(m)
    l2_core=100*np.linalg.norm(se[core])/np.linalg.norm(m[core])
    # leave-one-group-out spread of the L2 statistic
    loo=[]
    for i in range(4):
        k=[j for j in range(4) if j!=i]
        mm=maps[k].mean(0); ss=maps[k].std(0,ddof=1)/np.sqrt(3)
        loo.append(100*np.linalg.norm(ss)/np.linalg.norm(mm))
    stored=spmap[(s,f,des)]
    dmap=np.abs(full.mean(0)-stored).max()/np.abs(stored).max()
    out=dict(seed=s,frame=f,design=des,
        L2_all_rep=float(r['scatter_all_L2_pct']),L2_all_calc=l2_all,dL2_all=l2_all-float(r['scatter_all_L2_pct']),
        L2_core_rep=float(r['scatter_core_L2_pct']),L2_core_calc=l2_core,dL2_core=l2_core-float(r['scatter_core_L2_pct']),
        L2_all_loo_min=min(loo),L2_all_loo_max=max(loo),
        win_power_mean=float(pw[:,0].mean()),win_rse=100*pw[:,0].std(ddof=1)/2/pw[:,0].mean(),
        r3_rse=100*pw[:,1].std(ddof=1)/2/pw[:,1].mean(),r055_rse=100*pw[:,2].std(ddof=1)/2/pw[:,2].mean(),
        r3_rse_rep=float(r['r3_rse_pct']),r055_rse_rep=float(r['r055_rse_pct']),
        map_max_reldiff_stored=dmap,
        closure_max=float(max(d['closure_rel'] for d in [L(RAW/f'{des}_{s}_{f:03d}_{g}.mat') for g in (681001,)]) ) if False else float(r['transport_closure_max']))
    rows.append(out)
W=lambda n,rs: list(csv.DictWriter(open(outW/n,'w',encoding='utf-8-sig',newline=''),fieldnames=list(rs[0])).writerows([dict(zip(list(rs[0]),[None]*0))])) if False else None
outW=Path(r'E:/UWLD/研究/阶段四五六独立复核_20261130/04_动态散射统计/work')
with open(outW/'s6_snapshot_recalc.csv','w',encoding='utf-8-sig',newline='') as fh:
    w=csv.DictWriter(fh,fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
print('--- snapshot rows ---')
print(f"{'seed':>6} {'fr':>3} {'des':>6} {'L2all_rep':>9} {'L2all_calc':>10} {'d':>8} {'L2core_rep':>10} {'L2core_calc':>11} {'d':>8} {'LOO range':>17} {'r3_rse':>6} {'r055_rse':>7} {'maprel':>9}")
for o in rows:
    print(f"{o['seed']:>6} {o['frame']:>3} {o['design']:>6} {o['L2_all_rep']:>9.4f} {o['L2_all_calc']:>10.4f} {o['dL2_all']:>8.2e} {o['L2_core_rep']:>10.4f} {o['L2_core_calc']:>11.4f} {o['dL2_core']:>8.2e} {o['L2_all_loo_min']:>7.2f}~{o['L2_all_loo_max']:>6.2f} {o['r3_rse']:>6.3f}/{o['r3_rse_rep']:>6.3f} {o['r055_rse']:>7.3f}/{o['r055_rse_rep']:>6.3f} {o['map_max_reldiff_stored']:>9.2e}")
print('R3 RSE range calc', min(o['r3_rse'] for o in rows), max(o['r3_rse'] for o in rows))
print('R055 RSE range calc', min(o['r055_rse'] for o in rows), max(o['r055_rse'] for o in rows))
