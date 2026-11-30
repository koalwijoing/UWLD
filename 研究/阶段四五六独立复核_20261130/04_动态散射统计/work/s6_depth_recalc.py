# -*- coding: utf-8 -*-
"""Independent recompute: terminal-depth coverage, analog/conditional variance decomposition."""
import numpy as np, csv
from pathlib import Path
from scipy.io import loadmat
from scipy.stats import t
ROOT=Path(r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130')
RAW=ROOT/'原始'; RES=ROOT/'结果'
L=lambda p: loadmat(str(p),simplify_cells=True)
def coarse(m): return m.reshape(144,2,144,2).sum((1,3))
G=[681001,681002,681003,681004]
wave=L(RAW/'wave_638000_001.mat'); half=float(wave['p']['window_m'])/2
x=np.asarray(wave['x_m'],float).reshape(144,2).mean(1)
r=np.maximum(abs(x[:,None]),abs(x[None,:]))
grids={'全窗':np.ones_like(r,bool),'中心方区':r<=.003,'外围方区':r>.008}
print('window_m',2*half,'pixels',{k:int(v.sum()) for k,v in grids.items()})
ref=[L(RAW/f'legacy_638000_001_{g}.mat') for g in G]
p0=np.stack([np.asarray(d['score_w'],float).sum(0) for d in ref])
terms=[];comp=[];rows_chk=[]
for depth in (0.6,1.2,2.4):
    sample=ref if depth==0.6 else [L(RAW/f'depth_{round(depth*100):03d}_{g}.mat') for g in G]
    a=np.stack([coarse(d['map_w']) for d in sample])
    power=np.stack([np.asarray(d['score_w'],float).sum(0) for d in sample])
    deltas=power-p0
    rse=power.std(0,ddof=1)/2/power.mean(0)
    iv=t.ppf(.975,3)*deltas.std(0,ddof=1)/2
    A=[];B=[];nrm=[]
    for d in sample:
        e=np.atleast_2d(np.asarray(d['events'],float)); e=e[e[:,18]>0]
        pair=[]
        for kind in (1,2):
            q=e[e[:,2]==kind]
            pair.append(np.histogram2d(q[:,5],q[:,4],bins=144,range=[[-half,half],[-half,half]],weights=q[:,17])[0])
        A.append(pair[0]);B.append(pair[1])
        rows_chk.append(dict(depth=depth,ordinary=int((e[:,2]==1).sum()),conditional=int((e[:,2]==2).sum()),
            ordinary_max_share=float((e[e[:,2]==1,17].max())/(e[e[:,2]==1,17].sum())) if (e[:,2]==1).any() else None,
            ordinary_power=float(e[e[:,2]==1,17].sum()),conditional_power=float(e[e[:,2]==2,17].sum())))
    A=np.stack(A);B=np.stack(B)
    resid=float(np.abs(A+B-a).max()/np.abs(a).max())
    for name,mask in grids.items():
        P=a[:,mask];Va=A[:,mask].var(0,ddof=1).sum();Vb=B[:,mask].var(0,ddof=1).sum();V=P.var(0,ddof=1).sum()
        terms.append(dict(depth=depth,region=name,analog_share=A[:,mask].mean(0).sum()/P.mean(0).sum(),
            analog_var=Va/V,cond_var=Vb/V,cov2=(V-Va-Vb)/V,
            L2=100*np.sqrt(V/4)/np.linalg.norm(P.mean(0)),pix=int(mask.sum()),AB_resid=resid))
    for j,k in enumerate(('全窗口','R3mm','R055mm')):
        mo=p0[:,j].mean(); lo=(deltas[:,j].mean()-iv[j])/mo*100; hi=(deltas[:,j].mean()+iv[j])/mo*100
        comp.append(dict(depth=depth,region=k,mean_W=power[:,j].mean(),rse=100*rse[j],
            pdiff=deltas[:,j].mean()/mo*100,lo=lo,hi=hi,within=bool(lo>=-5 and hi<=5)))
outW=Path(r'E:/UWLD/研究/阶段四五六独立复核_20261130/04_动态散射统计/work')
def dump(name,rs):
    with open(outW/name,'w',encoding='utf-8-sig',newline='') as fh:
        w=csv.DictWriter(fh,fieldnames=list(rs[0]));w.writeheader();w.writerows(rs)
dump('s6_depth_terms.csv',terms); dump('s6_depth_power.csv',comp); dump('s6_hit_census.csv',rows_chk)
print('--- variance decomposition (calc) vs CSV ---')
rep={ (float(q['depth_m']),q['region']):q for q in csv.DictReader(open(RES/'末段覆盖与方差分解.csv',encoding='utf-8-sig'))}
for o in terms:
    q=rep[(o['depth'],o['region'])]
    print(f"{o['depth']:.1f} {o['region']:<5} ashare {o['analog_share']*100:8.4f} ({float(q['analog_power_share'])*100:7.4f}) Avar {o['analog_var']*100:8.4f} ({float(q['analog_variance_over_total'])*100:7.4f}) Cvar {o['cond_var']*100:8.4f} ({float(q['conditional_variance_over_total'])*100:7.4f}) cov2 {o['cov2']*100:8.4f} ({float(q['covariance_twice_over_total'])*100:7.4f}) L2 {o['L2']:8.4f} ({float(q['relative_L2_pct']):8.4f}) resid {o['AB_resid']:.1e}")
print('--- power pairing (calc) vs CSV ---')
rp={(float(q['depth_m']),q['region']):q for q in csv.DictReader(open(RES/'末段覆盖功率配对.csv',encoding='utf-8-sig'))}
for o in comp:
    key=(o['depth'],{'全窗口':'全窗口','R3mm':'R3mm','R055mm':'R055mm'}[o['region']])
    q=rp[(o['depth'],o['region'])]
    print(f"{o['depth']:.1f} {o['region']:<6} mean {o['mean_W']:.6e}({float(q['mean_W']):.6e}) rse {o['rse']:.4f}({float(q['rse_pct']):.4f}) pdiff {o['pdiff']:8.4f}({float(q['paired_difference_pct']):8.4f}) lo {o['lo']:8.4f}({float(q['lo95_pct']):8.4f}) hi {o['hi']:8.4f}({float(q['hi95_pct']):8.4f}) within {o['within']}({q['within_5pct']})")
print('--- hit census ---')
for o in rows_chk: print(o)
print('--- analog share / power totals ---')
for o in rows_chk:
    tot=o['ordinary_power']+o['conditional_power']
    print(o['depth'],'ordinary power share of all receiving records %.4f%%'%(100*o['ordinary_power']/tot),'max single ordinary share',o['ordinary_max_share'])
