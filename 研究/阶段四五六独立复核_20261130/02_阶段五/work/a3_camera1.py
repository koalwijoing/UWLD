
import csv, math, os, sys, json
import numpy as np
from collections import defaultdict, Counter
B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
P = B + '/结果'
LOG = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a3_camera.log'
out = open(LOG,'w',encoding='utf-8')
def p(*a):
    s=' '.join(str(x) for x in a); out.write(s+'\n'); print(s)
def rd(path):
    with open(path, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

raw = rd(P+'/相机定位逐帧.csv')
p('逐帧 rows =', len(raw), '| expect 8208*4*3 =', 8208*4*3)
p('columns =', list(raw[0].keys()))
imgs = {(r['grid'],r['camera_id'],r['wave_seed'],r['frame']) for r in raw}
p('unique images =', len(imgs))
p('unique (camera_id, correction, method) =', len({(r['camera_id'],r['correction'],r['method']) for r in raw}))
for c in ('grid','camera_id','wave_seed','power_mw','exposure_s','background_level','repeat','correction','method','is_evaluation'):
    v = sorted({r[c] for r in raw})
    p(f'  distinct {c}: n={len(v)} first={v[:6]}{"..." if len(v)>6 else ""}')
p('  frames: n=', len({r["frame"] for r in raw}), 'min/max', min(int(r['frame']) for r in raw), max(int(r['frame']) for r in raw))
c1 = Counter((r['grid'],r['camera_id'],r['wave_seed']) for r in raw)
p('  images per (grid,cam,seed):', dict(Counter(c1.values())), 'nkeys', len(c1))
p('  is_evaluation per seed:', sorted({(r['wave_seed'], r['is_evaluation']) for r in raw}))
p('  seed x camera:', sorted({(r['wave_seed'], r['camera_id']) for r in raw}))

groups=defaultdict(list)
for r in raw:
    subset='开发' if r['wave_seed']=='638000' else '评价'
    key=tuple(r[x] for x in ('grid','power_mw','exposure_s','background_level','method','correction'))
    groups[(subset,r['wave_seed'],*key)].append(r)
    groups[(subset,'合计',*key)].append(r)
p('my group count =', len(groups), '| CSV rows = 2160')
p('  per-split keys:', dict(Counter(k[0] for k in groups)))

gs = rd(P+'/相机定位分组统计.csv')
def key_of(r):
    return (r['split'],r['seed'],r['grid'],r['power_mw'],r['exposure_s'],r['background_level'],r['method'],r['correction'])
csvmap={}
for r in gs: csvmap[key_of(r)]=r
p('CSV unique keys', len(csvmap), '| duplicate rows', len(gs)-len(csvmap))

def calc(rows):
    e=np.array([float(r['error_um']) for r in rows]); good=np.isfinite(e)
    op=np.array([float(r['one_pixel']) for r in rows])
    return dict(samples=len(rows), finite=int(good.sum()),
        rmse_um=float(np.sqrt(np.mean(e[good]**2))) if good.any() else float('nan'),
        q95_um=float(np.quantile(e[good],.95)) if good.any() else float('nan'),
        one_pixel_pct=float(100*op.mean()),
        out_of_roi_pct=float(100*sum((r['in_roi']=='0' and r['finite']=='1') for r in rows)/len(rows)),
        saturation_percent=float(100*np.mean([float(r['saturation_fraction']) for r in rows])))

mx=defaultdict(float); worst={}
for k,rows in groups.items():
    if k not in csvmap: continue
    c=csvmap[k]; m=calc(rows)
    for f in ('samples','finite'):
        d=abs(int(c[f])-m[f])
        if d>mx[f]: mx[f]=d; worst[f]=(k,c[f],m[f])
    for f in ('rmse_um','q95_um','one_pixel_pct','out_of_roi_pct','saturation_percent'):
        a=float(c[f]); b=m[f]
        if math.isnan(a) and math.isnan(b): continue
        rel=abs(a-b)/max(abs(a),1e-12)
        if rel>mx[f]: mx[f]=rel; worst[f]=(k,a,b)
p('')
p('== diff vs 相机定位分组统计.csv (max) ==')
for f in ('samples','finite','rmse_um','q95_um','one_pixel_pct','out_of_roi_pct','saturation_percent'):
    w=worst.get(f); p(f'  {f:20s} max={mx[f]:.3e}  worst={w[0] if w else None} csv={w[1] if w else None} mine={w[2] if w else None}')

# ---- report table: 评价种子, 4ms, 灰度加权, grid1, seed=合计 ----
p('')
p('== report Table (评价, 合计, grid1, 4 ms, 灰度加权) ==')
for pw in ('1','5'):
    for bg in ('1','2'):
        for corr in ('边缘中位数','边缘稳健平面'):
            k=('评价','合计','1',pw,'0.004',bg,'灰度加权',corr)
            if k not in groups: p('  MISSING',k); continue
            m=calc(groups[k])
            p(f'  {pw} mW bg={bg} {corr}: n={m["samples"]} rmse={m["rmse_um"]:.4f} q95={m["q95_um"]:.4f} onepix={m["one_pixel_pct"]:.3f}% sat={m["saturation_percent"]:.2f}% finite={m["finite"]}')
