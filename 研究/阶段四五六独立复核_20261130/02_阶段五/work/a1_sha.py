
import csv, hashlib, os, sys, json
base = r'E:/UWLD/研究/阶段五_物理标定与接收链_20261130'
def sha(p):
    h=hashlib.sha256()
    n=0
    with open(p,'rb') as f:
        while True:
            b=f.read(1<<20)
            if not b: break
            n+=len(b); h.update(b)
    return h.hexdigest(), n

rows=list(csv.DictReader(open(os.path.join(base,'SHA256.csv'),encoding='utf-8-sig')))
print('SHA256.csv rows =',len(rows))
bad=[]
for r in rows:
    p=os.path.join(base,r['file'])
    if not os.path.exists(p):
        bad.append((r['file'],'MISSING',r['bytes'],r['sha256'])); continue
    s,n=sha(p)
    ok = (s==r['sha256'].lower()) and (str(n)==str(r['bytes']))
    if not ok:
        bad.append((r['file'], s, n, r['bytes'], r['sha256']))
print('SHA256.csv mismatches:',len(bad))
for b in bad: print('  MISMATCH',b)

rows2=list(csv.DictReader(open(os.path.join(base,'输入SHA256_复核.csv'),encoding='utf-8-sig')))
print('\n输入SHA256_复核.csv rows =',len(rows2))
print('columns:',list(rows2[0].keys()))
bad2=[]
for r in rows2:
    p=r['file']
    exists=os.path.exists(p)
    if not exists:
        bad2.append((p,'FILE MISSING')); continue
    s,n=sha(p)
    m_logic = (r['sha256_before'].lower()==r['sha256_after'].lower())
    rec_match = (r['match'].strip().lower()=='true')
    if s!=r['sha256_after'].lower():
        bad2.append((p,'sha_after mismatch', s, r['sha256_after']))
    if s!=r['sha256_before'].lower():
        bad2.append((p,'sha_before mismatch', s, r['sha256_before']))
    if m_logic!=rec_match:
        bad2.append((p,'match logic inconsistent', m_logic, r['match']))
print('输入复核 mismatches/issues:',len(bad2))
for b in bad2: print('  ',b)
