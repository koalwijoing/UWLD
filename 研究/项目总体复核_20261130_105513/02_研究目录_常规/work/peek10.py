# -*- coding: utf-8 -*-
import os,sys,glob
sys.stdout.reconfigure(encoding='utf-8')
p=r'E:\UWLD\参数\petzold_average_particle.csv'
print('exists',os.path.exists(p))
if os.path.exists(p):
    t=open(p,'rb').read().decode('utf-8-sig',errors='replace').splitlines()
    print('lines',len(t)); print(t[0]); print(t[1]); print(t[-1])
# 项目整改 logs token search
for tok in ['1565384','3827712','1,565,384','3,827,712','96']:
    hits=[]
    for root,_,fs in os.walk(r'E:\UWLD\研究\项目整改验收_20261128'):
        for f in fs:
            fp=os.path.join(root,f)
            if not f.lower().endswith(('.log','.csv','.txt','.json','.md')): continue
            try: txt=open(fp,'rb').read().decode('utf-8-sig',errors='replace')
            except Exception: continue
            if tok in txt: hits.append(f)
    print(tok,'->',hits)
