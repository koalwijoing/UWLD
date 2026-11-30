# -*- coding: utf-8 -*-
import os,sys,csv,json,re
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
OUT=r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规'
DIRS=['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128','10m译码根因_20261128',
'10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128','10m重捕定位改进_20261128',
'5m与10m同条件验证_20261127','5m动态散射_20261129','三维光强界面验收_20261128','参数公式界面验收_20261129',
'参数分类界面验收_20261128','各向异性与Málaga验收_20261128','接收机与BER专项_20261128','项目整改验收_20261128','末端散射分层_frozen']
struct=json.load(open(os.path.join(OUT,'work','struct.json'),encoding='utf-8'))
checks=[]
for f in ('rows_a.json','rows_b.json','rows_c.json'):
    checks+=json.load(open(os.path.join(OUT,'work',f),encoding='utf-8'))
refs_e=json.load(open(os.path.join(OUT,'work','refs.json'),encoding='utf-8'))
refs_k=json.load(open(os.path.join(OUT,'work','refs_kw.json'),encoding='utf-8'))

rows=[]
for d in DIRS:
    s=struct[d]; m=s['man']
    rows.append([d,'structure','文件总数','-',s['n'],'1','目录遍历'])
    rows.append([d,'structure','总大小 MB','-','%.1f'%(s['bytes']/1048576),'1','目录遍历'])
    rows.append([d,'structure','中文报告 md 数','>=1',len(s['report']),'1' if s['report'] else '0','目录遍历'])
    rows.append([d,'structure','交付清单/指纹文件','>=1',s['manifest'] or '无','1' if s['manifest'] else '0','目录遍历'])
    rows.append([d,'structure','日志文件数','-',len(s['logs']),'1' if s['logs'] else '0','目录遍历'])
    rows.append([d,'structure','数据/协议产物数(csv/mat/json)','-',len(s['data']),'1' if s['data'] else '0','目录遍历'])
    rows.append([d,'structure','图产物数','-',len(s['figs']),'1','目录遍历'])
    if s['manifest']:
        rows.append([d,'manifest','清单表头','-',m['hdr'],'1',s['manifest']])
        rows.append([d,'manifest','清单总条数','-',m['rows'],'1',s['manifest']])
        rows.append([d,'manifest','目录内条目 / 目录外条目','-','%d / %d'%(m['in_rows'],m['out_rows']),'1',s['manifest']])
        rows.append([d,'manifest','重算通过条数','= 总条数',m['hit'],'1' if m['hit']==m['rows'] else '0',s['manifest']])
        rows.append([d,'manifest','目录内 sha256/bytes 不匹配','0',len(m['mism_in']),'1' if not m['mism_in'] else '0',s['manifest']])
        rows.append([d,'manifest','目录外引用不匹配（生产源码/外部文档漂移）','0',len(m['mism_out']),'1' if not m['mism_out'] else '0',s['manifest']])
        rows.append([d,'manifest','≥200MB 仅核对 bytes 的文件','-',len(m['big']),'1','清单'])
        rows.append([d,'manifest','清单指向但不存在的文件','0',len(m['missing']),'1' if not m['missing'] else '0',s['manifest']])
        listed={(x.split('\\')[-1]) for x in m['mism_in']}
        inlist=set()
        for r in list(csv.reader(rdtext(os.path.join(B,d,s['manifest'])).splitlines()))[1:]:
            if r and r[0].strip():
                p=r[0].strip(); inlist.add(os.path.basename(p.replace('/',os.sep)))
        dp=os.path.join(B,d)
        allf=[]
        for root,_,fs in os.walk(dp):
            for f in fs: allf.append(f)
        unlisted=[f for f in allf if f not in inlist and f!=os.path.basename(s['manifest'])]
        rows.append([d,'manifest','目录内未入清单的文件','0',len(unlisted),'1' if not unlisted else '0',s['manifest']+'（未列：'+ ('; '.join(unlisted[:5]) if unlisted else '无') +'）'])
    else:
        rows.append([d,'manifest','清单总条数','>=1','无清单','0','目录遍历'])
    for c in [x for x in checks if x['dir']==d]:
        rows.append([d,c['check'],c['item'],c['expected'],c['actual'],c['pass'],c['source']])
    e=refs_e.get(d,[]); k=refs_k.get(d,[])
    docs=[x['file'] for x in e if x['cat'] in ('基金文档','顶层文档')]
    docs2=sorted({x['file'] for x in k})
    rows.append([d,'reference','基金/顶层文档按目录名精确引用','-', '; '.join(docs) if docs else '无','1','refs.json'])
    rows.append([d,'reference','基金/顶层文档按关键词引用','-', '; '.join(docs2) if docs2 else '无','1','refs_kw.json'])
with open(os.path.join(OUT,'audit_dirs.csv'),'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['dir','check','item','expected','actual','pass','source']); w.writerows(rows)
print('audit_dirs.csv rows=',len(rows))
json.dump(rows, open(os.path.join(OUT,'work','audit_rows.json'),'w',encoding='utf-8'), ensure_ascii=False)
