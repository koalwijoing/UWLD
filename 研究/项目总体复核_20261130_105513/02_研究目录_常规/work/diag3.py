# -*- coding: utf-8 -*-
import re,sys
sys.stdout.reconfigure(encoding='utf-8')
t=open(r'E:\UWLD\uwld_parameter_equations.m','rb').read().decode('utf-8')
lines=t.splitlines()
groups=0; keys=0; klist=[]
for i,l in enumerate(lines):
    if re.match(r'^(\[")|^(")', l):
        groups+=1
        m=re.match(r'^\[(.*?)\]', l)
        if m:
            ks=[x.strip().strip('"') for x in m.group(1).split(',')]
        else:
            ks=[l.strip().strip(',').strip('"')]
        keys+=len(ks); klist+=ks
print('公式组数=',groups,'覆盖参数键=',keys)
print('keys=',klist)
# 参数帮助文件
h=open(r'E:\UWLD\uwld_parameter_help.m','rb').read().decode('utf-8')
print('--- uwld_parameter_help.m 行数', len(h.splitlines()))
print(h[:1800])
