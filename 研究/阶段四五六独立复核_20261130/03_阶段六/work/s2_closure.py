
import scipy.io as sio, numpy as np, json, os, csv
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
C = 299792458.0
cfg = json.load(open(r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\冻结协议.json', encoding='utf-8'))
EDGES = np.r_[-np.inf, cfg['delay_ps_edges'], np.inf]
NAMES=['全窗口','R3mm','R055mm']; ORDERS=['弹道','1','2','3','4+']
def rd(name):
    with open(os.path.join(RES,name), encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))
close = rd('逐组接收时延与功率闭合.csv')
bins  = rd('CIR逐阶抽头.csv')
rep = {(r['wave_seed'],int(r['frame']),r['design'],r['mc_seed'],r['region']):r for r in close}
print('closure rows', len(close))

def waveinfo(w,f):
    d = sio.loadmat(os.path.join(RAW,'wave_%d_%03d.mat'%(w,f)), squeeze_me=True, struct_as_record=False)
    return dict(ball=np.atleast_1d(d['ball_w']).astype(float), p=d['p'], B=d['B_w'], x=d['x_m'])

res_rows=[]; tap_rows=[]
keys = sorted({(int(r['wave_seed']),int(r['frame']),r['design']) for r in close})
for (w,f,des) in keys:
    wi = waveinfo(w,f); p=wi['p']; n0=float(p.water_index); L=float(p.distance_m); tx=float(p.input_w); ball=wi['ball']
    taps_all=[]
    for g in cfg['mc_seeds']:
        d = sio.loadmat(os.path.join(RAW,'%s_%d_%03d_%d.mat'%(des,w,f,g)), squeeze_me=True, struct_as_record=False)
        ev = np.atleast_2d(d['events']); ss=np.atleast_2d(d['score_w'])
        s = ev[:,15]; D = ev[:,16]; tau = n0*(s-L)/C + D/C
        P = ev[:,17]; order=np.minimum(ev[:,1].astype(int),4); br=ev[:,2].astype(int)
        powers = ss.sum(0)
        h=np.zeros((3,5,len(EDGES)-1))
        zb = int(np.searchsorted(EDGES,0,side='right'))-1
        h[:,0,zb] = ball/tx
        for r in range(3):
            m = ev[:,18+r]>0
            Pr=P[m]; tr=tau[m]
            sh = Pr/Pr.sum()
            mean = sh@tr
            v = sh@((tr-mean)**2)
            expect = ball[r]+powers[r]
            joint = np.sqrt((Pr@tr**2)/expect - (Pr@tr/expect)**2)
            idx_fs = 1e15*(sh@(D[m]/C))
            neg = Pr[tr<0].sum()/Pr.sum()
            by=np.bincount(br[m],weights=Pr,minlength=3)
            op=np.bincount(order[m],weights=Pr,minlength=5)
            for k in range(1,5):
                u=(np.minimum(ev[:,1].astype(int),4)==k)&m
                h[r,k]=np.histogram(tau[u]*1e12,EDGES,weights=ev[u,17]/tx)[0]
            tot = tx*h[r].sum()
            err = tot - (ball[r]+powers[r])
            r0=rep[(str(w),f,des,str(g),NAMES[r])]
            got = dict(paths=len(Pr),parent_hits=int(np.count_nonzero(ss[:,r])),scatter_W=Pr.sum(),ball_W=ball[r],
                       CIR_total_W=tot,CIR_total_delta_W=err,mean_excess_ps=1e12*mean,
                       scatter_rms_spread_ps=1e12*np.sqrt(v),joint_rms_spread_ps=1e12*joint,
                       index_excess_mean_fs=idx_fs,negative_reference_share=neg,ordinary_W=by[1],conditional_W=by[2],
                       order1_W=op[1],order2_W=op[2],order3_W=op[3],order4plus_W=op[4],
                       lower_overflow_W=tx*h[r,1:,0].sum(),upper_overflow_W=tx*h[r,1:,-1].sum())
            for k,vv in got.items():
                dv = float(r0[k]); mine=float(vv)
                den = max(abs(dv),1e-30)
                res_rows.append(dict(wave=w,frame=f,design=des,mc=g,region=NAMES[r],metric=k,rep=dv,mine=mine,
                                     absdiff=abs(mine-dv),reldiff=abs(mine-dv)/den))
        taps_all.append(h)
    taps_all=np.stack(taps_all)
    m=taps_all.mean(0); se=taps_all.std(0,ddof=1)/np.sqrt(taps_all.shape[0])
    for r in range(3):
        for k in range(5):
            for z in range(len(EDGES)-1):
                tap_rows.append((w,f,des,NAMES[r],ORDERS[k],EDGES[z],EDGES[z+1],m[r,k,z],se[r,k,z]))

import pickle
pickle.dump(dict(res=res_rows,taps=tap_rows), open(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work\s2.pkl','wb'))
print('done rows', len(res_rows), 'tap rows', len(tap_rows))
