# -*- coding: utf-8 -*-
import os,sys,math
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
d='10m跟踪稳定性验证_20261127'
t=table(d,'逐帧光心指令与功率.csv')
print('cols:', list(t[0].keys()))
def rms(method, radius='3'):
    suf='_r1' if radius=='3' else '_r2'
    xs=[];ys=[]
    for r in t:
        if str(r['eligible'])!='1': continue
        if str(r.get('previous'+suf+'_inside',''))!='1' and method=='previous': continue
        tx,ty=num(r['truth_x_m']),num(r['truth_y_m'])
        if tx is None or ty is None: continue
        if method=='fixed': cx,cy=num(r['fixed_x_m']),num(r['fixed_y_m'])
        elif method=='previous': cx,cy=num(r['previous_x_m']),num(r['previous_y_m'])
        elif method=='velocity': cx,cy=num(r['velocity_x_m']),num(r['velocity_y_m'])
        elif method=='guarded': cx,cy=num(r['guarded_estimate_x_m']),num(r['guarded_estimate_y_m'])
        else: continue
        if cx is None or cy is None: continue
        xs.append(cx-tx); ys.append(cy-ty)
    if not xs: return None,0
    return math.sqrt(sum(a*a+b*b for a,b in zip(xs,ys))/len(xs)), len(xs)
for m in ['fixed','previous','velocity','guarded']:
    print(m, rms(m), rms(m,'0.55'))
