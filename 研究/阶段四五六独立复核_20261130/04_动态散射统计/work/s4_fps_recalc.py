# -*- coding: utf-8 -*-
"""Independent recompute of 25/50 fps temporal scatter-map contrast from raw rays."""
import numpy as np, csv
from pathlib import Path
from scipy.io import loadmat
R4=Path(r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/原始')
L=lambda p: loadmat(str(p),simplify_cells=True)
rows=list(csv.DictReader(open(r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130/100帧独立扩展/结果/动态散射25及50fps对照.csv',encoding='utf-8-sig')))
def rays_map(fname_maker,seed,f):
    d=L(R4/fname_maker(seed,f))
    rr=d['rays']; return np.stack([np.asarray(x['map_w'],float) for x in rr]), np.stack([np.asarray(x['score_w'],float) for x in rr])
out=[]
for rep in rows:
    seed=int(rep['seed']); fa=int(rep['frame25_a']); fb=int(rep['frame25_b'])
    t50 = (round((float(rep['t_s'])/0.02))+1)
    a1,p1=rays_map(lambda s,f: f'main_{s}_{f:03d}.mat',seed,fa)
    a2,p2=rays_map(lambda s,f: f'main_{s}_{f:03d}.mat',seed,fb)
    o50,p50=rays_map(lambda s,f: f'temporal_{s}_{f:03d}.mat',seed,t50)
    res=o50-(a1+a2)/2
    L2=100*np.linalg.norm(res.mean(0))/np.linalg.norm(o50.mean(0))
    L2se=100*np.linalg.norm(res.std(0,ddof=1)/np.sqrt(len(res)))/np.linalg.norm(o50.mean(0))
    # ratio of mean-difference norm to its own SE (t-like)
    print(f"seed {seed} t{rep['t_s']} frames {fa}/{fb} f50={t50}: groups {len(o50)} L2calc {L2:.4f} (rep {float(rep['dynamic_scatter_L2_relative_pct']):.4f}) SEcalc {L2se:.4f} (rep {float(rep['dynamic_scatter_difference_L2_SE_pct']):.4f}) mean/SE ratio {L2/L2se:.3f}")
    # power contrast with unknown scale; report ratio to CSV delta to infer N
    low=np.concatenate([p1,p2]); high=p50
    c=(high[:,:3]-np.vstack([p1[:,:3],p2[:,:3]]).mean(0))
    for j,name in ((1,'R3'),(2,'R055')):
        dv=c[:,j].mean(); se=c[:,j].std(ddof=1)/np.sqrt(len(c))
        repd=float(rep[f'{name}_delta_nW']); repse=float(rep[f'{name}_SE_nW'])
        print(f"   {name}: calc delta ratio mean/rep {dv/ (repd*1e-9):.6g}  se ratio {se/(repse*1e-9):.6g}")
    out.append(dict(seed=seed,t_s=rep['t_s'],f25a=fa,f25b=fb,f50=t50,L2=L2,L2_rep=float(rep['dynamic_scatter_L2_relative_pct']),SE=L2se,SE_rep=float(rep['dynamic_scatter_difference_L2_SE_pct'])))
with open(r'E:/UWLD/研究/阶段四五六独立复核_20261130/04_动态散射统计/work/s4_fps_recalc.csv','w',encoding='utf-8-sig',newline='') as fh:
    w=csv.DictWriter(fh,fieldnames=list(out[0]));w.writeheader();w.writerows(out)
