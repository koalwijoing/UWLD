
import csv, math, json, os, glob
import numpy as np
from scipy.special import erfc
import scipy.io as sio
B=r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'; P=B+'/结果'
LOG=r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a8_last.log'
o=open(LOG,'w',encoding='utf-8')
def p(*a): o.write(' '.join(str(x) for x in a)+'\n')
def rd(f):
    with open(f,encoding='utf-8-sig',newline='') as h: return list(csv.DictReader(h))

# no_fade_ber with mean gain
sm=rd(P+'/5m慢衰落OOK汇总.csv'); sf=rd(P+'/5m慢衰落OOK逐帧.csv')
from collections import defaultdict
g=defaultdict(list)
for r in sf: g[(r['seed'],float(r['radius_m']))].append(r)
mx=0
for r in sm:
    d=g[(r['seed'],float(r['radius_m']))]
    mg=np.mean([float(x['channel_gain']) for x in d])
    mine=0.5*erfc(mg*1e-3*0.24/(2*math.sqrt(2)*2e-6))
    rel=abs(mine-float(r['no_fade_ber']))/float(r['no_fade_ber']); mx=max(mx,rel)
    p(f"no_fade {r['seed']} R={r['radius_m']}: mine={mine:.12e} rep={r['no_fade_ber']} rel={rel:.2e}")
p('no_fade max rel =',mx)

# file coverage of SHA256.csv
listed={r['file'] for r in rd(B+'/SHA256.csv')}
allf=set()
for dp,dn,fn in os.walk(B):
    for f in fn:
        rel=os.path.relpath(os.path.join(dp,f),B).replace('\\','/')
        allf.add(rel)
p('files on disk =',len(allf),' listed =',len(listed))
p('listed but missing:',sorted(listed-allf))
p('on disk but unlisted:',sorted(allf-listed))
p('input rows =',len(rd(B+'/输入SHA256_复核.csv')),' 输入SHA256_运行前.csv rows =',len(rd(B+'/输入SHA256_运行前.csv')))

# 冻结协议 vs data
cfg=json.load(open(B+'/冻结协议.json',encoding='utf-8'))
raw=rd(P+'/相机定位逐帧.csv')
p('cfg.camera.dev',cfg['camera']['dev'],'eval',cfg['camera']['evaluation'])
p('逐帧 seeds x is_evaluation:',sorted({(r['wave_seed'],r['is_evaluation']) for r in raw}))
p('cfg.wave_case:',cfg['wave_case'])
p('cfg.link:',cfg['link'])
m=sio.loadmat(B+'/原始/5m通信与物理验证.mat',squeeze_me=True,struct_as_record=False)
cir=m['cir']
p('cir seeds:',[int(c.seed) for c in cir],' bit_count:',[int(c.bit_count) for c in cir])
try:
    sp=m['s'].sphere
    p('s.sphere fields:', getattr(sp,'_fieldnames',None))
    for f in getattr(sp,'_fieldnames',[]):
        v=getattr(sp,f)
        if np.size(v)<=6: p('   ',f,v)
except Exception as e: p('sphere err',e)
# mie normalization candidates
p('s.relative_l2_se =',float(np.ravel(m['s'].relative_l2_se)[0]),' half:',float(np.ravel(m['s'].relative_half_l2_se)[0]))
p('s.ledger rel closure:', [float(np.ravel(l.relative_closure_error)[0]) for l in m['s'].ledger])
p('all arrival counts per seed/aperture:', [[len(np.ravel(a.excess_delay_s)) for a in row] for row in m['s'].arrivals])
