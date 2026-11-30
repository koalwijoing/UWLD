import glob, os, json
import numpy as np
from scipy.io import loadmat

S6 = r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130'
R2 = r'E:/UWLD/研究/阶段六第二轮_20261130'
grid = 288; dx = 24.0/grid; half = 12.0
cent = -half + (np.arange(144)+0.5)*(2*dx)
X, Y = np.meshgrid(cent, cent)
center_mask = (np.abs(X)<=3.0) & (np.abs(Y)<=3.0)
full_mask = np.ones((144,144), dtype=bool)

def coarsen(m):
    return np.asarray(m, dtype=float).reshape(144,2,144,2).sum(axis=(1,3))

def l2(maps):
    arr = np.stack([coarsen(m) for m in maps], axis=0)
    mean = arr.mean(axis=0); se = arr.std(axis=0, ddof=1)/np.sqrt(arr.shape[0])
    out = {}
    for name, mask in [('full', full_mask), ('center', center_mask)]:
        m = mean[mask]; s = se[mask]
        out[name] = 100.0*np.linalg.norm(s)/np.linalg.norm(m)
    return out

def load(root, pattern):
    files = sorted(glob.glob(os.path.join(root, pattern)))
    maps, cpus, checks = [], [], []
    for f in files:
        d = loadmat(f)
        m = d.get('map_w'); s = d.get('score_w')
        if m is None: continue
        maps.append(np.asarray(m, dtype=float))
        cpus.append(float(d.get('cpu_s', [[np.nan]])[0,0]) if 'cpu_s' in d else float('nan'))
        rel = abs(np.asarray(m,dtype=float).sum() - np.asarray(s,dtype=float)[:,0].sum())/max(abs(np.asarray(m,dtype=float).sum()),1e-300)
        checks.append(rel)
    return files, maps, cpus, checks

out = {}
for seed in [638000]:
    for frame in [1,2,51]:
        for design in ['legacy','outer','strat']:
            root = os.path.join(S6,'原始') if design=='legacy' else os.path.join(R2,'原始')
            files, maps, cpus, checks = load(root, '%s_%d_%03d_*.mat' % (design, seed, frame))
            if len(maps) != 4:
                print('skip', design, seed, frame, len(maps)); continue
            r = l2(maps)
            out['%s_%d_%03d'%(design,seed,frame)] = dict(full=r['full'], center=r['center'], cpu=float(np.nanmean(cpus)), rel=float(np.nanmax(checks)), files=[os.path.basename(f) for f in files])
            print('%-6s seed=%d frame=%3d full=%8.4f%% center=%8.4f%% cpu=%.3fs rel=%.2e' % (design, seed, frame, r['full'], r['center'], float(np.nanmean(cpus)), float(np.nanmax(checks))))
json.dump(out, open(os.path.join(R2,'结果','r2_dev_check.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
print('written r2_dev_check.json')
