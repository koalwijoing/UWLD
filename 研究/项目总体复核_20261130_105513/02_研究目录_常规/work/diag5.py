# -*- coding: utf-8 -*-
import os,sys
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
d='10m重捕定位改进_20261128'
t=table(d,'逐帧定位与功率.csv')
rows=[r for r in t if r['wave_seed']=='646232' and r['scenario']=='stress']
print('rows',len(rows))
for rad,col in [('8','r8_position_error_m'),('16','r16_position_error_m')]:
    sel=[r for r in rows if int(num(r['frame0']))>=54]
    bad=[r for r in sel if (num(r[col]) or 0)>8.3333e-4]
    print(rad,'win',len(sel),'bad',len(bad))
# 长失光首次位置恢复时间: first 3 consecutive <=0.833mm after frame 51
for rad,pre in [('8','r8'),('16','r16')]:
    col=pre+'_position_error_m'
    for r in rows:
        f=int(num(r['frame0']))
        if f<51: continue
        if all((num(x[col]) or 9)<=8.3333e-4 for x in rows if f<=int(num(x['frame0']))<f+3):
            print(rad,'first 3-frame recovery at frame',f,'=>',(f-51)*40,'ms'); break
