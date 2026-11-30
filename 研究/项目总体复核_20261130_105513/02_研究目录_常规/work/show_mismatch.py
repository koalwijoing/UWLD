# -*- coding: utf-8 -*-
import json,sys,os
sys.stdout.reconfigure(encoding='utf-8')
inv=json.load(open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','inventory.json'),encoding='utf-8'))
for d,rec in inv.items():
    v=rec['verify']
    if v['mismatch'] or v['skipped_big']:
        print('=====',d,'hdr=',v['header'],'rows=',v['rows'],'pass=',v['pass'])
        for m in v['mismatch']:
            print('  MISMATCH',m['kind'],os.path.basename(m['path']))
            print('     exp:',m['exp'][:150])
            print('     act:',m['act'][:150])
        for b in v['skipped_big']: print('  BIG(no sha):',os.path.basename(b))
