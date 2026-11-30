# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
T=[('10m滤波保护修复_20261128','配对验收_645810.csv'),('10m译码根因_20261128','逐光场译码根因.csv'),
('项目整改验收_20261128','相位谱格点对照.csv'),('项目整改验收_20261128','相函数接收功率对照.csv'),
('5m动态散射_20261129','结果\\配对功率汇总.csv'),('5m动态散射_20261129','结果\\逐种子功率与能量.csv'),
('10m等均功率配对回放_20261128','按光场汇总.csv'),('接收机与BER专项_20261128','物理噪声方差核对.csv'),
('10m通信工作区间_20261128','各波动种子工作区间.csv'),('10m重捕后持续跟踪_20261128','接收逐种子.csv'),
('10m重捕后持续跟踪_20261128','双光斑压力\\接收逐种子.csv'),('10m重捕定位改进_20261128','接收逐种子.csv'),
('10m通信工作区间_20261128','逐种子回放.csv'),('10m跟踪稳定性验证_20261127','逐种子通信误码.csv')]
for d,f in T:
    p=os.path.join(B,d,f)
    print('=====',d,f, os.path.exists(p))
    if not os.path.exists(p): continue
    t=open(p,'rb').read().decode('utf-8-sig',errors='replace').splitlines()
    for l in t[:5]: print('  ',l[:300])
    print('   lines=',len(t))
