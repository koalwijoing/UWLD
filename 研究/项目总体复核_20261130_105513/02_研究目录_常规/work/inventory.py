# -*- coding: utf-8 -*-
import os, sys, json, csv, hashlib, re
sys.stdout.reconfigure(encoding='utf-8')
BASE = r'E:\UWLD\研究'
OUT  = r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work'
DIRS = ['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128',
'10m译码根因_20261128','10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128',
'10m重捕定位改进_20261128','5m与10m同条件验证_20261127','5m动态散射_20261129','三维光强界面验收_20261128',
'参数公式界面验收_20261129','参数分类界面验收_20261128','各向异性与Málaga验收_20261128',
'接收机与BER专项_20261128','项目整改验收_20261128','末端散射分层_frozen']

REPORT_EXT = '.md'
def sha256_file(p, limit=None):
    h = hashlib.sha256()
    with open(p,'rb') as f:
        while True:
            b = f.read(8*1024*1024)
            if not b: break
            h.update(b)
    return h.hexdigest().upper()

def cls_of(name, rel):
    low = rel.lower()
    ext = os.path.splitext(name)[1].lower()
    if low.startswith('frozen\\') or '\\frozen\\' in low or 'receiver_source' in low:
        return 'frozen_src'
    if ext in ('.md',): return 'report'
    if ext in ('.csv',) and re.search(r'(sha256|sha-256|交付|指纹|manifest)', name.lower()): return 'manifest'
    if ext in ('.log','.txt') and re.search(r'(sha256|交付|指纹)', name.lower()): return 'manifest'
    if ext == '.log' or re.search(r'(运行|复核|验收|核对|回放|终验|回归|历史)', name) and ext=='.txt': return 'log'
    if ext in ('.png','.jpg','.svg','.pdf'): return 'figure'
    if ext == '.mat': return 'data_mat'
    if ext == '.csv': return 'data_csv'
    if ext == '.json': return 'protocol'
    if ext in ('.m','.ps1','.py'): return 'code'
    return 'other'

def files_in(d):
    out=[]
    for root,dirs,fs in os.walk(d):
        for f in fs:
            p = os.path.join(root,f)
            rel = os.path.relpath(p,d)
            st = os.stat(p)
            out.append({'rel':rel,'abs':p,'bytes':st.st_size,'cls':cls_of(f,rel)})
    return out

def find_manifest(files):
    cands = [f for f in files if f['cls']=='manifest' and os.sep not in f['rel']]
    if not cands:
        cands = [f for f in files if f['cls']=='manifest']
    # prefer largest-name containing SHA256 / 交付
    cands.sort(key=lambda f:(('sha256' not in f['rel'].lower() and '交付' not in f['rel']), f['rel']))
    return cands[0]['abs'] if cands else None

def read_rows(mp):
    raw = open(mp,'rb').read()
    for enc in ('utf-8-sig','utf-8','gb18030'):
        try:
            txt = raw.decode(enc); break
        except Exception: continue
    else:
        txt = raw.decode('utf-8','replace')
    lines = [l for l in txt.splitlines() if l.strip()]
    rows = list(csv.reader(lines))
    return rows

def parse_manifest(mp):
    rows = read_rows(mp)
    if not rows: return None, [], 'empty'
    hdr = [c.strip().lstrip('\ufeff') for c in rows[0]]
    hl = [c.lower() for c in hdr]
    def idx(names):
        for n in names:
            if n in hl: return hl.index(n)
        return -1
    i_hash = idx(['sha256','hash','sha-256','sha256sum'])
    i_path = idx(['path','file','文件','路径','filename'])
    i_bytes = idx(['bytes','size','长度','大小'])
    # headerless fallback: path,bytes,sha256
    if i_path<0 and len(rows[0])>=2:
        hdr = ['path','bytes','sha256'][:len(rows[0])]
        hl=[h.lower() for h in hdr]; i_path=0; i_hash=1
        i_bytes = 2 if len(rows[0])>2 else -1
        data_rows = rows
    else:
        data_rows = rows[1:]
    entries=[]
    for r in data_rows:
        if not r: continue
        def get(i):
            return r[i].strip() if i>=0 and i<len(r) else ''
        entries.append({'path':get(i_path),'hash':get(i_hash),'bytes':get(i_bytes)})
    return {'hdr':hdr,'hash_col':i_hash,'bytes_col':i_bytes,'path_col':i_path}, entries, enc_name(rows)

def enc_name(rows): return 'n/a'

inv={}
for d in DIRS:
    dp = os.path.join(BASE,d)
    fs = files_in(dp)
    mp = find_manifest(fs)
    rec = {'dir':d,'path':dp,'n_files':len(fs),'size_bytes':sum(f['bytes'] for f in fs),
           'manifest':os.path.relpath(mp,dp) if mp else '', 'files':[]}
    for f in fs:
        rec['files'].append({'rel':f['rel'],'bytes':f['bytes'],'cls':f['cls']})
    # manifest verification
    ver={'rows':0,'pass':0,'mismatch':[],'missing':[],'skipped_big':[],'outside':0,'header':'','ok':False}
    if mp:
        info, entries, _ = parse_manifest(mp)
        ver['header']=','.join(info['hdr']) if info else ''
        for e in entries:
            p = e['path']
            if not p: continue
            if os.path.isabs(p):
                ap = p
            else:
                ap = os.path.join(r'E:\UWLD', p.replace('/', os.sep))
            if not os.path.exists(ap):
                # try relative to the dir itself
                ap2 = os.path.join(dp, p.replace('/', os.sep))
                if os.path.exists(ap2): ap=ap2
            ver['rows']+=1
            if not os.path.exists(ap):
                ver['missing'].append(p); continue
            if not ap.lower().startswith(dp.lower()+os.sep):
                ver['outside']+=1
            sz = os.path.getsize(ap)
            exp_b = e['bytes']
            b_ok = True
            if exp_b:
                try: b_ok = (int(exp_b)==sz)
                except Exception: b_ok=None
            if sz >= 200*1024*1024:
                ver['skipped_big'].append(p)
                if b_ok is True: ver['pass']+=1
                else: ver['mismatch'].append({'path':p,'kind':'bytes','exp':exp_b,'act':sz})
                continue
            try:
                act = sha256_file(ap)
            except Exception as ex:
                ver['mismatch'].append({'path':p,'kind':'read_error','exp':e['hash'],'act':str(ex)}); continue
            h_ok = (act.upper()==e['hash'].upper().replace(' ','').strip())
            if h_ok and (b_ok is not False):
                ver['pass']+=1
            else:
                ver['mismatch'].append({'path':p,'kind':'sha256' if not h_ok else 'bytes','exp':e['hash']+'/'+str(exp_b),'act':act+'/'+str(sz)})
    rec['verify']=ver
    inv[d]=rec
    print(f"{d}\tfiles={rec['n_files']}\tsize={rec['size_bytes']}\tmanifest={rec['manifest']}\trows={ver['rows']}\tpass={ver['pass']}\tmiss={len(ver['missing'])}\tmism={len(ver['mismatch'])}\tbig={len(ver['skipped_big'])}\tout={ver['outside']}")

json.dump(inv, open(os.path.join(OUT,'inventory.json'),'w',encoding='utf-8'), ensure_ascii=False, indent=1)
print('WROTE inventory.json')
