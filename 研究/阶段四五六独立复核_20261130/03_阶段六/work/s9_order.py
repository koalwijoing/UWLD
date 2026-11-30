
import scipy.io as sio, numpy as np, os, csv, json
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
RES = os.path.join(ROOT,'结果')
C = 299792458.0
NAMES=['全窗口','R3mm','R055mm']
cfg=json.load(open(os.path.join(ROOT,'冻结协议.json'),encoding='utf-8'))
# analytic
d=sio.loadmat(os.path.join(RAW,'解析光程核验.mat'), squeeze_me=True, struct_as_record=False)
n0=1.333; L=5.0
print('expected_dn_m %.12g  integral16 %.12g  integral32 %.12g'%(float(d['expected_dn_m']),float(d['integral16_m']),float(d['integral32_m'])))
print('  rel err 16: %.3e  32: %.3e'%(abs(float(d['integral16_m'])-float(d['expected_dn_m']))/float(d['expected_dn_m']), abs(float(d['integral32_m'])-float(d['expected_dn_m']))/float(d['expected_dn_m'])))
st=np.atleast_1d(d['straight_time_s']).astype(float)
print('straight_time_s', st, ' axial n0L/c =', n0*L/C, ' ratio', st/(n0*L/C))
print('non_scattering_returns', int(d['non_scattering_returns']))
# t_s from wave files
for w in cfg['wave_seeds']:
    for f in cfg['frames']:
        q=sio.loadmat(os.path.join(RAW,'wave_%d_%03d.mat'%(w,f)), squeeze_me=True, struct_as_record=False)
        print('  wave %d frame %d t_s=%r  previous_max_error_w=%r'%(w,f,q['t_s'],q.get('previous_max_error_w')))
# terminal leg, candidate K, parents
mx_term=0; mx_pre=0; nrec=0; Ks=set(); pts=set(); orders=np.zeros(12)
for fn in sorted(os.listdir(RAW)):
    if not (fn.startswith(('legacy_','region_')) and fn.endswith('.mat')): continue
    q=sio.loadmat(os.path.join(RAW,fn), squeeze_me=True, struct_as_record=False)
    e=np.atleast_2d(q['events'])
    mx_term=max(mx_term, np.nanmax(e[:,14])); mx_pre=max(mx_pre, np.nanmax(e[:,13]))
    nrec+=len(e); Ks.add(int(np.nanmax(e[:,3]))+1)
    pts.add(int(np.atleast_2d(q['score_w']).shape[0]))
print('max terminal leg =%.9f m   max prefix arc=%.6f m   records=%d  K set=%s parents set=%s'%(mx_term,mx_pre,nrec,sorted(Ks),sorted(pts)))
# per-order table over 9 legacy cases (and separately 3 region cases)
def table(design):
    agg={r:{k:[0.0,0.0,0] for k in range(5)} for r in range(3)}
    tot={r:0.0 for r in range(3)}
    for w in cfg['wave_seeds']:
        for f in cfg['frames']:
            if design=='region' and w!=638000: continue
            wd=sio.loadmat(os.path.join(RAW,'wave_%d_%03d.mat'%(w,f)), squeeze_me=True, struct_as_record=False)
            p=wd['p']; n0=float(p.water_index); L=float(p.distance_m)
            for g in cfg['mc_seeds']:
                q=sio.loadmat(os.path.join(RAW,'%s_%d_%03d_%d.mat'%(design,w,f,g)), squeeze_me=True, struct_as_record=False)
                e=np.atleast_2d(q['events']); tau=n0*(e[:,15]-L)/C+e[:,16]/C
                od=np.minimum(e[:,1].astype(int),4)
                for r in range(3):
                    m=e[:,18+r]>0; P=e[m,17]; T=tau[m]; O=od[m]
                    tot[r]+=P.sum()
                    for k in range(1,5):
                        u=O==k
                        agg[r][k][0]+=P[u].sum(); agg[r][k][1]+=P[u]@T[u]; agg[r][k][2]+=int(u.sum())
    return agg,tot
for design in ('legacy','region'):
    agg,tot=table(design)
    print('\n== per-order table, design=%s (pooled %s cases) =='%(design,'9' if design=='legacy' else '3'))
    print('%-7s %-4s %14s %8s %12s %10s %10s'%('region','ord','power_W','share%','meanExc_ps','nrec','share_of_rec%'))
    for r in range(3):
        ntot=sum(agg[r][k][2] for k in range(1,5))
        for k in range(1,5):
            pw,pt,n = agg[r][k]
            print('%-7s %-4s %14.6e %8.4f %12.5f %10d %10.3f'%(NAMES[r], '4+' if k==4 else str(k), pw, 100*pw/tot[r], 1e12*pt/pw, n, 100*n/ntot))
