# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究\10m译码根因_20261128'
for f in ['0.40uA导频估计敏感性.csv','0.45uA理想居中且已知接收参数.csv','导频复核.log','双理想对照.log','光场复核.log','汇总.log','译码_1.log','独立复核.log']:
    p=os.path.join(B,f); print('=====',f)
    print(open(p,'rb').read().decode('utf-8-sig',errors='replace')[:1200])
