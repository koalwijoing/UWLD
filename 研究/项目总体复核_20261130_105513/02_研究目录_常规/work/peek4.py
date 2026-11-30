# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
for d,f in [('10m通信工作区间_20261128','逐帧误码.csv'),('10m跟踪稳定性验证_20261127','逐种子有效率与低功率.csv'),
            ('10m通信工作区间_20261128','逐种子回放.csv'),('10m重捕定位改进_20261128','接收逐种子.csv')]:
    p=os.path.join(B,d,f); print('=====',d,f)
    t=open(p,'rb').read().decode('utf-8-sig',errors='replace').splitlines()
    for l in t[:3]: print('  ',l[:320])
    print('  lines=',len(t))
