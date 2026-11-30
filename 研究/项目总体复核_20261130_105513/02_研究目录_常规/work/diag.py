# -*- coding: utf-8 -*-
import os,sys,csv
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
for d,f in [('10m跟踪稳定性验证_20261127','跟踪与通信汇总.csv'),('10m跟踪稳定性验证_20261127','逐帧光心指令与功率.csv'),
            ('10m译码根因_20261128','逐光场译码根因.csv'),('10m译码根因_20261128','四个深衰落帧.csv'),
            ('10m等均功率配对回放_20261128','逐对差值.csv')]:
    p=os.path.join(B,d,f); print('=====',d,f)
    t=rdtext(p).splitlines()
    print('  HDR:',t[0][:400])
    for l in t[1:4]: print('  R:',l[:300])
    print('  n=',len(t)-1)
print('--- branches 645810/0.4')
fw=table('10m译码根因_20261128','逐光场译码根因.csv')
bs={}
for r in fw:
    if r['wave_seed']=='645810' and r['noise_uA']=='0.4':
        bs.setdefault(r['branch'],[]).append((r['receive_seed'],r['failed_words'],r['info_errors'],r['words']))
for k,v in bs.items(): print('  ',k,v)
print('--- 跟踪 3mm methods')
v=table('10m跟踪稳定性验证_20261127','跟踪与通信汇总.csv')
for r in v: print('  ',r['cohort'],r['radius_mm'],r['method'],'valid',r.get('valid'),'outside',r.get('outside'),'ldpc_err',r.get('ldpc_err'),r.get('ldpc_errors'),'bits',r.get('ldpc_bits'),r.get('info_bits'),'bad',r.get('bad'),r.get('codewords'))
