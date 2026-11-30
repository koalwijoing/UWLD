
import csv, math, json
import numpy as np
import scipy.io as sio
from collections import defaultdict, Counter
B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
P = B + '/结果'
OLD = r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130'
LOG = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a5_camera3.log'
out=open(LOG,'w',encoding='utf-8')
def p(*a):
    s=' '.join(str(x) for x in a); out.write(s+'\n')
def rd(path):
    with open(path, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

ref = rd(OLD+'/结果/相机定位逐项.csv')
mag = Counter((r['magnification'], r['exposure_s'], r['power_mw'], r['background_level'], r['wave_seed']) for r in ref)
p('== 阶段四 相机定位逐项.csv 的 magnification 分布 (按 magnification,exposure,power,bg,seed) ==')
for k,v in sorted(mag.items()): p('  ',k,v)
p('  distinct magnification:', sorted({r['magnification'] for r in ref}), ' n=',len({r['magnification'] for r in ref}))
p('  rows where magnification==0.06:', sum(1 for r in ref if float(r['magnification'])==0.06))
p('  camera 协议.json:')
try:
    cp=json.load(open(OLD+'/相机协议.json',encoding='utf-8'))
    p(json.dumps(cp,ensure_ascii=False,indent=1))
except Exception as e: p('  ERR',e)

p(''); p('== MAT referenceError ==')
try:
    m=sio.loadmat(B+'/原始/相机配对评分.mat')
    p('  keys:', [k for k in m if not k.startswith('__')])
    for k in m:
        if k.startswith('__'): continue
        v=m[k]; p('  ',k,type(v),getattr(v,'shape',None),getattr(v,'dtype',None))
    if 'referenceError' in m:
        p('  referenceError =', repr(m['referenceError']), ' ->', float(np.ravel(m['referenceError'])[0]))
except Exception as e:
    p('  loadmat failed:', type(e).__name__, e)

p(''); p('== 守门计数 (from 灰度质心逐种子配对比较.csv) ==')
comp=rd(P+'/灰度质心逐种子配对比较.csv')
for corr in ('边缘稳健平面','稳健平面加局部开运算'):
    sub=[c for c in comp if c['split']=='评价' and c['correction']==corr]
    mid=[c for c in sub if c['background_level']=='2']
    weak=[c for c in sub if c['background_level']=='1']
    p(f'  {corr}: mid n={len(mid)} mse<1={sum(1 for c in mid if float(c["mse_ratio"])<1)} mid_guardTrue={sum(1 for c in mid if c["mid_guard"]=="True")} | weak n={len(weak)} weak_guardTrue={sum(1 for c in weak if c["weak_guard"]=="True")}')
allg=[c for c in comp if c['split']=='评价']
p('  说明: mid_guard = mse_ratio<1 且 one_pixel_delta_pp>0')

p(''); p('== 物理与设备参数来源表.csv 结构检查 ==')
prm=rd(B+'/物理与设备参数来源表.csv')
p('  rows =', len(prm), ' cols =', list(prm[0].keys()))
pv=Counter(r['provenance'] for r in prm)
p('  provenance 分布:', dict(pv))
p('  含“实测”作为 provenance 的条目数 =', sum(1 for r in prm if r['provenance'].strip()=='实测'))
p('  provenance 中含“实测”字样 =', [r['parameter'] for r in prm if '实测' in r['provenance']])
p('  measurement_needed 为空的行 =', [r['parameter'] for r in prm if not r['measurement_needed'].strip()])
p('  value 为空的行 =', [r['parameter'] for r in prm if not r['value'].strip()])
p('  unit 为空的行 =', [r['parameter'] for r in prm if not r['unit'].strip()])
p('  condition 为空的行 =', [r['parameter'] for r in prm if not r['condition'].strip()])
p('  source 为空的行 =', [r['parameter'] for r in prm if not r['source'].strip()])
p('  version 为空的行 =', [r['parameter'] for r in prm if not r['version'].strip()])
p('  subsystem 分布:', dict(Counter(r['subsystem'] for r in prm)))
