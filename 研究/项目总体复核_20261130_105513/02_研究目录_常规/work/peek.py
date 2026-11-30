# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
targets=[
('10m新种子与失光重捕_20261128','通信汇总.csv'),
('10m新种子与失光重捕_20261128','通信逐种子.csv'),
('10m新种子与失光重捕_20261128','跟踪逐种子.csv'),
('10m滤波保护修复_20261128','验收汇总.csv'),
('10m等均功率配对回放_20261128','四档配对汇总.csv'),
('10m等均功率配对回放_20261128','有效与排除帧.csv'),
('10m译码根因_20261128','根因汇总.csv'),
('10m跟踪稳定性验证_20261127','跟踪与通信汇总.csv'),
('10m通信工作区间_20261128','10m工作区间汇总.csv'),
('10m通信工作区间_20261128','功率分档与OOK误码.csv'),
]
for d,f in targets:
    p=os.path.join(B,d,f)
    print('=====',d,f)
    t=open(p,'rb').read().decode('utf-8-sig',errors='replace').splitlines()
    for l in t[:6]: print('  ',l[:260])
    print('   ... lines=',len(t))
