# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
for d,fs in [('各向异性与Málaga验收_20261128',['数值终验.log','数学验收.log','方向性终验.log','界面终验.log','最终界面验收.log','界面回归.log','界面验收.log','方向性验收.log']),
             ('接收机与BER专项_20261128',['constant.log','constant_final.log','ldpc.log','archive.log','UI.log','plots.log']),
             ('项目整改验收_20261128',['最终交付数值验收.log','最终交付界面验收.log','数值终验.log','R2025a数值终验.log','R2025a界面终验.log','数值验收.log','数值复验.log','最终数值验收.log','界面验收.log'])]:
    for f in fs:
        p=os.path.join(B,d,f)
        print('=====',d,f)
        print(open(p,'rb').read().decode('utf-8-sig',errors='replace')[:700] if os.path.exists(p) else 'MISSING')
