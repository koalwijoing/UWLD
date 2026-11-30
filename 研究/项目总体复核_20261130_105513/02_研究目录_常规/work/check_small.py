# -*- coding: utf-8 -*-
import os,sys,hashlib,datetime
sys.stdout.reconfigure(encoding='utf-8')
for d in ['参数分类界面验收_20261128','三维光强界面验收_20261128','参数公式界面验收_20261129','末端散射分层_frozen']:
    dp=os.path.join(r'E:\UWLD\研究',d)
    print('=====',d)
    for f in sorted(os.listdir(dp)):
        p=os.path.join(dp,f); st=os.stat(p)
        print('  %-28s %8d  %s'%(f,st.st_size,datetime.datetime.fromtimestamp(st.st_mtime).strftime('%Y-%m-%d %H:%M:%S')))
print('--- 末端 frozen sha256')
dp=os.path.join(r'E:\UWLD\研究','末端散射分层_frozen')
for f in ['terminal_scatter_experiment.m','first_flight_strata.m']:
    h=hashlib.sha256(open(os.path.join(dp,f),'rb').read()).hexdigest().upper()
    print(' ',f,h)
print('--- refs exist?')
for rel in ['diagnostic_compatibility.json','E:/UWLD_10m散射光晕验证_20261126/正式验证_20261127/frozen/','E:/UWLD_末端散射分层_20261126/terminal_scatter_experiment.m','E:/UWLD/uwld_scatter.m','E:/UWLD/uwld_mie_sphere.m']:
    print(' ',rel, os.path.exists(rel))
