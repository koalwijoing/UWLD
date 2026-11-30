
# -*- coding: utf-8 -*-
import csv, os, statistics as st
R = r'E:/UWLD/研究/动态散射估计器与应用验收_20261129'
def rd(p):
    with open(os.path.join(R,p),encoding='utf-8-sig',newline='') as f: return list(csv.DictReader(f))
e = rd('代理场/新种子配对等效性.csv')
ess=[float(r['delta_ESS']) for r in e if r['delta_ESS'] not in ('','nan')]
print('new-seed delta_ESS range: %.3f ~ %.3f (n=%d)'%(min(ess),max(ess),len(ess)))
r3=[r for r in e if r['region']=='R3mm']
print('  base_RSE_pct R3mm:', [r['base_RSE_pct'][:6] for r in r3])
print('  local_equivalence true:', sum(1 for r in e if r['local_equivalence'].lower()=='true'), '/', len(e))
sp = rd('正式配对/正式预算差分空间精度.csv')
for r in sp:
    if r['N_per_seed']=='768000' and r['grid'] in ('288','144','96'):
        print(f"  N=768000 grid={r['grid']:<4} {r['region']:<7} direct={float(r['direct_RSE_pct']):.2f} cv={float(r['cv_RSE_pct']):.2f} corr={float(r['covariance_correlation']):.4f} eff={float(r['relative_CPU_efficiency_excluding_ref']):.3f}")
px = rd('配对差分/真实接收路径跨像素.csv')
for g in ('288','144','96'):
    rows=[r for r in px if r['grid']==g and r['budget_per_seed']=='32768']
    if not rows: continue
    tot_c=sum(int(r['common_analog_window']) for r in rows); tot_x=sum(int(r['crossed_pixels']) for r in rows)
    print(f'  grid={g} common={tot_c} crossed={tot_x} ratio={tot_x/tot_c*100:.2f}% blocks={len(rows)}')
eq = rd('等CPU/三种子等CPU对照.csv')
for r in eq:
    if r['grid']=='288' and r['region'] in ('whole','center','outer'):
        print(f"  equalCPU method={r['method']} {r['region']:<6} L2={float(r['L2_rse_pct']):.2f} cpu={r['aggregate_cpu_s']} eff={float(r['L2_cpu_efficiency']):.4f}")
