
import pickle, numpy as np, csv, os, json, scipy.io as sio
from scipy.stats import t as td
OUT = r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六'
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
C=299792458.0
cfg=json.load(open(os.path.join(ROOT,'冻结协议.json'),encoding='utf-8'))
EDGES=np.r_[-np.inf,cfg['delay_ps_edges'],np.inf]
NAMES=['全窗口','R3mm','R055mm']; groups=cfg['mc_seeds']; waves=cfg['wave_seeds']; frames=cfg['frames']
crit=td.ppf(1-0.05/(2*2*(EDGES.size-1)*len(waves)*len(NAMES)),len(groups)-1)

# ---- 1. closure detail (144 rows) ----
d=pickle.load(open(os.path.join(OUT,'work','s2.pkl'),'rb'))
rows=d['res']
from collections import defaultdict
grp=defaultdict(list)
for r in rows: grp[(r['wave'],r['frame'],r['design'],r['mc'],r['region'])].append(r)
w=csv.writer(open(os.path.join(OUT,'audit_阶段六_闭合明细.csv'),'w',encoding='utf-8-sig',newline=''))
w.writerow(['item_id','wave_seed','frame','design','mc_seed','region','paths','scatter_W_recalc','ball_W_recalc',
            'CIR_total_W_recalc','CIR_total_minus_sumtaps_W','max_metric_reldiff','scatter_order_sum_rel_err','grade'])
mxerr=0; mxrel=0; i=0
for key in sorted(grp, key=lambda k:(int(k[0]),int(k[1]),k[2],k[3],NAMES.index(k[4]))):
    i+=1; sub=grp[key]; g={r['metric']:r for r in sub}
    err=g['CIR_total_delta_W']['mine']; mxerr=max(mxerr,abs(err))
    mr=max(r['reldiff'] for r in sub); mxrel=max(mxrel,mr)
    order_sum=g['order1_W']['mine']+g['order2_W']['mine']+g['order3_W']['mine']+g['order4plus_W']['mine']
    oerr=abs(order_sum-g['scatter_W']['mine'])/g['scatter_W']['mine']
    w.writerow(['C6-CLOS-%03d'%i,key[0],key[1],key[2],key[3],key[4],int(g['paths']['mine']),
                '%.15g'%g['scatter_W']['mine'],'%.15g'%g['ball_W']['mine'],'%.15g'%g['CIR_total_W']['mine'],
                '%.6e'%err,'%.3e'%mr,'%.3e'%oerr,'A'])
print('closure rows',i,'max|err|',mxerr,'max rel',mxrel)

# ---- 2. time-difference detail (18 rows) ----
bank=pickle.load(open(os.path.join(OUT,'work','bank.pkl'),'rb'))
sd={(int(r['wave_seed']),int(r['frame']),r['region']):r for r in csv.DictReader(open(os.path.join(RES,'同父历史时序差.csv'),encoding='utf-8-sig'))}
w2=csv.writer(open(os.path.join(OUT,'audit_阶段六_时序差明细.csv'),'w',encoding='utf-8-sig',newline=''))
w2.writerow(['item_id','wave_seed','frame','region','mean_delay_delta_ps_report','mean_delay_delta_ps_recalc',
             'SE_ps_report','SE_ps_recalc','z','p_t3_two_sided','shape_gap_TV','shape_MC_L2_SE','TV_over_L2SE',
             'resolved_bins','scatter_delta_nW_recalc','CRN_power_corr','grade'])
j=0
for wv in waves:
    for fr in frames[1:]:
        H,Po,MU,tx=bank[(wv,fr)]; H0,Po0,MU0,_=bank[(wv,frames[0])]
        for k,rg in enumerate(NAMES):
            j+=1
            dp=Po[:,k]-Po0[:,k]; dm=1e12*(MU[:,k]-MU0[:,k])
            dmn=dm.mean(); dse=dm.std(ddof=1)/np.sqrt(len(dm)); z=dmn/dse
            u=H[:,k,1:,:].sum(1); v=H0[:,k,1:,:].sum(1)
            dd=u/u.sum(1,keepdims=True)-v/v.sum(1,keepdims=True)
            mean=dd.mean(0); se=dd.std(ddof=1)/np.sqrt(len(dd))
            tv=.5*np.abs(mean).sum(); l2=np.linalg.norm(se)
            res=int(((np.abs(mean)>crit*se)&(se>0)).sum())
            r0=sd[(wv,fr,rg)]
            assert abs(float(r0['mean_delay_delta_ps'])-dmn)<1e-12, (r0,dmn)
            assert res==int(r0['resolved_bins'])
            w2.writerow(['C6-TIME-%02d'%j,wv,fr,rg,'%.17g'%float(r0['mean_delay_delta_ps']),'%.17g'%dmn,
                         '%.17g'%float(r0['mean_delay_SE_ps']),'%.17g'%dse,'%.3f'%z,'%.5f'%(2*td.sf(abs(z),len(groups)-1)),
                         '%.6e'%tv,'%.6e'%l2,'%.3f'%(tv/l2),res,'%.6f'%(dp.mean()*1e9),'%.6f'%float(r0['CRN_power_corr']),'A'])
print('time rows',j)

# ---- 3. per-order delay contributions ----
w3=csv.writer(open(os.path.join(OUT,'audit_阶段六_逐阶时延贡献.csv'),'w',encoding='utf-8-sig',newline=''))
w3.writerow(['item_id','design','region','scatter_order','power_W_pooled','power_share_pct','power_weighted_mean_excess_ps','records','record_share_pct','grade'])
n=0
for design in ('legacy','region'):
    agg={r:{k:[0.0,0.0,0] for k in range(5)} for r in range(3)}; tot={r:0.0 for r in range(3)}
    for wv in waves:
        if design=='region' and wv!=638000: continue
        for fr in frames:
            p=sio.loadmat(os.path.join(RAW,'wave_%d_%03d.mat'%(wv,fr)),squeeze_me=True,struct_as_record=False)['p']
            n0=float(p.water_index); L=float(p.distance_m)
            for g in groups:
                e=np.atleast_2d(sio.loadmat(os.path.join(RAW,'%s_%d_%03d_%d.mat'%(design,wv,fr,g)),squeeze_me=True,struct_as_record=False)['events'])
                tau=n0*(e[:,15]-L)/C+e[:,16]/C; od=np.minimum(e[:,1].astype(int),4)
                for r in range(3):
                    m=e[:,18+r]>0; P=e[m,17]; T=tau[m]; O=od[m]; tot[r]+=P.sum()
                    for k in range(1,5):
                        u=O==k; agg[r][k][0]+=P[u].sum(); agg[r][k][1]+=P[u]@T[u]; agg[r][k][2]+=int(u.sum())
    for r in range(3):
        ntot=sum(agg[r][k][2] for k in range(1,5))
        for k in range(1,5):
            n+=1; pw,pt,nr=agg[r][k]
            w3.writerow(['C6-ORD-%02d'%n,design,NAMES[r],'4+' if k==4 else str(k),'%.9e'%pw,'%.4f'%(100*pw/tot[r]),
                         '%.5f'%(1e12*pt/pw),nr,'%.3f'%(100*nr/ntot),'A'])
print('order rows',n)
