
# -*- coding: utf-8 -*-
import json, os
from collections import Counter
OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
res = json.load(open(os.path.join(OUT,'work','hashres.json'),encoding='utf8'))
RES = r'E:/UWLD/研究'
def where(p):
    p = os.path.abspath(p)
    if p.lower().startswith(os.path.abspath(RES).lower()):
        rel = os.path.relpath(p, RES).replace('\\','/')
        return rel.split('/')[0]
    return 'repo-root'
for d, blk in res.items():
    c = Counter(where(x['resolved']) for x in blk['manifest'])
    cp = Counter(where(x['resolved']) for x in blk['protect'])
    print(f'== {d}')
    print('   manifest targets:', dict(c))
    print('   protect  targets:', dict(cp))
