# -*- coding: utf-8 -*-
import json,sys,os
sys.stdout.reconfigure(encoding='utf-8')
r=json.load(open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','refs.json'),encoding='utf-8'))
for d,v in r.items():
    print('==',d)
    for x in v: print('   [%s|%s] %s'%(x['src'],x['cat'],x['file']))
