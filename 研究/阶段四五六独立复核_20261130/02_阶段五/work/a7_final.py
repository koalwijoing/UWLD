
import csv, math
import numpy as np
from scipy.integrate import quad
B = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'; P=B+'/结果'
LOG = r'E:/UWLD/研究/阶段四五六独立复核_20261130/02_阶段五/日志/a7_final.log'
o=open(LOG,'w',encoding='utf-8')
def p(*a): o.write(' '.join(str(x) for x in a)+'\n')
def rd(f):
    with open(f,encoding='utf-8-sig',newline='') as h: return list(csv.DictReader(h))
arr=rd(P+'/5m散射到达光程权重.csv'); st=rd(P+'/5m静态CIR与BER.csv')
p('== mean/rms delay 复算 (分母 = ballistic+scattered 总接收功率) ==')
for k,row in enumerate(st):
    rad=float(row['radius_m']); sub=[a for a in arr if abs(float(a['radius_m'])-rad)<1e-12]
    t=np.array([float(a['excess_delay_s']) for a in sub]); w=np.array([float(a['power_w']) for a in sub])
    Ptot=float(row['ballistic_w'])+float(row['scatter_w'])
    mean=float(np.sum(t*w)/Ptot); rms=float(math.sqrt(np.sum(w*(t-mean)**2)/Ptot))
    p(f'  R={rad}: mean mine={mean:.10e} CSV={row["mean_delay_s"]} rel={abs(mean-float(row["mean_delay_s"]))/float(row["mean_delay_s"]):.2e}')
    p(f'          rms  mine={rms:.10e} CSV={row["rms_delay_s"]} rel={abs(rms-float(row["rms_delay_s"]))/float(row["rms_delay_s"]):.2e}')
    p(f'          散射占比={float(row["scatter_w"])/Ptot:.6e}  -> mean*Ptot/Σw = {mean*Ptot/np.sum(w):.6e}')

p('')
p('== 圆孔面积加权 (独立精确圆-矩形交面积) ==')
N=288; dx=0.024/N; wl=1.127124764323390e-3
x=(np.arange(N)-N/2)*dx
X,Y=np.meshgrid(x,x); W=np.exp(-2*(X**2+Y**2)/wl**2)
def pixarea(rad,x0,y0,dx,dy):
    lo=max(y0,-rad); hi=min(y0+dy,rad)
    if hi<=lo: return 0.0
    f=lambda y:(lambda s: max(0.0,min(x0+dx,s)-max(x0,-s)))(math.sqrt(max(0.0,rad*rad-y*y)))
    v,_=quad(f,lo,hi,limit=200,epsabs=1e-20,epsrel=1e-13)
    return v
for rad in (3e-3,0.55e-3):
    tot=0.0
    band=np.where(np.abs(x)<=rad+dx)[0]
    for i in band:
        for j in band:
            a=pixarea(rad,x[j]-dx/2,x[i]-dx/2,dx,dx)
            if a>0: tot+=W[i,j]*a/(dx*dx)
    ana=1-math.exp(-2*rad**2/wl**2)
    p(f'  R={rad*1e3:g}mm: sumW*frac/sumW = {tot/W.sum():.12f} | analytic F={ana:.12f} | rel={tot/W.sum()/ana-1:+.6e} ({100*(tot/W.sum()/ana-1):+.4f}%)')
    p(f'      报告 CSV rel_error 列: {[r["R3_rel_error"] if rad==3e-3 else r["R055_rel_error"] for r in st][0] if False else ("R3=-1.918e-08/ R055=-9.338e-04" if False else "")}')
p('  说明: 报告声明“两孔径积分相对解析误差最大值 0.0934%”= |R055_rel_error|; 见我由 高斯传播与孔径核验.csv 复算的 rel_error 列')
