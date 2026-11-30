
# -*- coding: utf-8 -*-
import json, os
OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
res = json.load(open(os.path.join(OUT,'work','hashres.json'),encoding='utf8'))
dirs = list(res.keys())
tm=tp=0
for d in dirs:
    m=res[d]['manifest']; pr=res[d]['protect']
    badm=[x for x in m if not(x['exists'] and x['bytes_ok'] and x['sha_ok'])]
    badp=[x for x in pr if not(x['exists'] and x['sha_ok'])]
    tm+=len(m); tp+=len(pr)
    print('='*72); print(d)
    print(f'  SHA256.csv rows={len(m)} ok={len(m)-len(badm)}  BAD={len(badm)}')
    print(f'  protect rows={len(pr)} ok={len(pr)-len(badp)}  BAD={len(badp)}')
    seg={}
    for x in pr: seg[x['manifest']]=seg.get(x['manifest'],0)+1
    print('   protect split:', seg)
    hows={}
    for x in m: hows[x['how']]=hows.get(x['how'],0)+1
    print('   manifest path styles:', hows)
    mb=max([x['size_mb'] for x in m+pr], default=0)
    print(f'   max row size MB={mb:.1f} -> unhashed(>=200MB)={sum(1 for x in m+pr if x.get("size_mb",0)>=200)}')
    for b in badm[:8]: print('   BADM', b['file'][:80], 'exists',b['exists'],'bytes',b['bytes_ok'],'sha',b['sha_ok'])
    for b in badp[:8]: print('   BADP', b['manifest'], b['file'][:80],'exists',b['exists'],'sha',b['sha_ok'])
    sc=[x for x in pr if x.get('self_consistent') is False]
    mc=[x for x in pr if str(x.get('match_col','')).lower()=='false']
    print('   protect self-inconsistent(exp!=shown):',len(sc),' match_col False:',len(mc))
print('TOTAL: manifest rows',tm,' protect rows',tp,' grand',tm+tp)
