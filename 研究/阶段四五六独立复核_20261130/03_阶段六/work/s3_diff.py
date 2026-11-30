
import pickle, numpy as np, csv, os, json
RES = r'E:\UWLD\研究\阶段六_逐路径动态CIR原型_20261130\结果'
d = pickle.load(open(r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六\work\s2.pkl','rb'))
rows = d['res']
metrics = ['paths','parent_hits','scatter_W','ball_W','CIR_total_W','CIR_total_delta_W','mean_excess_ps',
 'scatter_rms_spread_ps','joint_rms_spread_ps','index_excess_mean_fs','negative_reference_share','ordinary_W',
 'conditional_W','order1_W','order2_W','order3_W','order4plus_W','lower_overflow_W','upper_overflow_W']
print('metric                      max_absdiff        max_reldiff   n')
for k in metrics:
    sub=[r for r in rows if r['metric']==k]
    ma=max(r['absdiff'] for r in sub); mr=max(r['reldiff'] for r in sub)
    print('%-26s %12.4e   %12.4e  %d'%(k,ma,mr,len(sub)))
# worst offenders for scatter_W etc
for k in ('scatter_W','mean_excess_ps','CIR_total_delta_W'):
    sub=sorted([r for r in rows if r['metric']==k], key=lambda r:-r['reldiff'])[:3]
    for r in sub: print('  worst',k,r['wave'],r['frame'],r['design'],r['mc'],r['region'],'rep=%.12g mine=%.12g reldiff=%.3e'%(r['rep'],r['mine'],r['reldiff']))
# taps compare
with open(os.path.join(RES,'CIR逐阶抽头.csv'), encoding='utf-8-sig', newline='') as f:
    b=list(csv.DictReader(f))
print('bins CSV rows', len(b))
mine={(int(w),f_,de,rg,od,float(l),float(rr)):(g,se) for (w,f_,de,rg,od,l,rr,g,se) in d['taps']}
mxg=0; mxse=0; n=0
for row in b:
    key=(int(row['wave_seed']),int(row['frame']),row['design'],row['region'],row['scatter_order'],float(row['delay_left_ps']),float(row['delay_right_ps']))
    if key not in mine:
        print('missing',key); continue
    g,se = mine[key]; n+=1
    mxg=max(mxg,abs(g-float(row['bin_gain']))); mxse=max(mxse,abs(se-float(row['bin_gain_se'])))
print('tap rows matched', n, 'max |dgain|', mxg, 'max |dse|', mxse)
# order sums vs total power per case/region
tot_gain={}
for (w,f_,de,rg,od,l,rr),v in mine.items():
    tot_gain[(w,f_,de,rg)]=tot_gain.get((w,f_,de,rg),0.0)+v[0]
print('sum of all tap gains range', min(tot_gain.values()), max(tot_gain.values()), len(tot_gain))
