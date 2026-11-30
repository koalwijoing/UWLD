
# -*- coding: utf-8 -*-
import csv, os, math
R = r'E:/UWLD/研究/动态散射阶段三_20261129/剖面与覆盖'
def rd(n):
    with open(os.path.join(R,n),encoding='utf-8-sig',newline='') as f:
        return list(csv.DictReader(f))
pair = rd('公共随机数配对.csv')
print('--- 3mm 配对差 per comparison (max abs pct) ---')
from collections import defaultdict
agg=defaultdict(lambda:[0,0,0])
for r in pair:
    if r['region']!='3 mm 圆孔': continue
    k=(r['base'],r['candidate'])
    dp=abs(float(r['difference_pct'])); lr=float(r['matching_analog_window_landing_rms_um'] or 0)
    ess=float(r['difference_ess'] or 0)
    a=agg[k]; a[0]=max(a[0],dp); a[1]=max(a[1],lr); a[2]=max(a[2],ess)
for k,v in agg.items():
    print(f'  {k[0]:>10}->{k[1]:<10} max|dp|={v[0]:.5f}%  maxLandRMS={v[1]:.4f}um  maxESS={v[2]:.2f}')
cov = rd('分区功率与路径覆盖.csv')
r3=[float(r['rse_pct']) for r in cov if r['region']=='3 mm 圆孔']
print(f'--- 3mm RSE range: {min(r3):.2f}% ~ {max(r3):.2f}%  (n={len(r3)})')
for tag,cols in [('96mm window ever_xy12mm',('ever_xy12mm_pct',)),('96mm ever_xy48mm',('ever_xy48mm_pct',))]:
    pass
w96=[r for r in cov if r['case_name'] in ('joined96','beta44_48','beta43_48') and r['region']=='24 mm 方窗']
for c in ('ever_xy12mm_pct','ever_xy48mm_pct'):
    vs=[float(r[c]) for r in w96]; print(f'  96-case window {c}: {min(vs):.2f}~{max(vs):.2f}')
core=[r for r in cov if r['region']=='3 mm 圆孔' and r['case_name'] in ('joined96','beta44_48','beta43_48')]
for c in ('ever_xy12mm_pct','ever_xy48mm_pct'):
    vs=[float(r[c]) for r in core]; print(f'  3mm core {c}: {min(vs):.3f}~{max(vs):.3f}')
wt = rd('3mm父历史权重独立复核.csv')
ms=[float(r['max_parent_share_r3']) for r in wt]; print(f'  max_parent_share_r3 max={max(ms)*100:.3f}%')
ec=[abs(float(r['energy_error_rel'])) for r in wt]; print(f'  energy closure max={max(ec):.2e}')
# phase structure
ps = rd('0_3_6子谐波相位结构函数.csv')
by=defaultdict(list)
for r in ps:
    by[r['subharmonic_level']].append((float(r['Dx_rad2'])+float(r['Dy_rad2']))/2)
for lvl in sorted(by): print(f'  subharm {lvl}: mean(Dx,Dy) range {min(by[lvl]):.5f}~{max(by[lvl]):.5f}')
