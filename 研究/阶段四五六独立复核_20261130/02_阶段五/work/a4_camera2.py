
import csv, math, json
import numpy as np
from collections import defaultdict, Counter
B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
P = B + '/结果'
OLD = r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130'
LOG = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a4_camera2.log'
out = open(LOG,'w',encoding='utf-8')
def p(*a):
    s=' '.join(str(x) for x in a); out.write(s+'\n')
def rd(path):
    with open(path, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

raw = rd(P+'/相机定位逐帧.csv')
groups=defaultdict(list)
for r in raw:
    subset='开发' if r['wave_seed']=='638000' else '评价'
    key=tuple(r[x] for x in ('grid','power_mw','exposure_s','background_level','method','correction'))
    groups[(subset,r['wave_seed'],*key)].append(r)
    groups[(subset,'合计',*key)].append(r)
def calc(rows):
    e=np.array([float(r['error_um']) for r in rows]); good=np.isfinite(e)
    op=np.array([float(r['one_pixel']) for r in rows])
    return dict(n=len(rows),finite=int(good.sum()),
        rmse=float(np.sqrt(np.mean(e[good]**2))) if good.any() else float('nan'),
        q95=float(np.quantile(e[good],.95)) if good.any() else float('nan'),
        onepix=float(100*op.mean()),
        sat=float(100*np.mean([float(r['saturation_fraction']) for r in rows])))
p('== 报告表 4ms 灰度加权 (评价, 合计, grid1) ==')
for pw in ('1','5'):
    for bg in ('1','2','3'):
        line=f'  {pw} mW bg={bg}: '
        for corr,cn in (('1','边缘中位数'),('2','边缘稳健平面'),('3','开运算')):
            k=('评价','合计','1',pw,'0.004',bg,'2',corr)
            m=calc(groups[k]); line+=f'{cn} rmse={m["rmse"]:.2f} q95={m["q95"]:.2f} onepix={m["onepix"]:.2f}% | '
        p(line)

# ---- pairing comparison recompute ----
comp = rd(P+'/灰度质心逐种子配对比较.csv')
p(''); p('== 灰度质心逐种子配对比较.csv  independent recompute ==')
paired=defaultdict(dict)
for r in raw:
    if r['method']!='2': continue
    subset='开发' if r['wave_seed']=='638000' else '评价'
    key=(subset,r['wave_seed'],r['grid'],r['power_mw'],r['exposure_s'],r['background_level'])
    paired[key][(int(r['correction']),int(r['camera_id']))]=r
maxrel={'mse_ratio':0,'one_pixel_delta_pp':0,'baseline_rmse_um':0,'test_rmse_um':0}
bad=0
for c in comp:
    k=(c['split'],c['seed'],c['grid'],c['power_mw'],c['exposure_s'],c['background_level'])
    d=paired[k]; ids=sorted(i for cc,i in d if cc==1)
    if len(ids)!=int(c['n']): bad+=1
    base=[d[1,i] for i in ids]
    cc={'边缘稳健平面':2,'稳健平面加局部开运算':3}[c['correction']]
    test=[d[cc,i] for i in ids]
    a=np.array([float(x['error_um']) for x in base]); b=np.array([float(x['error_um']) for x in test])
    common=np.isfinite(a)&np.isfinite(b)
    ratio=float(np.mean(b[common]**2)/np.mean(a[common]**2))
    delta=float(100*(np.array([float(x['one_pixel']) for x in test])-np.array([float(x['one_pixel']) for x in base])).mean())
    br=float(np.sqrt(np.mean(a[np.isfinite(a)]**2))); tr=float(np.sqrt(np.mean(b[np.isfinite(b)]**2)))
    for name,mine,ref in (('mse_ratio',ratio,float(c['mse_ratio'])),('one_pixel_delta_pp',delta,float(c['one_pixel_delta_pp'])),
                          ('baseline_rmse_um',br,float(c['baseline_rmse_um'])),('test_rmse_um',tr,float(c['test_rmse_um']))):
        r_=abs(mine-ref)/max(abs(ref),1e-12); maxrel[name]=max(maxrel[name],r_)
    # guard flags
    wg = (f'{bool(delta>=-2)}' if c['background_level']=='1' else '')
    mg = (f'{bool(ratio<1 and delta>0)}' if c['background_level']=='2' else '')
    if c['weak_guard'] not in ('',wg) or (c['mid_guard'] not in ('',mg)): bad+=1
p('  max rel diff:',{k:float(v) for k,v in maxrel.items()},' structural mismatches:',bad)

# guard tally from recompute
mid_tot2=mid_ok2=0; mid_tot3=mid_ok3=0; weak_tot=weak_ok2=weak_ok3=0
for c in comp:
    if c['split']!='评价': continue
    k=(c['split'],c['seed'],c['grid'],c['power_mw'],c['exposure_s'],c['background_level'])
    d=paired[k]; ids=sorted(i for cc,i in d if cc==1)
    base=[d[1,i] for i in ids]; test=[d[{'边缘稳健平面':2,'稳健平面加局部开运算':3}[c['correction']],i] for i in ids]
    a=np.array([float(x['error_um']) for x in base]); b=np.array([float(x['error_um']) for x in test])
    common=np.isfinite(a)&np.isfinite(b)
    ratio=float(np.mean(b[common]**2)/np.mean(a[common]**2))
    delta=float(100*(np.array([float(x['one_pixel']) for x in test])-np.array([float(x['one_pixel']) for x in base])).mean())
    if c['background_level']=='2':
        if c['correction']=='边缘稳健平面': mid_tot2+=1; mid_ok2+= (ratio<1)
        if c['correction']=='稳健平面加局部开运算': mid_tot3+=1; mid_ok3+= (ratio<1)
    if c['background_level']=='1':
        weak_tot+=1
        if c['correction']=='边缘稳健平面': weak_ok2+= (delta>=-2)
        if c['correction']=='稳健平面加局部开运算': weak_ok3+= (delta>=-2)
p(f'  mid-bg 稳健平面 mse<1: {mid_ok2}/{mid_tot2}   (报告 "24 组均降低")')
p(f'  mid-bg 加开运算   mse<1: {mid_ok3}/{mid_tot3}')
p(f'  weak-bg 稳健平面 guard: {weak_ok2}/{weak_tot} | 加开运算: {weak_ok3}/{weak_tot}')
p(f"  mid-bg 单像元同时提高(稳健平面): {sum(1 for c in comp if c['split']=='评价' and c['background_level']=='2' and c['correction']=='边缘稳健平面' and float(c['one_pixel_delta_pp'])>0)}/24")

# ---- referenceError vs stage four 相机定位逐项.csv ----
p(''); p('== 历史逐帧误差最大差 (4.08e-10 um) 独立复算 ==')
refp = OLD+'/结果/相机定位逐项.csv'
ref = rd(refp)
p('  相机定位逐项.csv rows =', len(ref), ' cols=', list(ref[0].keys()))
refmap={}
for r in ref:
    refmap[(int(float(r['camera_id'])), int(float(r['method'])))]=r
mx=0.0; nanmis=0; onemis=0; nmiss=0
for r in raw:
    if r['correction']!='1': continue
    key=(int(float(r['camera_id'])), int(float(r['method'])))
    if key not in refmap: nmiss+=1; continue
    a=float(r['error_um']); b=float(refmap[key]['error_um'])
    if math.isnan(a)!=math.isnan(b): nanmis+=1; continue
    if not math.isnan(a): mx=max(mx,abs(a-b))
    # one-pixel consistency
    ok = (float(r['one_pixel'])==1.0)
    rok = refmap[key].get('success_one_camera_pixel')
    if rok is not None:
        if (str(rok).strip().lower() in ('true','1')) != ok: onemis+=1
p(f'  比对 {len([1 for r in raw if r["correction"]=="1"])} 条 (correction=1)  key 缺失={nmiss} NaN 不一致={nanmis}')
p(f'  max |error_逐帧 - error_ref| = {mx:.6e} um   (报告/assert 容差 0.001 um; 声明 4.08e-10)')
p(f'  one_pixel 与 success_one_camera_pixel 不一致条数 = {onemis}')
