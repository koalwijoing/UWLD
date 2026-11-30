# -*- coding: utf-8 -*-
import os,sys
sys.stdout.reconfigure(encoding='utf-8')
B=r'E:\UWLD\研究'
def rd(p):
    for e in ('utf-8-sig','utf-8','gb18030'):
        try: return open(p,'rb').read().decode(e)
        except Exception: pass
    return ''
TOK=['3.6978','3.9025','3.9693','3.797','8.428','0.338','46.49','41.8','1565384','1,565,384','3.4044','451925','451,925','1.48e-14','1.48×10','0.07080078125','599,781','3.393906','3.394']
for t in TOK:
    hits=[]
    for d in os.listdir(B):
        dp=os.path.join(B,d)
        if not os.path.isdir(dp): continue
        for root,_,fs in os.walk(dp):
            for f in fs:
                if not f.lower().endswith(('.csv','.log','.txt','.json','.md')): continue
                p=os.path.join(root,f)
                if os.path.getsize(p)>30*1024*1024: continue
                try: txt=rd(p)
                except Exception: continue
                if t in txt:
                    hits.append(os.path.relpath(p,B))
                    if len(hits)>=3: break
            if len(hits)>=3: break
        if len(hits)>=3: break
    print(t,'->',hits)
