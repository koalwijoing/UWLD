# -*- coding: utf-8 -*-
import os,sys,json,zipfile,re
sys.stdout.reconfigure(encoding='utf-8')
DIRS=['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128','10m译码根因_20261128',
'10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128','10m重捕定位改进_20261128',
'5m与10m同条件验证_20261127','5m动态散射_20261129','三维光强界面验收_20261128','参数公式界面验收_20261129',
'参数分类界面验收_20261128','各向异性与Málaga验收_20261128','接收机与BER专项_20261128','项目整改验收_20261128','末端散射分层_frozen']
OUT=r'E:\UWLD\研究\项目总体复核_20261130_105513'
FUND=r'C:\Users\qq226\Desktop\基金'
TEXT_EXT=('.md','.txt','.json','.csv','.log','.m','.ps1','.py','.html','.svg')
refs={d:[] for d in DIRS}
def scan_file(p):
    try:
        if os.path.getsize(p)>25*1024*1024: return None
        return open(p,'rb').read().decode('utf-8',errors='replace')
    except Exception: return None
# E:\UWLD 文档
for root,dirs,fs in os.walk(r'E:\UWLD'):
    if OUT.lower() in root.lower(): dirs[:]=[]; continue
    rel=os.path.relpath(root,r'E:\UWLD')
    skip=False
    for d in DIRS:
        if rel==d or rel.startswith(d+os.sep): skip=True; break
    if skip: dirs[:]=[]; continue
    for f in fs:
        if not f.lower().endswith(TEXT_EXT): continue
        p=os.path.join(root,f)
        t=scan_file(p)
        if not t: continue
        for d in DIRS:
            if d in t: refs[d].append(('E:\\UWLD',os.path.relpath(p,r'E:\UWLD')))
n=0
for name in os.listdir(FUND):
    p=os.path.join(FUND,name)
    if not os.path.isfile(p): continue
    low=name.lower()
    txt=None
    if low.endswith(TEXT_EXT): txt=scan_file(p)
    elif low.endswith('.docx'):
        try:
            with zipfile.ZipFile(p) as z:
                xml=z.read('word/document.xml').decode('utf-8',errors='replace')
            txt=re.sub(r'<[^>]+>','',xml)
        except Exception: txt=None
    if not txt: continue
    for d in DIRS:
        if d in txt: refs[d].append(('基金',name))
json.dump(refs, open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','refs.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
for d in DIRS:
    r=refs[d]
    print('%-32s refs=%d %s'%(d,len(r),r[:4]))
