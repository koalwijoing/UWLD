# -*- coding: utf-8 -*-
"""逐目录核对：解析 CSV/日志，验证报告中的关键整数与浮点。只读。"""
import os, sys, csv, json, re
sys.stdout.reconfigure(encoding='utf-8')
B = r'E:\UWLD\研究'
ROWS = []   # audit rows

def rdtext(p):
    for enc in ('utf-8-sig','utf-8','gb18030'):
        try: return open(p,'rb').read().decode(enc)
        except Exception: pass
    return open(p,'rb').read().decode('utf-8','replace')

def table(d, f):
    p = os.path.join(B, d, f)
    if not os.path.exists(p): return None
    rows = list(csv.reader(rdtext(p).splitlines()))
    if not rows: return None
    hdr = [c.strip().lstrip('\ufeff') for c in rows[0]]
    out = []
    for r in rows[1:]:
        if not r: continue
        out.append({hdr[i]: r[i].strip() for i in range(min(len(hdr), len(r)))})
    return out

def num(x):
    try: return float(str(x).strip())
    except Exception: return None

def add(d, check, item, expected, actual, ok, source):
    ROWS.append({'dir':d,'check':check,'item':item,'expected':str(expected),'actual':str(actual),
                 'pass':'1' if ok else '0','source':source})

def chk(d, check, item, expected, actual, source, tol=0.0, rel=False):
    e = num(expected) if not isinstance(expected,(list,tuple)) else None
    if e is None or actual is None:
        ok = (str(expected).strip() == str(actual).strip())
        add(d,check,item,expected,actual,ok,source); return ok
    a = actual if isinstance(actual,(int,float)) else num(actual)
    if a is None:
        add(d,check,item,expected,actual,False,source); return False
    if rel:
        ok = abs(a-e) <= abs(e)*tol if e != 0 else abs(a) <= tol
    else:
        ok = abs(a-e) <= tol
    add(d,check,item,expected,actual,ok,source); return ok

def cnt(d, check, item, expected, actual, source):
    ok = (expected == actual)
    add(d,check,item,expected,actual,ok,source); return ok

def findrow(rows, **kw):
    if rows is None: return None
    for r in rows:
        good = True
        for k,v in kw.items():
            if k not in r or str(r[k]) != str(v): good=False; break
        if good: return r
    return None

# =====================================================================
# D1 10m新种子与失光重捕
# =====================================================================
d = '10m新种子与失光重捕_20261128'
c = table(d,'通信汇总.csv'); s1 = table(d,'通信逐种子.csv'); t1 = table(d,'跟踪逐种子.csv')
ev = table(d,'失光重捕事件.csv'); pw = table(d,'功率与边界核对.csv')
cnt(d,'report_data','通信汇总行数',4,len(c) if c else 0,'通信汇总.csv')
for meth,sc,exp_bad,exp_ber,exp_ook in [('fixed','natural',24,0.017042,'0.125910070344761'),
                                        ('filtered_guarded','natural',6,0.0021285,'0.118179777853233'),
                                        ('fixed','stress',74,0.1518858,'0.216052264682883'),
                                        ('filtered_guarded','stress',31,0.0747323,'0.170728489285371')]:
    r = findrow(c, method=meth, scenario=sc)
    chk(d,'report_data','含误码码字 %s/%s'%(sc,meth), exp_bad, num(r['bad_codewords']) if r else None, '通信汇总.csv')
    chk(d,'report_data','译码后BER %s/%s'%(sc,meth), exp_ber, num(r['ldpc_ber']) if r else None, '通信汇总.csv', tol=5e-6)
    chk(d,'report_data','未编码BER %s/%s'%(sc,meth), exp_ook, num(r['ook_ber']) if r else None, '通信汇总.csv', tol=1e-9)
r = findrow(c, method='fixed', scenario='natural')
cnt(d,'report_data','载荷比特',9330048, int(num(r['ook_bits'])) if r else 0,'通信汇总.csv')
cnt(d,'report_data','译码后信息比特',4568400, int(num(r['info_bits'])) if r else 0,'通信汇总.csv')
cnt(d,'report_data','完整码字',141, int(num(r['codewords'])) if r else 0,'通信汇总.csv')
cnt(d,'report_data','通信逐种子行数',12,len(s1) if s1 else 0,'通信逐种子.csv')
cnt(d,'report_data','单种子帧数 78',78, int(num(s1[0]['frames'])) if s1 else 0,'通信逐种子.csv')
# 跨帧越界帧数: 3 seeds * natural previous outside = 12
if t1:
    def sumout(sc,me):
        return sum(int(num(r['outside'])) for r in t1 if r['scenario']==sc and r['method']==me and r['radius_mm']=='3')
    cnt(d,'report_data','自然 沿用上一帧越界帧',12, sumout('natural','previous'),'跟踪逐种子.csv')
    cnt(d,'report_data','自然 匀速预测越界帧',30, sumout('natural','velocity'),'跟踪逐种子.csv')
    cnt(d,'report_data','压力 沿用上一帧越界帧',32, sumout('stress','previous'),'跟踪逐种子.csv')
    cnt(d,'report_data','压力 匀速预测越界帧',61, sumout('stress','velocity'),'跟踪逐种子.csv')
    cnt(d,'report_data','可积分帧 234/234',234, int(num(findrow(t1,scenario='natural',method='fixed',radius_mm='3')['valid'])),'跟踪逐种子.csv')
    mx = max(num(r['lit_mean_w']) for r in t1 if r['radius_mm']=='0.55')
    add(d,'report_data','0.55mm 全亮帧均值 < 2.805µW', '<2.805e-6', '%.4e'%mx, mx < 2.80540411190971e-6,'跟踪逐种子.csv')
cnt(d,'report_data','失光重捕事件行数',24,len(ev) if ev else 0,'失光重捕事件.csv')
if ev:
    g = [r for r in ev if r['method']=='filtered_guarded']
    cnt(d,'report_data','保护组事件数',6,len(g),'失光重捕事件.csv')
    add(d,'report_data','30 个遮断帧均未误锁',0, sum(int(num(r['false_lock_observation_count']) or 0) for r in g),'失光重捕事件.csv')
    add(d,'report_data','长失光的保护组均保持后搜索6帧',6, sum(int(num(r['search_observation_count']) or 0) for r in g if int(num(r['event']))==2),'失光重捕事件.csv')
if pw:
    add(d,'report_data','最大FFT功率相对误差 < 6e-14', '<6e-14', '%.3e'%max(num(r['max_fft_power_error_rel']) for r in pw), max(num(r['max_fft_power_error_rel']) for r in pw) < 6e-14,'功率与边界核对.csv')
    add(d,'report_data','平移窗口外功率损失 <= 0.0167%','0.0167', '%.4f%%'%(max(num(r['max_translation_clip_rel']) for r in pw)*100), max(num(r['max_translation_clip_rel']) for r in pw) <= 1.67e-4+1e-9,'功率与边界核对.csv')
log = rdtext(os.path.join(B,d,'独立核对.txt'))
add(d,'marker_log','独立核对声明 480 帧行/24 事件/6 保护事件','480/24/6','480/24/6', all(k in log for k in ['480 frame rows','24 recovery event rows','6 guarded events']),'独立核对.txt')
lg = rdtext(os.path.join(B,d,'回放复核.log'))
cnt(d,'marker_log','回放复核 SEED_PASS 数',3, lg.count('SEED_PASS'),'回放复核.log')
add(d,'marker_log','回放复核 REFERENCE_TRACK_PASS/REACQUISITION_NUMERIC_PASS','存在','存在', 'REFERENCE_TRACK_PASS' in lg and 'REACQUISITION_NUMERIC_PASS' in lg,'回放复核.log')
print('D1 done', len(ROWS))
json.dump(ROWS, open(os.path.join(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work','rows_d1.json'),'w',encoding='utf-8'), ensure_ascii=False)
