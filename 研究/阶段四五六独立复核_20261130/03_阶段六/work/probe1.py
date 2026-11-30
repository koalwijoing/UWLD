
import scipy.io as sio, numpy as np, sys
base = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
d = sio.loadmat(base+r'\legacy_638000_001_681001.mat', squeeze_me=False, struct_as_record=False)
for k,v in d.items():
    if k.startswith('__'): continue
    print('VAR', k, type(v).__name__, getattr(v,'shape',None), getattr(v,'dtype',None))
ev = d.get('events')
print('events shape', ev.shape, 'dtype', ev.dtype)
if hasattr(ev,'dtype') and ev.dtype.names:
    for n in ev.dtype.names:
        print('  col', n, ev[n].dtype, ev[n].shape)
h = d.get('history')
print('history', type(h), getattr(h,'shape',None), getattr(h,'dtype',None))
