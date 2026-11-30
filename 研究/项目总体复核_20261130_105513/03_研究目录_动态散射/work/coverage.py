
# -*- coding: utf-8 -*-
import json, os
OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
inv = json.load(open(os.path.join(OUT,'work','inventory.json'),encoding='utf8'))
res = json.load(open(os.path.join(OUT,'work','hashres.json'),encoding='utf8'))
BASE = r'E:/UWLD'; RES = os.path.join(BASE,'研究')
report = []
for d in inv:
    files = {r[0]: r[1] for r in inv[d]}
    covered = set()
    for x in res[d]['manifest']:
        p = os.path.abspath(x['resolved'])
        if p.lower().startswith(os.path.join(RES,d).lower().replace('\\','/') if False else os.path.abspath(os.path.join(RES,d)).lower()):
            covered.add(os.path.relpath(p, os.path.join(RES,d)).replace('\\','/'))
    missing = sorted(set(files) - covered)
    extra = sorted(covered - set(files))
    mb_missing = sum(files[m] for m in missing)/1048576.0
    report.append({'dir':d,'n_files':len(files),'n_covered':len(covered),
                   'missing_count':len(missing),'missing_mb':round(mb_missing,2),
                   'missing':missing,'extra':extra,
                   'size_mb':round(sum(files.values())/1048576.0,2)})
json.dump(report, open(os.path.join(OUT,'work','coverage.json'),'w',encoding='utf8'), ensure_ascii=False, indent=1)
for r in report:
    print(f"{r['dir']}: files={r['n_files']} covered={r['n_covered']} missing={r['missing_count']} ({r['missing_mb']}MB)")
    print('   ', ', '.join(r['missing'][:30]))
