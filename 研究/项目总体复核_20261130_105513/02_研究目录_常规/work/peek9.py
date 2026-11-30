# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
print('=== 验收指标.json'); print(open(os.path.join(B,'各向异性与Málaga验收_20261128','验收指标.json'),'rb').read().decode('utf-8-sig')[:1500])
print('=== 第二次复核当前指纹.csv'); print(open(os.path.join(B,'各向异性与Málaga验收_20261128','第二次复核当前指纹.csv'),'rb').read().decode('utf-8-sig')[:1200])
print('=== 归档功率拟合 rows')
import csv
rows=list(csv.DictReader(open(os.path.join(B,'各向异性与Málaga验收_20261128','归档功率拟合.csv'),'rb').read().decode('utf-8-sig').splitlines()))
print('n=',len(rows))
b=sum(1 for r in rows if r['bounded']=='1'); lo=sum(1 for r in rows if float(r['scintillation'])<0.07080078125)
km=sum(1 for r in rows if float(r['ks_malaga'])<float(r['ks_lognormal']))
print('bounded=',b,'scint<0.0708=',lo,'ks_malaga<lognormal=',km)
for r in rows: print(' ',r['distance_m'],r['wave_seed'],r['radius_mm'],'alpha',r['alpha'],'beta',r['beta'],'ks',r['ks_malaga'][:8],r['ks_lognormal'][:8],'bounded',r['bounded'])
print('=== 方位角 CSV means')
rows=list(csv.DictReader(open(os.path.join(B,'各向异性与Málaga验收_20261128','方位角与光斑对照.csv'),'rb').read().decode('utf-8-sig').splitlines()))
from collections import defaultdict
agg=defaultdict(list)
for r in rows: agg[r['condition']].append(r)
for k,v in agg.items():
    print(' ',k,'n=',len(v),'sdx=%.4f'%(sum(float(x['center_sd_x_mm']) for x in v)/len(v)),'sdy=%.4f'%(sum(float(x['center_sd_y_mm']) for x in v)/len(v)),
          'wx=%.3f'%(sum(float(x['mean_width_x_mm']) for x in v)/len(v)),'wy=%.3f'%(sum(float(x['mean_width_y_mm']) for x in v)/len(v)))
