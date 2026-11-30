
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射阶段四短序列_20261129/结果'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
f60 = rd('60帧精度与功率.csv')
print('60帧 cols:', list(f60[0].keys())[:24])
print('rows', len(f60))
# find C rows and worst metrics
def mx(col, filt=None):
    vals=[]
    for r in f60:
        if filt and not filt(r): continue
        try: vals.append(float(r[col]))
        except: pass
    return (min(vals), max(vals)) if vals else (None,None)
for c in list(f60[0].keys()):
    if 'rse' in c.lower() or 'l2' in c.lower() or 'se' in c.lower():
        print('  ', c, mx(c))
