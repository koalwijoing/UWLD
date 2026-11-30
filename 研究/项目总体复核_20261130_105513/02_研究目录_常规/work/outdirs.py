# -*- coding: utf-8 -*-
import os,sys,csv,json
sys.stdout.reconfigure(encoding='utf-8')
BASE=r'E:\UWLD\研究'
DIRS=['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128','10m译码根因_20261128','10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128','10m重捕定位改进_20261128','5m与10m同条件验证_20261127','5m动态散射_20261129','各向异性与Málaga验收_20261128','接收机与BER专项_20261128','项目整改验收_20261128']
for d in DIRS:
    dp=os.path.join(BASE,d)
    mp=None
    for f in os.listdir(dp):
        lp=f.lower()
        if lp.endswith('.csv') and ('sha256' in lp or '交付' in lp): mp=os.path.join(dp,f); break
    if not mp: continue
    rows=list(csv.reader(open(mp,'rb').read().decode('utf-8-sig').splitlines()))
    hdr=[h.lower() for h in rows[0]]
    ih=hdr.index('hash') if 'hash' in hdr else (hdr.index('sha256') if 'sha256' in hdr else -1)
    ip=0
    print('=====',d,len(rows)-1,'rows')
    seen=set()
    for r in rows[1:]:
        p=r[ip]
        ap=p if os.path.isabs(p) else os.path.join(r'E:\UWLD',p.replace('/',os.sep))
        if not os.path.exists(ap):
            ap2=os.path.join(dp,p.replace('/',os.sep))
            if os.path.exists(ap2): ap=ap2
        inside = ap.lower().startswith(dp.lower()+os.sep)
        if not inside:
            seen.add(os.path.dirname(ap))
    for x in sorted(seen): print('   OUT-DIR:',x)
