
# -*- coding: utf-8 -*-
import csv, os
OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
for name, expcols in (('audit_dynamic.csv',7),('dir_status_dynamic.csv',10)):
    with open(os.path.join(OUT,name),encoding='utf-8-sig',newline='') as f:
        rows=list(csv.reader(f))
    print(f'{name}: rows={len(rows)-1} cols={len(rows[0])} allcols_ok={all(len(r)==expcols for r in rows)}')
    print('   header:', rows[0])
    if name=='audit_dynamic.csv':
        from collections import Counter
        print('   check dist:', dict(Counter(r[1] for r in rows[1:])))
        print('   pass dist:', dict(Counter(r[5] for r in rows[1:])))
        print('   dir dist:', dict(Counter(r[0] for r in rows[1:])))
    else:
        for r in rows[1:]:
            print(f"   {r[0]}: status={r[1]} md={r[2]} manifest_files={r[3]} rows={r[4]} pass={r[5]} big_unhashed={r[6]} logs={r[7]} size={r[8]}MB")
