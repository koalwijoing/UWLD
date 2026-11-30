# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
for d,f in [('10m重捕定位改进_20261128','逐帧定位与功率.csv'),('10m重捕后持续跟踪_20261128','逐帧指令与接收功率.csv')]:
    p=os.path.join(B,d,f); t=open(p,'rb').read().decode('utf-8-sig',errors='replace').splitlines()
    print('=====',d,f,'rows=',len(t)-1)
    print('HDR:',t[0][:600])
    for l in t[1:3]: print('R:',l[:250])
