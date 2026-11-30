
import scipy.io as sio, numpy as np, json, os, csv, pickle
from scipy.stats import t as tdist
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
C = 299792458.0
cfg = json.load(open(r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\冻结协议.json', encoding='utf-8'))
EDGES = np.r_[-np.inf, cfg['delay_ps_edges'], np.inf]
NAMES=['全窗口','R3mm','R055mm']; groups=cfg['mc_seeds']; waves=cfg['wave_seeds']; frames=cfg['frames']
bank=pickle.load(open(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work\bank.pkl','rb'))
crit = tdist.ppf(1-0.05/(2*2*(EDGES.size-1)*len(waves)*len(NAMES)), len(groups)-1)
print('critical t =', crit, ' (dof=%d)'%(len(groups)-1))
def rd(n):
    with open(os.path.join(RES,n), encoding='utf-8-sig', newline='') as fh: return list(csv.DictReader(fh))
sd = {(int(r['wave_seed']),int(r['frame']),r['region']):r for r in rd('同父历史时序差.csv')}
pb = {(int(r['wave_seed']),int(r['frame']),r['region'],float(r['left_ps']),float(r['right_ps'])):r for r in rd('时延分布配对差.csv')}
print('sd rows',len(sd),'pb rows',len(pb))
diffs=[]; myrows=[]
for w in waves:
    for f in frames[1:]:
        H,Po,MU,tx = bank[(w,f)]; H0,Po0,MU0,_ = bank[(w,frames[0])]
        for k,rg in enumerate(NAMES):
            u=H[:,k,1:,:].sum(1); v=H0[:,k,1:,:].sum(1)
            d=u/u.sum(1,keepdims=True)-v/v.sum(1,keepdims=True)
            mean=d.mean(0); se=d.std(0,ddof=1)/np.sqrt(len(d))
            resolved=(np.abs(mean)>crit*se)&(se>0)
            dp=Po[:,k]-Po0[:,k]; dm=1e12*(MU[:,k]-MU0[:,k])
            rho=float(np.corrcoef(Po[:,k],Po0[:,k])[0,1])
            mine=dict(scatter_delta_nW=dp.mean()*1e9, paired_se_W=dp.std(ddof=1)/np.sqrt(len(dp)),
                independent_se_W=np.hypot(Po[:,k].std(ddof=1),Po0[:,k].std(ddof=1))/np.sqrt(len(dp)),
                CRN_power_corr=rho, mean_delay_delta_ps=dm.mean(), mean_delay_SE_ps=dm.std(ddof=1)/np.sqrt(len(dm)),
                shape_gap_TV=.5*np.abs(mean).sum(), shape_MC_L2_SE=np.linalg.norm(se), resolved_bins=int(resolved.sum()))
            r0=sd[(w,f,rg)]
            for kk,vv in mine.items():
                dv=float(r0[kk]); den=max(abs(dv),1e-30)
                diffs.append((kk,w,f,rg,dv,float(vv),abs(dv-float(vv)),abs(dv-float(vv))/den))
            z = mine['mean_delay_delta_ps']/mine['mean_delay_SE_ps']
            myrows.append((w,f,rg,mine['mean_delay_delta_ps'],mine['mean_delay_SE_ps'],z,mine['resolved_bins'],
                           mine['shape_gap_TV'],mine['shape_MC_L2_SE'],mine['scatter_delta_nW'],mine['CRN_power_corr']))
print('\n== 同父历史时序差 compare ==')
for kk in ('scatter_delta_nW','paired_se_W','independent_se_W','CRN_power_corr','mean_delay_delta_ps','mean_delay_SE_ps','shape_gap_TV','shape_MC_L2_SE','resolved_bins'):
    sub=[x for x in diffs if x[0]==kk]
    print('  %-22s max_abs=%.4e max_rel=%.4e'%(kk, max(x[6] for x in sub), max(x[7] for x in sub)))
print('\n== my time-difference table (z = delta/SE) ==')
print('%-8s %-4s %-7s %10s %10s %8s %6s %10s %10s %12s %8s'%('wave','fr','region','dmean_ps','SE_ps','z','rbins','TV','L2SE','dP_nW','rho'))
for r in myrows:
    print('%-8d %-4d %-7s %10.5f %10.5f %8.2f %6d %10.3e %10.3e %12.4f %8.4f'%r)
# reported row for 638000/51/R055mm
r0=sd[(638000,51,'R055mm')]
print('\nREPORTED 638000 f51 R055mm: dmean=%.6f SE=%.6f  -> z=%.2f'%(float(r0['mean_delay_delta_ps']),float(r0['mean_delay_SE_ps']),float(r0['mean_delay_delta_ps'])/float(r0['mean_delay_SE_ps'])))
# paired-bin compare
mx=0; nres=0; n=0; nse=0
for w in waves:
    for f in frames[1:]:
        H,Po,MU,tx = bank[(w,f)]; H0,Po0,MU0,_=bank[(w,frames[0])]
        for k,rg in enumerate(NAMES):
            u=H[:,k,1:,:].sum(1); v=H0[:,k,1:,:].sum(1)
            d=u/u.sum(1,keepdims=True)-v/v.sum(1,keepdims=True)
            mean=d.mean(0); se=d.std(0,ddof=1)/np.sqrt(len(d))
            resolved=(np.abs(mean)>crit*se)&(se>0)
            nres+=int(resolved.sum())
            for j in range(len(mean)):
                key=(w,f,rg,float(EDGES[j]),float(EDGES[j+1]))
                r0=pb[key]; n+=1
                mx=max(mx, abs(mean[j]-float(r0['scatter_shape_difference'])), abs(se[j]-float(r0['paired_se'])))
                if bool(r0['resolved'])!=bool(resolved[j]): nse+=1
print('paired-bin rows',n,'max |dshape|/|dse| diff',mx,'resolved-flag mismatches',nse,'my resolved total',nres,'reported resolved total',sum(1 for r in pb.values() if r['resolved']=='True'))
