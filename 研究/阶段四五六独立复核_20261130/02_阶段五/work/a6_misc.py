
import csv, math, json
import numpy as np
import scipy.io as sio
from scipy.integrate import quad
from collections import Counter
B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
P = B + '/结果'
OLD = r'E:/UWLD/研究/阶段四配对功率矩独立验收_20261130'
LOG = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a6_misc.log'
out=open(LOG,'w',encoding='utf-8')
def p(*a):
    s=' '.join(str(x) for x in a); out.write(s+'\n')
def rd(path):
    with open(path, encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

# 1) grid vs magnification
ref=rd(OLD+'/结果/相机定位逐项.csv')
ct=Counter((r['grid'], r['magnification']) for r in ref)
p('== grid x magnification (阶段四逐项) ==', dict(ct))
ct2=Counter((r['grid'], r['magnification'], r['camera_repeat']) for r in ref)
p('  grid x mag x repeat cells:', len(ct2), 'values', set(ct2.values()))

# 2) param table values vs MAT p / receiver / 相机协议
m=sio.loadmat(B+'/原始/5m通信与物理验证.mat', squeeze_me=True, struct_as_record=False)
pp=m['p']; rr=m['receiver']
def g(o,f):
    v=getattr(o,f)
    return float(np.ravel(v)[0]) if not isinstance(v,str) else v
p('')
p('== 参数表 vs MAT p/receiver 逐项 ==')
checks=[
 ('532 nm','wavelength_m',g(pp,'wavelength_m'),532e-9,1.0,'abs'),
 ('5 m','distance_m',g(pp,'distance_m'),5.0,0,'abs'),
 ('0.8 mm 束腰','waist_m',g(pp,'waist_m'),8e-4,0,'abs'),
 ('1 mW','input_w',g(pp,'input_w'),1e-3,0,'abs'),
 ('a=0.05','absorption',g(pp,'absorption'),0.05,0,'abs'),
 ('b=0.5','scattering',g(pp,'scattering'),0.5,0,'abs'),
 ('n=1.333','water_index',g(pp,'water_index'),1.333,0,'abs'),
 ('chi_T=4e-6','chi_t',g(pp,'chi_t'),4e-6,0,'abs'),
 ('epsilon=1e-6','epsilon',g(pp,'epsilon'),1e-6,0,'abs'),
 ('nu=1e-6','nu',g(pp,'nu'),1e-6,0,'abs'),
 ('omega=-3','omega',g(pp,'omega'),-3,0,'abs'),
 ('孔径1 3mm','main_radius_m',g(pp,'main_radius_m'),3e-3,0,'abs'),
 ('孔径2 0.55mm','comparison_radius_m',g(pp,'comparison_radius_m'),5.5e-4,0,'abs'),
 ('半视场 60deg','fov_deg',g(pp,'fov_deg'),60,0,'abs'),
 ('粒径 1um','diameter_m',g(pp,'diameter_m'),1e-6,0,'abs'),
 ('颗粒 n 1.4','particle_n',g(pp,'particle_n'),1.4,0,'abs'),
 ('颗粒 k 0','particle_k',g(pp,'particle_k'),0,0,'abs'),
 ('grid 288','grid',g(pp,'grid'),288,0,'abs'),
 ('window 24mm','window_m',g(pp,'window_m'),0.024,0,'abs'),
 ('响应度 0.30','responsivity_a_w',g(rr,'responsivity_a_w'),0.30,0,'abs'),
 ('耦合 0.80','coupling',g(rr,'coupling'),0.80,0,'abs'),
 ('噪声 RMS 2uA','decision_noise_rms_a',g(rr,'decision_noise_rms_a'),2e-6,0,'abs'),
 ('噪声带宽 500kHz','noise_bandwidth_hz',g(rr,'noise_bandwidth_hz'),500000,0,'abs'),
 ('比特率 1Mbps','bit_rate',g(rr,'bit_rate'),1e6,0,'abs'),
]
for name,f,v,exp,tol,mode in checks:
    ok=abs(v-exp)<=max(tol,1e-15)
    p(f'  {name:22s} {f:22s} MAT={v!r:24s} 参数表={exp!r:20s} {"OK" if ok else "DIFF"}')
cp=json.load(open(OLD+'/相机协议.json',encoding='utf-8'))
p('  相机协议: pixel=5e-6, mags=[0.06,0.03], exp=[0.5,4,20]ms, bits=12, QE=0.65, fullwell=12000, dark=0.5, read=2, bg=[500,40000,500000], tap=2e-8')
p('  -> 参数表相机行与此一致:', all([cp['pixel_m']==5e-6, cp['magnifications']==[0.06,0.03],
    cp['exposure_s']==[0.0005,0.004,0.02], cp['bits']==12, cp['quantum_efficiency']==0.65,
    cp['fullwell_e']==12000, cp['dark_e_per_s']==0.5, cp['read_e']==2,
    cp['bg_e_per_s']==[500,40000,500000], abs(cp['optical_tap']-2e-8)<1e-20]))

# 3) scattering arrival CSV: RSE, p99, mean/rms delay
p('')
p('== 5m散射到达光程权重.csv 复算 ==')
arr=rd(P+'/5m散射到达光程权重.csv')
p('  rows =', len(arr))
static=rd(P+'/5m静态CIR与BER.csv')
for k,row in enumerate(static):
    rad=float(row['radius_m'])
    sub=[a for a in arr if abs(float(a['radius_m'])-rad)<1e-12]
    t=np.array([float(a['excess_delay_s']) for a in sub]); w=np.array([float(a['power_w']) for a in sub])
    p(f'  R={rad}: n={len(sub)} (CSV arrivals={row["scatter_arrivals"]}) sumP={w.sum():.12e} vs scatter_w={row["scatter_w"]}')
    order=np.argsort(t); cw=np.cumsum(w[order]/w.sum())
    idx=int(np.searchsorted(cw,0.99)); p99=t[order][idx]
    mean=float(np.sum(t*w)/np.sum(w)); rms=float(math.sqrt(np.sum((t-mean)**2*w)/np.sum(w)))
    p(f'    p99(>=0.99) mine={p99:.6e} CSV={row["scattered_power_p99_delay_s"]} | mean mine={mean:.6e} CSV={row["mean_delay_s"]} | rms mine={rms:.6e} CSV={row["rms_delay_s"]}')
ap=np.asarray(m['s'].aperture_by_seed_w,dtype=float); p('  aperture_by_seed_w=',ap.tolist())
for k in range(ap.shape[1]):
    col=ap[:,k]; rse=100*np.std(col,ddof=1)/math.sqrt(col.size)/np.mean(col)
    rse0=100*np.std(col,ddof=0)/math.sqrt(col.size)/np.mean(col)
    p(f'    aperture {k}: mean={col.mean():.9e} RSE(ddof1)={rse:.6f}% RSE(ddof0)={rse0:.6f}% CSV={static[k]["scatter_RSE_percent"]}')
p('  s.aperture_w=', np.asarray(m['s'].aperture_w,dtype=float).tolist())

# 4) exact disk-area weighting vs analytic  (verify 0.0934%)
p('')
p('== 圆孔面积加权 vs 解析 (独立精确面积) ==')
N=288; dxt=0.024/N; wl=1.127124764323390e-3   # analytic w(L) from closed form
x=(np.arange(N)-N/2)*dxt
def pixfrac(cx,cy,rad,x0,y0,dx,dy):
    # exact area of disk∩rect via 1-D quadrature on y
    lo=max(y0,-rad); hi=min(y0+dy,rad)
    if hi<=lo: return 0.0
    def f(y):
        s=math.sqrt(max(0.0,rad*rad-y*y))
        a=max(x0,-s); b=min(x0+dx,s)
        return max(0.0,b-a)
    val,_=quad(f,lo,hi,limit=100,epsabs=1e-18,epsrel=1e-12)
    return val
for rad,row in ((3e-3,0),(0.55e-3,1)):
    tot=0.0; npix=0
    W=np.exp(-2*((x[None,:]**2)+(x[:,None]**2))/wl**2)
    band=np.where(np.abs(x)<=rad+dxt)[0]
    for i in band:
        for j in band:
            fr=pixfrac(0,0,rad,x[j]-dxt/2,x[i]-dxt/2,dxt,dxt)
            if fr>0:
                tot+=W[i,j]*fr; npix+=1
    ana=1-math.exp(-2*rad**2/wl**2)
    p(f'  R={rad*1e3:g}mm: pixels={npix} sum(W*frac)/sum(W)= {tot/W.sum():.12f} analytic={ana:.12f} rel={tot/W.sum()/ana-1:+.6e}')
    p(f'      vs 报告存档 R3/R055_rel_error 列 = {static[row]["radius_m"]} -> see 高斯传播与孔径核验.csv')
