
# -*- coding: utf-8 -*-
import os, json, csv, hashlib
BASE = r'E:/UWLD'; RES = os.path.join(BASE,'研究'); OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
dirs = ['动态散射阶段一二_20261129','动态散射阶段三_20261129','动态散射阶段三预算补充_20261129',
        '动态散射阶段四短序列_20261129','动态散射估计器与应用验收_20261129','阶段四配对功率矩独立验收_20261130']
def sha256(p):
    h = hashlib.sha256()
    with open(p,'rb') as f:
        for c in iter(lambda: f.read(4*1024*1024), b''): h.update(c)
    return h.hexdigest()
def resolve(raw, d):
    s = raw.strip().replace('\\','/')
    if os.path.isabs(s): return s, 'abs'
    if s.startswith('研究/'): return os.path.join(BASE, s), '研究/'
    dp = os.path.join(RES, d, s)
    if os.path.exists(dp): return dp, 'dir-relative'
    bp = os.path.join(BASE, s)
    if os.path.exists(bp): return bp, 'repo-root'
    return dp, 'unresolved'
def read_csv(p):
    with open(p,'r',encoding='utf-8-sig',newline='') as f: return list(csv.reader(f))

results = {d:{'manifest':[], 'protect':[]} for d in dirs}
for d in dirs:
    p = os.path.join(RES,d,'SHA256.csv')
    if not os.path.exists(p): continue
    rows = read_csv(p)
    for r in rows[1:]:
        if not r or not r[0].strip(): continue
        f = r[0].strip(); full, how = resolve(f,d)
        exp_b = int(r[1]) if len(r)>1 and r[1].strip().isdigit() else None
        exp_h = r[2].strip() if len(r)>2 else ''
        ex = os.path.exists(full); ab = os.path.getsize(full) if ex else None
        ah = sha256(full) if ex else None
        results[d]['manifest'].append({'file':f,'resolved':full,'how':how,'exists':ex,
          'exp_bytes':exp_b,'act_bytes':ab,'bytes_ok':(exp_b==ab) if ex else False,
          'exp_sha':exp_h,'act_sha':ah,'sha_ok':(exp_h.lower()==(ah or '').lower()) if ex else False,
          'size_mb':(ab or 0)/1048576.0})

prot_specs = {
 '动态散射阶段一二_20261129':['历史原型保护复核.csv'],
 '动态散射阶段三_20261129':['历史阶段保护_运行前.csv','历史阶段保护_运行后.csv'],
 '动态散射阶段三预算补充_20261129':['阶段三原文件保护核对.csv'],
 '动态散射阶段四短序列_20261129':['历史保护_运行前.csv','历史保护_运行后.csv'],
 '动态散射估计器与应用验收_20261129':['历史保护.csv','历史保护终检.csv'],
 '阶段四配对功率矩独立验收_20261130':['输入指纹_运行前.csv']}
for d, mfs in prot_specs.items():
    for mf in mfs:
        p = os.path.join(RES,d,mf)
        if not os.path.exists(p): continue
        rows = read_csv(p); idx = {h.strip().lower():i for i,h in enumerate(rows[0])}
        for r in rows[1:]:
            if not r or not r[0].strip(): continue
            if 'algorithm' in idx:
                fp = r[idx.get('path',2)].strip(); hsh = r[idx.get('hash',1)].strip()
                full, how = fp.replace('\\','/'), 'abs'
                ex = os.path.exists(full); act = sha256(full) if ex else None
                results[d]['protect'].append({'manifest':mf,'file':fp,'resolved':full,'exists':ex,
                  'exp_sha':hsh,'act_sha':act,'sha_ok':(hsh.lower()==(act or '').lower()),'match_col':None,
                  'size_mb':(os.path.getsize(full)/1048576.0) if ex else 0})
                continue
            raw = r[0].strip(); full, how = resolve(raw,d)
            cand = {}
            for n in ('expected_sha256','expected','reference','reference_sha256'):
                if n in idx: cand['exp']=r[idx[n]].strip(); break
            for n in ('actual_sha256','actual','sha256','before_sha256','after_sha256'):
                if n in idx: cand['act']=r[idx[n]].strip(); break
            for n in ('match','equal'):
                if n in idx: cand['match']=r[idx[n]].strip(); break
            exp = cand.get('exp',''); shown = cand.get('act','')
            ex = os.path.exists(full); act = sha256(full) if ex else None
            results[d]['protect'].append({'manifest':mf,'file':raw,'resolved':full,'exists':ex,
              'exp_sha':exp,'act_sha':act,'shown_sha':shown,'sha_ok':ex and act.lower()==exp.lower(),
              'match_col':cand.get('match'),
              'self_consistent':(exp.lower()==shown.lower()) if (exp and shown) else None,
              'size_mb':(os.path.getsize(full)/1048576.0) if ex else 0})
json.dump(results, open(os.path.join(OUT,'work','hashres.json'),'w',encoding='utf8'), ensure_ascii=False)

tot_m = tot_p = 0
for d in dirs:
    m=results[d]['manifest']; pr=results[d]['protect']
    badm=[x for x in m if not(x['exists'] and x['bytes_ok'] and x['sha_ok'])]
    badp=[x for x in pr if not(x['exists'] and x['sha_ok'])]
    tot_m+=len(m); tot_p+=len(pr)
    print(f'{d}: manifest={len(m)} ok={len(m)-len(badm)} | protect={len(pr)} ok={len(pr)-len(badp)}')
    seg = {}
    for x in pr: seg[x['manifest']] = seg.get(x['manifest'],0)+1
    print('   protect split:', seg)
    for b in badm[:5]: print('   BADM', b['file'][:80], b['exists'], b['bytes_ok'], b['sha_ok'])
    for b in badp[:5]: print('   BADP', b['manifest'], b['file'][:80], b['exists'], b['sha_ok'])
    noSelf=[x for x in pr if x['self_consistent'] is False]
    if noSelf: print('   self-inconsistent rows:', len(noSelf))
print('TOTAL manifest rows', tot_m, 'protect rows', tot_p)
