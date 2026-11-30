import glob, os, json, csv
import numpy as np
from scipy.io import loadmat
S6=r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130'
R2=r'E:/UWLD/研究/阶段六第二轮_20261130'
grid=288; dx=24.0/grid; half=12.0
cent=-half+(np.arange(144)+0.5)*(2*dx)
X,Y=np.meshgrid(cent,cent)
center=(np.abs(X)<=3.0)&(np.abs(Y)<=3.0)
full=np.ones((144,144),dtype=bool)

def coarsen(m): return np.asarray(m,dtype=float).reshape(144,2,144,2).sum(axis=(1,3))
def l2(maps):
    arr=np.stack([coarsen(m) for m in maps],axis=0)
    mean=arr.mean(axis=0); se=arr.std(axis=0,ddof=1)/np.sqrt(arr.shape[0])
    return {k:100.0*np.linalg.norm(se[mask])/np.linalg.norm(mean[mask]) for k,mask in [('full',full),('center',center)]}

def load(root, pat, groups=4):
    files=sorted(glob.glob(os.path.join(root,pat)))
    maps=[]; cpus=[]
    for f in files:
        d=loadmat(f); m=d.get('map_w')
        if m is None: continue
        maps.append(np.asarray(m,dtype=float))
        cpus.append(float(d.get('cpu_s',[[np.nan]])[0,0]) if 'cpu_s' in d else np.nan)
    if len(maps)!=groups: return None
    return maps, cpus

rows=[]
for seed in [638000,638001,638002]:
    for frame in [1,2,51]:
        rec={'seed':seed,'frame':frame}
        for design in ['legacy','outer','strat']:
            root=os.path.join(S6,'原始') if design=='legacy' else os.path.join(R2,'原始')
            got=load(root,'%s_%d_%03d_*.mat'%(design,seed,frame))
            if got is None:
                rec[design]=None; continue
            maps,cpus=got; r=l2(maps)
            rec[design]={'full':r['full'],'center':r['center'],'cpu':float(np.nanmean(cpus))}
        rows.append(rec)

# gate on independent seeds
indep=[]
for rec in rows:
    if rec['seed']==638000: continue
    if rec['strat'] is None: continue
    base=rec['legacy']; strat=rec['strat']
    gate_full=strat['full']<=50.0
    gate_center=strat['center']<=20.0
    gate_cpu=strat['cpu']<=2*base['cpu']
    indep.append(dict(seed=rec['seed'],frame=rec['frame'],legacy_full=base['full'],outer_full=rec['outer']['full'] if rec['outer'] else None,strat_full=strat['full'],legacy_center=base['center'],outer_center=rec['outer']['center'] if rec['outer'] else None,strat_center=strat['center'],legacy_cpu=base['cpu'],strat_cpu=strat['cpu'],gate_full=gate_full,gate_center=gate_center,gate_cpu=gate_cpu))
json.dump({'all':rows,'independent_gate':indep},open(os.path.join(R2,'结果','r2_round2_results.json'),'w',encoding='utf-8'),ensure_ascii=False,indent=1,default=float)
with open(os.path.join(R2,'结果','r2_round2_summary.csv'),'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['seed','frame','design','full_pct','center_pct','cpu_s'])
    for rec in rows:
        for d in ['legacy','outer','strat']:
            if rec[d]: w.writerow([rec['seed'],rec['frame'],d,'%.4f'%rec[d]['full'],'%.4f'%rec[d]['center'],'%.3f'%rec[d]['cpu']])
print('rows',len(rows),'indep',len(indep))
for x in indep: print(x)
print('written results json/csv')
