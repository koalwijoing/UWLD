
import scipy.io as sio, numpy as np, json, os, csv, pickle
from scipy.stats import t as tdist
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
C = 299792458.0
cfg = json.load(open(r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\冻结协议.json', encoding='utf-8'))
EDGES = np.r_[-np.inf, cfg['delay_ps_edges'], np.inf]
NAMES=['全窗口','R3mm','R055mm']
groups=cfg['mc_seeds']; waves=cfg['wave_seeds']; frames=cfg['frames']
bank={}; rows=[]
for w in waves:
    for f in frames:
        wd = sio.loadmat(os.path.join(RAW,'wave_%d_%03d.mat'%(w,f)), squeeze_me=True, struct_as_record=False)
        p=wd['p']; n0=float(p.water_index); L=float(p.distance_m); tx=float(p.input_w); ball=np.atleast_1d(wd['ball_w']).astype(float)
        H=[]; Po=[]; MU=[]
        for g in groups:
            q = sio.loadmat(os.path.join(RAW,'legacy_%d_%03d_%d.mat'%(w,f,g)), squeeze_me=True, struct_as_record=False)
            ev=np.atleast_2d(q['events']); ss=np.atleast_2d(q['score_w'])
            tau = n0*(ev[:,15]-L)/C + ev[:,16]/C
            h=np.zeros((3,5,len(EDGES)-1))
            h[:,0,int(np.searchsorted(EDGES,0,side='right'))-1]=ball/tx
            mu=np.zeros(3)
            od=np.minimum(ev[:,1].astype(int),4)
            for k in range(1,5):
                for r in range(3):
                    u=(od==k)&(ev[:,18+r]>0)
                    h[r,k]=np.histogram(tau[u]*1e12,EDGES,weights=ev[u,17]/tx)[0]
            for r in range(3):
                m=ev[:,18+r]>0; Pr=ev[m,17]; tr=tau[m]
                mu[r]=(Pr@tr)/Pr.sum()
            H.append(h); Po.append(ss.sum(0)); MU.append(mu)
        bank[(w,f)]=(np.stack(H), np.stack(Po), np.stack(MU), tx)
        rows.append(((w,f), float(p.t_s) if hasattr(p,'t_s') else None))
print('loaded', len(bank))
# per-order table
print('\n== per-order power share and mean excess delay (pooled over 4 groups, all 9 legacy cases) ==')
accP=np.zeros(5); accPt=np.zeros(5); ncase=0
allP=np.zeros(5); allPt=np.zeros(5)
for (w,f) in bank:
    H,Po,MU,tx=bank[(w,f)]
    if w!=638000 and w!=638001 and w!=638002: continue
for w in waves:
    for f in frames:
        H,Po,MU,tx=bank[(w,f)]
        # recompute per-order sums from taps (gain*tx)
        for k in range(5):
            g=H[:,:,k,:].sum(2)*tx   # per group, region
            for r in range(3):
                pass
# independent per-order statistics from events (need re-load) -> do inside loop above instead
print('placeholder')
pickle.dump({k:(v[0],v[1],v[2],v[3]) for k,v in bank.items()}, open(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work\bank.pkl','wb'))
