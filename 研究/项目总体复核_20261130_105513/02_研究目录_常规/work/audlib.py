# -*- coding: utf-8 -*-
import os, sys, csv, json
sys.stdout.reconfigure(encoding='utf-8')
B = r'E:\UWLD\研究'
ROWS = []

def rdtext(p):
    if not os.path.exists(p): return ''
    for enc in ('utf-8-sig','utf-8','gb18030'):
        try: return open(p,'rb').read().decode(enc)
        except Exception: pass
    return open(p,'rb').read().decode('utf-8','replace')

def table(d, f, base=None):
    p = os.path.join(base or B, d, f) if base is None else os.path.join(base, d, f)
    if not os.path.exists(p): return None
    rows = list(csv.reader(rdtext(p).splitlines()))
    if not rows: return None
    hdr = [c.strip().lstrip('\ufeff') for c in rows[0]]
    out = []
    for r in rows[1:]:
        if not r: continue
        out.append({hdr[i]: (r[i].strip() if i < len(r) else '') for i in range(len(hdr))})
    return out

def num(x):
    try:
        s = str(x).strip()
        if s in ('','NaN','nan'): return None
        return float(s)
    except Exception: return None

def add(d, check, item, expected, actual, ok, source):
    ROWS.append({'dir':d,'check':check,'item':str(item),'expected':str(expected),
                 'actual':str(actual),'pass':'1' if ok else '0','source':source})

def chk(d, check, item, expected, actual, source, tol=0.0, rel=False):
    e = num(expected)
    a = num(actual)
    if e is None or a is None:
        ok = (str(expected).strip() == str(actual).strip())
    elif rel:
        ok = abs(a-e) <= abs(e)*tol if e != 0 else abs(a) <= tol
    else:
        ok = abs(a-e) <= tol
    add(d,check,item,expected,actual,ok,source); return ok

def cnt(d, check, item, expected, actual, source):
    ok = (num(expected) == num(actual))
    add(d,check,item,expected,actual,ok,source); return ok

def findrow(rows, **kw):
    if rows is None: return None
    for r in rows:
        ok = True
        for k,v in kw.items():
            if str(r.get(k,'')).strip() != str(v).strip(): ok=False; break
        if ok: return r
    return None

def rows_of(rows, **kw):
    out = []
    if rows is None: return out
    for r in rows:
        ok = True
        for k,v in kw.items():
            if str(r.get(k,'')).strip() != str(v).strip(): ok=False; break
        if ok: out.append(r)
    return out

def token_in(dirs, token):
    """在给定目录的文本类文件中查找 token，返回命中文件列表。"""
    hits = []
    for d in dirs:
        base = os.path.join(B, d) if not os.path.isabs(d) else d
        if not os.path.isdir(base): continue
        for root, _, fs in os.walk(base):
            for f in fs:
                if not f.lower().endswith(('.csv','.log','.txt','.json','.md')): continue
                p = os.path.join(root,f)
                try:
                    if os.path.getsize(p) > 40*1024*1024: continue
                    t = rdtext(p)
                except Exception: continue
                if token in t:
                    hits.append(os.path.relpath(p, B))
                    if len(hits) >= 3: return hits
    return hits

def tok(d, check, item, token, dirs, source):
    h = token_in(dirs, token)
    add(d, check, item, 'token '+token, ('found: '+h[0]) if h else 'NOT FOUND', bool(h), source)
    return bool(h)

def dump(path):
    json.dump(ROWS, open(path,'w',encoding='utf-8'), ensure_ascii=False, indent=1)
    print('rows=',len(ROWS),'->',path)
    nf = [r for r in ROWS if r['pass']=='0']
    print('FAIL rows=',len(nf))
    for r in nf: print('  FAIL',r['dir'],'|',r['item'],'| exp',r['expected'],'| act',r['actual'])
