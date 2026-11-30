import glob, os, json
import numpy as np
from scipy.io import loadmat

S6 = r'E:/UWLD/研究/阶段六_逐路径动态CIR原型_20261130'
R2 = r'E:/UWLD/研究/阶段六第二轮_20261130'
grid = 288
dx = 24.0/grid
half = 12.0
# 144 grid: coarsen 2x2 sum; pixel centers of coarse grid
cent = -half + (np.arange(144)+0.5)*(2*dx)
X, Y = np.meshgrid(cent, cent)
center_mask = (np.abs(X)<=3.0) & (np.abs(Y)<=3.0)
full_mask = np.ones((144,144), dtype=bool)

def coarsen(m):
    m = np.asarray(m, dtype=float)
    return m.reshape(144,2,144,2).sum(axis=(1,3))

def l2_center(maps):
    arr = np.stack([coarsen(m) for m in maps], axis=0)
    mean = arr.mean(axis=0)
    se = arr.std(axis=0, ddof=1)/np.sqrt(arr.shape[0])
    out = {}
    for name, mask in [('full', full_mask), ('center', center_mask)]:
        m = mean[mask]; s = se[mask]
        out[name] = 100.0*np.linalg.norm(s)/np.linalg.norm(m)
    return out

def load_maps(root, pattern):
    files = sorted(glob.glob(os.path.join(root, pattern)))
    maps, cpus = [], []
    for f in files:
        d = loadmat(f)
        m = d.get('map_w')
        if m is None: continue
        maps.append(np.asarray(m, dtype=float))
        cpus.append(float(d.get('cpu_s', [[np.nan]])[0,0]) if 'cpu_s' in d else float('nan'))
    return files, maps, cpus

stats = {}
for seed in [638000]:
    for frame in [1,2,51]:
        files, maps, cpus = load_maps(os.path.join(S6,'原始'), 'legacy_%d_%03d_*.mat' % (seed, frame))
        if len(maps) != 4:
            print('legacy groups', seed, frame, len(maps)); continue
        l2 = l2_center(maps)
        stats['legacy_%d_%03d'%(seed,frame)] = dict(l2=l2, cpu=float(np.nanmean(cpus)), groups=len(maps))
        print('legacy seed=%d frame=%d full=%.4f%% center=%.4f%% cpu=%.3fs' % (seed, frame, l2['full'], l2['center'], float(np.nanmean(cpus))))

for seed in [638000]:
    for frame in [1,2,51]:
        files, maps, cpus = load_maps(os.path.join(R2,'原始'), 'outer_%d_%03d_*.mat' % (seed, frame))
        if len(maps) == 0:
            print('no outer files for', seed, frame); continue
        if len(maps) != 4:
            print('outer groups', seed, frame, len(maps)); continue
        l2 = l2_center(maps)
        stats['outer_%d_%03d'%(seed,frame)] = dict(l2=l2, cpu=float(np.nanmean(cpus)), groups=len(maps))
        print('outer  seed=%d frame=%d full=%.4f%% center=%.4f%% cpu=%.3fs' % (seed, frame, l2['full'], l2['center'], float(np.nanmean(cpus))))

with open(os.path.join(R2,'结果','r2_round1_pilot.json'),'w',encoding='utf-8') as f:
    json.dump(stats, f, ensure_ascii=False, indent=1)
print('written json')
