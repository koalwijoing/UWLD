# -*- coding: utf-8 -*-
import os,sys,csv,json,hashlib,re
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
OUT=r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规'
DIRS=['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128','10m译码根因_20261128',
'10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128','10m重捕定位改进_20261128',
'5m与10m同条件验证_20261127','5m动态散射_20261129','三维光强界面验收_20261128','参数公式界面验收_20261129',
'参数分类界面验收_20261128','各向异性与Málaga验收_20261128','接收机与BER专项_20261128','项目整改验收_20261128','末端散射分层_frozen']

def sha(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for b in iter(lambda: f.read(8*1024*1024), b''): h.update(b)
    return h.hexdigest().upper()

def classify(rel):
    n=os.path.basename(rel); low=rel.lower(); ext=os.path.splitext(n)[1].lower()
    if low.startswith('frozen\\') or '\\frozen\\' in low or 'receiver_source' in low: return 'frozen_src'
    if ext=='.md': return 'report'
    if re.search(r'(sha256|sha-256|交付|指纹)',n.lower()) and ext in ('.csv','.txt'): return 'manifest'
    if ext=='.log' or re.search(r'(运行|复核|验收|核对|回放|终验|回归)',n) and ext=='.txt': return 'log'
    if ext in ('.png','.jpg','.svg','.pdf'): return 'figure'
    if ext=='.mat': return 'data_mat'
    if ext=='.csv': return 'data_csv'
    if ext=='.json': return 'protocol'
    if ext in ('.m','.ps1','.py'): return 'code'
    return 'other'

struct={}
for d in DIRS:
    dp=os.path.join(B,d); files=[]
    for root,_,fs in os.walk(dp):
        for f in fs:
            p=os.path.join(root,f); rel=os.path.relpath(p,dp)
            files.append({'rel':rel,'abs':p,'bytes':os.path.getsize(p),'cls':classify(rel)})
    c={}
    for f in files: c[f['cls']]=c.get(f['cls'],0)+1
    man=None
    for f in files:
        if f['cls']=='manifest' and os.sep not in f['rel']: man=f; break
    if not man:
        for f in files:
            if f['cls']=='manifest': man=f; break
    m={'rows':0,'in_rows':0,'out_rows':0,'hit':0,'in_hit':0,'out_hit':0,'mism_in':[],'mism_out':[],'big':[],'missing':[],'hdr':''}
    if man:
        rows=list(csv.reader(rdtext(man['abs']).splitlines()))
        hdr=[x.strip().lstrip('\ufeff') for x in rows[0]]
        hl=[x.lower() for x in hdr]
        ip=0
        ih=hl.index('hash') if 'hash' in hl else (hl.index('sha256') if 'sha256' in hl else 1)
        ib=hl.index('bytes') if 'bytes' in hl else (-1)
        m['hdr']=','.join(hdr)
        for r in rows[1:]:
            if not r or not r[ip].strip(): continue
            p=r[ip].strip()
            ap=p if os.path.isabs(p) else os.path.join(r'E:\UWLD',p.replace('/',os.sep))
            if not os.path.exists(ap):
                ap2=os.path.join(dp,p.replace('/',os.sep))
                if os.path.exists(ap2): ap=ap2
            inside=ap.lower().startswith(dp.lower()+os.sep)
            m['rows']+=1; m['in_rows' if inside else 'out_rows']+=1
            if not os.path.exists(ap): m['missing'].append(p); continue
            sz=os.path.getsize(ap); expb=num(r[ib]) if ib>=0 and ib<len(r) else None
            bok=(expb is None) or (abs(expb-sz)<0.5)
            if sz>=200*1024*1024:
                m['big'].append(os.path.relpath(ap,dp))
                if bok: m['hit']+=1; m['in_hit' if inside else 'out_hit']+=1
                else: (m['mism_in'] if inside else m['mism_out']).append(p+' (bytes)')
                continue
            act=sha(ap); exp=(r[ih].strip().upper() if ih<len(r) else '')
            if act==exp and bok:
                m['hit']+=1; m['in_hit' if inside else 'out_hit']+=1
            else:
                (m['mism_in'] if inside else m['mism_out']).append(p)
    struct[d]={'n':len(files),'bytes':sum(f['bytes'] for f in files),'cls':c,
               'report':[f['rel'] for f in files if f['cls']=='report'],
               'manifest':man['rel'] if man else '','man':m,
               'logs':sorted([f['rel'] for f in files if f['cls']=='log']),
               'data':[f['rel'] for f in files if f['cls'] in ('data_csv','data_mat','protocol')],
               'figs':[f['rel'] for f in files if f['cls']=='figure']}
json.dump(struct, open(os.path.join(OUT,'work','struct.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
for d in DIRS:
    s=struct[d]; m=s['man']
    print('%-30s n=%-3d %.1fMB rep=%d man=%-14s rows=%-3d in=%-3d out=%-3d hit=%-3d mismIn=%d mismOut=%d big=%d logs=%d data=%d figs=%d'%(
        d,s['n'],s['bytes']/1048576,len(s['report']),s['manifest'] or '-',m['rows'],m['in_rows'],m['out_rows'],m['hit'],len(m['mism_in']),len(m['mism_out']),len(m['big']),len(s['logs']),len(s['data']),len(s['figs'])))
