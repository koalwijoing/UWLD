# -*- coding: utf-8 -*-
import os,sys
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
d='10m重捕定位改进_20261128'
fr=table(d,'逐帧定位与功率.csv')
rows=[x for x in fr if x['wave_seed']=='646120' and x['scenario']=='stress']
for x in rows:
    f=int(num(x['frame0']))
    if 49<=f<=66:
        print(f, 'r8_err',x['r8_position_error_m'][:12],'r16_err',x['r16_position_error_m'][:12],'r8_state',x['r8_state'],'r16_state',x['r16_state'],'dark',x['dark'])
