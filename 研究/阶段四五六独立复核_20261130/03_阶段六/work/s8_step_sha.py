
import scipy.io as sio, numpy as np, os, csv, json, hashlib, pickle
RAW = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\原始'
ROOT= r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130'
RES = os.path.join(ROOT,'结果')
C = 299792458.0
NAMES=['全窗口','R3mm','R055mm']
# ---------- step size ----------
a=sio.loadmat(os.path.join(RAW,'legacy_638000_001_681001.mat'), squeeze_me=True, struct_as_record=False)
b=sio.loadmat(os.path.join(RAW,'加密步长对照.mat'), squeeze_me=True, struct_as_record=False)
ea=np.atleast_2d(a['events']); eb=np.atleast_2d(b['events'])
p=sio.loadmat(os.path.join(RAW,'wave_638000_001.mat'), squeeze_me=True, struct_as_record=False)['p']
n0=float(p.water_index)
keya={}; keyb={}
for i,row in enumerate(ea): keya.setdefault(tuple(row[:4]),i)
for i,row in enumerate(eb): keyb.setdefault(tuple(row[:4]),i)
common=sorted(set(keya)&set(keyb))
print('common keys', len(common), 'legacy rows', len(ea), 'fine rows', len(eb), 'unique keys a/b', len(keya), len(keyb))
ma=np.stack([ea[keya[k]] for k in common]); mb=np.stack([eb[keyb[k]] for k in common])
dd=(n0*(mb[:,15]-ma[:,15]) + mb[:,16]-ma[:,16])*1e12/C
print('\n== step-size (16 vs 32) recompute ==')
out=[]
for k,rg in enumerate(NAMES):
    x=a['score_w'][:,k].sum(); y=b['score_w'][:,k].sum()
    use=(ma[:,18+k]>0)&(mb[:,18+k]>0)
    out.append((rg,int(use.sum()),int((ea[:,18+k]>0).sum()),int((eb[:,18+k]>0).sum()),
                100*(y/x-1), float(np.sqrt(np.mean(dd[use]**2))), float(np.max(np.abs(dd[use])))))
    print('  %-7s common=%d coarse=%d fine=%d  dP%%=%+.6f  RMS=%.9f ps  peak=%.9f ps'%(rg,out[-1][1],out[-1][2],out[-1][3],out[-1][4],out[-1][5],out[-1][6]))
with open(os.path.join(RES,'光程步长对照.csv'), encoding='utf-8-sig') as fh: rep=list(csv.DictReader(fh))
for r in rep:
    print('  REPORTED %-7s common=%s dP%%=%.6f RMS=%.9f peak=%.9f'%(r['region'],r['common_paths'],float(r['relative_power_delta_pct']),float(r['delay_difference_RMS_ps']),float(r['delay_difference_peak_ps'])))
# power-weighted or all-path RMS?
for k,rg in enumerate(NAMES):
    use=(ma[:,18+k]>0)&(mb[:,18+k]>0)
    print('  mine all-common RMS %-7s = %.9f'%(rg, float(np.sqrt(np.mean(dd**2)))))
# ---------- max |CIR_total - sum taps| ----------
d=pickle.load(open(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work\s2.pkl','rb'))
err=[abs(r['mine']) for r in d['res'] if r['metric']=='CIR_total_delta_W']
print('\nmax |CIR_total - sum taps| = %.6e W  (n=%d)'%(max(err),len(err)))
rel=[abs(r['rep'])/max(abs(q['rep']) for q in d['res'] if q['metric']=='CIR_total_W') for r in d['res'] if r['metric']=='CIR_total_W']
print('max abs err relative to max total =', max(abs(r['mine'])/2.6813380268387155e-05 for r in d['res'] if r['metric']=='CIR_total_delta_W'))
# ---------- SHA256 ----------
def sha(fp):
    h=hashlib.sha256()
    with open(fp,'rb') as f:
        for ch in iter(lambda: f.read(1<<20), b''): h.update(ch)
    return h.hexdigest().upper()
with open(os.path.join(ROOT,'SHA256.csv'), encoding='utf-8-sig') as fh: sh=list(csv.DictReader(fh))
print('\nSHA256.csv rows', len(sh))
bad=[]; miss=[]; sz=0
for r in sh:
    fp=os.path.join(ROOT,r['file'].replace('/','\\'))
    if not os.path.exists(fp): miss.append(r['file']); continue
    ds=os.path.getsize(fp); mine=sha(fp)
    if mine!=r['sha256'].upper() or str(ds)!=str(r['bytes']): bad.append((r['file'],mine,r['sha256'],ds,r['bytes']))
print('  recomputed OK', len(sh)-len(bad)-len(miss), 'mismatch', len(bad), 'missing', len(miss))
for x in bad[:6]: print('   BAD', x)
for x in miss[:6]: print('   MISSING', x)
with open(os.path.join(ROOT,'读取输入SHA256复核.csv'), encoding='utf-8-sig') as fh: rd=list(csv.DictReader(fh))
print('\n读取输入SHA256复核.csv rows', len(rd))
n_before_eq=sum(1 for r in rd if r['before'].upper()==r['after'].upper())
n_flag=sum(1 for r in rd if r['match']=='True')
print('  before==after', n_before_eq, ' match=True', n_flag)
okc=0; badc=0; nf=0
for r in rd:
    fp=r['file']
    if os.path.exists(fp):
        nf+=1
        if sha(fp)==r['after'].upper(): okc+=1
        else: badc+=1
print('  files existing on disk', nf, ' recomputed==after', okc, ' mismatch', badc)
# 运行前输入指纹
with open(os.path.join(ROOT,'运行前输入指纹.csv'), encoding='utf-8-sig') as fh: fp=list(csv.DictReader(fh))
print('运行前输入指纹 rows', len(fp), 'all SHA256 algo?', all(r['Algorithm']=='SHA256' for r in fp))
ok=sum(1 for r in fp if os.path.exists(r['Path']) and sha(r['Path'])==r['Hash'].upper())
print('  fingerprints OK', ok, 'of', len(fp))
