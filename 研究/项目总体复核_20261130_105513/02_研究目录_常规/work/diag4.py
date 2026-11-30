# -*- coding: utf-8 -*-
import re,sys
sys.stdout.reconfigure(encoding='utf-8')
t=open(r'E:\UWLD\uwld_parameter_equations.m','rb').read().decode('utf-8')
lines=t.splitlines()
covered=[]; groups=0
for l in lines:
    if not (l.startswith('[') or l.startswith('"')):
        continue
    left = l.split(", '")[0]
    ks = re.findall(r'"([a-z0-9_]+)"', left)
    if not ks: continue
    groups+=1; covered+=ks
print('公式组数 =',groups,' 覆盖键数 =',len(covered),' 去重 =',len(set(covered)))
h=open(r'C:\Users\qq226\.dsh\dsh-runtimes\placeholder','rb') if False else open(r'E:\UWLD\uwld_parameter_help.m','rb').read().decode('utf-8')
rows=[l for l in h.splitlines() if re.match(r"^'[a-z0-9_]+',\d,", l)]
keys=[re.match(r"^'([a-z0-9_]+)'", l).group(1) for l in rows]
grp=re.search(r'groups = \[(.*?)\];', h)
print('帮助控件总数 =',len(keys),' 分组数 =',len(re.findall(r'"[^"]+"', grp.group(1))) if grp else '?')
print('分组=',grp.group(1) if grp else '')
notcov=[k for k in keys if k not in covered]
print('无公式(纯文本)控件 =',len(notcov), notcov)
cov_only=[k for k in covered if k not in keys]
print('公式覆盖但不在帮助中的键 =',len(cov_only), cov_only)
