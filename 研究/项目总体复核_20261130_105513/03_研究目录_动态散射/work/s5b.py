
# -*- coding: utf-8 -*-
import csv, os, statistics as st, collections
R = r'E:/UWLD/研究/动态散射阶段四短序列_20261129/结果'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
w = rd('宽度误差溯源与配对矩诊断.csv')
def col(n):
    out=[]
    for r in w:
        try: out.append(float(r[n]))
        except: pass
    return out
v=col('outer_y2_variance_over_total'); print('outer_y2 ratio: median=%.5f min=%.5f max=%.5f'%(st.median(v),min(v),max(v)))
print('center width RSE max=%.4f%%'%max(col('center_direct_y_rse_pct')))
v=col('cv_moment_y_rse_pct'); print('cv moment y RSE range=%.3f%%~%.3f%%'%(min(v),max(v)))
print('cv-high width diff=', ['%.3f'%x for x in col('cv_minus_high_budget_width_y_pct')])
p = rd('25和50fps相位连续性.csv')
print('25/50fps rows=%d maxL2=%.4f%% maxCentroid=%.5f px'%(len(p),max(float(r['l2_relative_error_pct']) for r in p),max(float(r['centroid_difference_px']) for r in p)))
cb = rd('C与B的3mm差额.csv')
agg=collections.defaultdict(list); res=0
for r in cb:
    agg[r['seed']].append(float(r['difference_nW']))
    res += (r['simultaneous_resolved'].strip().lower()=='true')
for k,v in sorted(agg.items()):
    print('  seed %s mean=%.3f nW median=%.3f n=%d'%(k,sum(v)/len(v),st.median(v),len(v)))
print('  simultaneous_resolved count =',res,'of',len(cb))
