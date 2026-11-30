
import scipy.io as sio, numpy as np, json, sys
io = sio.loadmat(r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130/原始/5m通信与物理验证.mat', squeeze_me=False, struct_as_record=False)
for k,v in io.items():
    if k.startswith('__'): continue
    print(k, type(v), getattr(v,'shape',None), getattr(v,'dtype',None))
print('---- receiver / p struct fields ----')
for name in ('receiver','p'):
    if name in io:
        o=io[name]
        try:
            print(name, [(f, getattr(o[0,0],f)) for f in o[0,0]._fieldnames])
        except Exception as e: print(name,'err',e)
print('---- cir cell ----')
try:
    cir=io['cir']; print('cir shape',cir.shape)
    for i in range(cir.size):
        c=cir[0,i]
        print(i, type(c), getattr(c,'shape',None), list(c[0,0]._fieldnames) if hasattr(c[0,0],'_fieldnames') else c)
except Exception as e: print('cir err', e)
print('---- s struct ----')
s=io['s']
def show(o,pre=''):
    if hasattr(o,'_fieldnames'):
        for f in o._fieldnames:
            v=getattr(o,f)
            print(pre+f, getattr(v,'shape',None), getattr(v,'dtype',None))
show(s[0,0] if s.dtype==object else s)
