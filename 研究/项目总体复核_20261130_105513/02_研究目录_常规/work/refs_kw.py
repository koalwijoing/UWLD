# -*- coding: utf-8 -*-
import os,sys,json,zipfile,re
sys.stdout.reconfigure(encoding='utf-8')
KW={'10m新种子与失光重捕_20261128':['失光重捕','新种子'],
'10m滤波保护修复_20261128':['滤波保护修复','滤波保护'],
'10m等均功率配对回放_20261128':['等均功率','等平均功率'],
'10m译码根因_20261128':['译码根因'],
'10m跟踪稳定性验证_20261127':['跟踪稳定性'],
'10m通信工作区间_20261128':['通信工作区间','工作区间'],
'10m重捕后持续跟踪_20261128':['重捕后持续跟踪','持续跟踪'],
'10m重捕定位改进_20261128':['重捕定位改进','重捕定位'],
'5m与10m同条件验证_20261127':['同条件'],
'5m动态散射_20261129':['5m动态散射','动态散射'],
'三维光强界面验收_20261128':['三维光强'],
'参数公式界面验收_20261129':['参数公式'],
'参数分类界面验收_20261128':['参数分类'],
'各向异性与Málaga验收_20261128':['各向异性','Málaga'],
'接收机与BER专项_20261128':['接收机与BER','BER专项'],
'项目整改验收_20261128':['项目整改'],
'末端散射分层_frozen':['末端散射分层','首次碰撞分层']}
FUND=r'C:\Users\qq226\Desktop\基金'
TOPD=r'E:\UWLD'
docs=[]
for name in os.listdir(FUND):
    p=os.path.join(FUND,name); low=name.lower()
    if os.path.isfile(p) and low.endswith(('.md','.txt')):
        docs.append(('基金',name,open(p,'rb').read().decode('utf-8',errors='replace')))
    elif os.path.isfile(p) and low.endswith('.docx'):
        try:
            with zipfile.ZipFile(p) as z: xml=z.read('word/document.xml').decode('utf-8',errors='replace')
            docs.append(('基金',name,re.sub(r'<[^>]+>','',xml)))
        except Exception: pass
for name in os.listdir(TOPD):
    p=os.path.join(TOPD,name)
    if os.path.isfile(p) and name.lower().endswith(('.md','.txt')):
        docs.append(('UWLD顶层',name,open(p,'rb').read().decode('utf-8',errors='replace')))
res={}
for d,kws in KW.items():
    hits=[]
    for src,name,txt in docs:
        for k in kws:
            if k in txt: hits.append({'src':src,'file':name,'kw':k}); break
    res[d]=hits
json.dump(res, open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','refs_kw.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
for d,h in res.items():
    print('%-30s %d  %s'%(d,len(h),[x['file'] for x in h][:4]))
