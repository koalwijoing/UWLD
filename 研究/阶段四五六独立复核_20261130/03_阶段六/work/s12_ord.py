
import scipy.io as sio, numpy as np, os, json, csv
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
C=299792458.0
NAMES=['全窗口','R3mm','R055mm']
# ordinary share for 638000 frame1 legacy
tot=np.zeros(3); ordw=np.zeros(3)
for g in (681001,681002,681003,681004):
    q=sio.loadmat(os.path.join(RAW,'legacy_638000_001_%d.mat'%g), squeeze_me=True, struct_as_record=False)
    e=np.atleast_2d(q['events']); b=e[:,2].astype(int)
    for r in range(3):
        m=e[:,18+r]>0; tot[r]+=e[m,17].sum(); ordw[r]+=e[m&(b==1),17].sum()
print('ordinary power share of scatter (638000 f1 legacy):', [round(100*ordw[r]/tot[r],3) for r in range(3)])
print('ordinary record count 638000 f1 legacy:', sum(int((sio.loadmat(os.path.join(RAW,'legacy_638000_001_%d.mat'%g),squeeze_me=True,struct_as_record=False)['events'][:,2]==1).sum()) for g in (681001,681002,681003,681004)))
# resolved flags in paired CSV
with open(os.path.join(RES,'时延分布配对差.csv'), encoding='utf-8-sig') as f: rr=list(csv.DictReader(f))
print('paired rows', len(rr), 'distinct resolved values', sorted({r['resolved'] for r in rr}))
# t p-value for z=6.10 dof3
from scipy.stats import t as td
for z in (6.10,2.89,1.99):
    print('z=%.2f dof=3 two-sided p=%.5f'%(z, 2*td.sf(z,3)))
print('crit', td.ppf(1-0.05/756,3))
# tap gain min/max for sanity of bin_gain scale
g=[float(r['bin_gain']) for r in csv.DictReader(open(os.path.join(RES,'CIR逐阶抽头.csv'),encoding='utf-8-sig'))]
print('bin_gain range %.6e .. %.6e'%(min(g),max(g)))
