
import scipy.io as sio, numpy as np
base = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
d = sio.loadmat(base+r'\wave_638000_001.mat', squeeze_me=True, struct_as_record=False)
print('wave vars:', [k for k in d if not k.startswith('__')])
for k,v in d.items():
    if k.startswith('__'): continue
    print(' ', k, type(v), getattr(v,'shape',None), getattr(v,'dtype',None))
p = d['p']
print('p fields:', p._fieldnames if hasattr(p,'_fieldnames') else type(p))
for f in (p._fieldnames if hasattr(p,'_fieldnames') else []):
    val = getattr(p,f)
    print('   p.'+f, type(val).__name__, getattr(val,'shape',None), (val if np.size(val)<6 else 'arr'))
print('ball_w', d.get('ball_w'), type(d.get('ball_w')))
for k in ('ball_w','B_w','score_w','x_m','map_w'):
    v=d.get(k)
    print(' ',k,getattr(v,'shape',None), np.sum(v) if v is not None and np.size(v)<1e6 else '')
