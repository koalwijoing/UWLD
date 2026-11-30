# -*- coding: utf-8 -*-
import json,sys,os
sys.stdout.reconfigure(encoding='utf-8')
rows=json.load(open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','audit_rows.json'),encoding='utf-8'))
for r in rows:
    if r[2]=='目录内未入清单的文件': print(r[0],'->',r[4],'|',r[5],'|',r[6])
print('---- fail counts per dir')
from collections import Counter,defaultdict
c=defaultdict(lambda:[0,0])
for r in rows:
    if r[5]=='0': c[r[0]][1]+=1
    else: c[r[0]][0]+=1
for d in c: print(d, c[d])
