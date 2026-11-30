
import scipy.io as sio, numpy as np, json, os, csv, sys
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
C = 299792458.0
cfg = json.load(open(r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\冻结协议.json', encoding='utf-8'))
EDGES = np.r_[-np.inf, cfg['delay_ps_edges'], np.inf]
print('EDGES size', EDGES.size, 'bins', EDGES.size-1)

files = sorted(os.listdir(RAW))
arr = [f for f in files if f.endswith('.mat') and (f.startswith('legacy_') or f.startswith('region_'))]
print('arrival files', len(arr))
tot=0; per=[]
for f in arr:
    d = sio.loadmat(os.path.join(RAW,f), squeeze_me=True, struct_as_record=False)
    ev = d['events']
    tot += ev.shape[0]
    per.append((f, ev.shape[0], int(d['wave_seed']), int(d['frame']), int(d['mc_seed'])))
print('TOTAL records =', tot)
np.save(os.path.join(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work','per_group_counts.npy'), np.array([(p[1],p[2],p[3],p[4]) for p in per]))
from collections import Counter
c = Counter()
for f,n,w,fr,mc in per:
    c[f.split('_')[0]] += n
print('by design:', dict(c))
print('n files legacy:', sum(1 for f,_,_,_,_ in per if f.startswith('legacy')), 'region:', sum(1 for f,_,_,_,_ in per if f.startswith('region')))
print('first/last', per[0], per[-1])
# depth probe files
for f in sorted(f for f in files if f.startswith('depth_')):
    d = sio.loadmat(os.path.join(RAW,f), squeeze_me=True, struct_as_record=False)
    kk=[k for k in d if not k.startswith('__')]
    print('depth', f, {k: (np.shape(d[k]) if hasattr(d[k],'shape') else type(d[k]).__name__) for k in kk})
