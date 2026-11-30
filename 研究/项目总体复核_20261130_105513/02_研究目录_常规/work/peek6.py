# -*- coding: utf-8 -*-
import os,sys,json
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
print('== 重捕事件 646120')
for r in table('10m重捕定位改进_20261128','重捕事件.csv'):
    if r['wave_seed']=='646120': print('  ',r)
print('== 波动诊断 10m')
for r in table('5m与10m同条件验证_20261127','波动诊断.csv'):
    if r['distance_m']=='10': print('  ',r)
print('== 配对差 rows')
for r in table('5m与10m同条件验证_20261127','配对差与种子间95区间.csv'): print('  ',r)
print('== 验证.json 5m动态')
print(open(os.path.join(B,'5m动态散射_20261129','结果','验证.json'),'rb').read().decode('utf-8-sig')[:1500])
print('== 持续重捕统计 all')
for r in table('10m重捕后持续跟踪_20261128','持续重捕统计.csv'): print('  ',r)
print('== 双光斑 持续重捕统计 all')
for r in table('10m重捕后持续跟踪_20261128','双光斑压力\\持续重捕统计.csv'): print('  ',r)
