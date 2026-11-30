# -*- coding: utf-8 -*-
import os,sys,re,json
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
def block(name, fn):
    try: fn(); print('[OK]', name)
    except Exception as e:
        import traceback; traceback.print_exc(); add(name,'error','检查脚本异常','no error',repr(e),False,'work/chk_b.py')

def d7():
    d='10m重捕后持续跟踪_20261128'
    st=table(d,'持续重捕统计.csv'); pr=table(d,'配对汇总.csv'); rs=table(d,'接收逐种子.csv')
    st2=table(d,'双光斑压力\\持续重捕统计.csv'); pr2=table(d,'双光斑压力\\配对汇总.csv')
    r=findrow(st,seed='646232',method='local16') or {}
    cnt(d,'report_data','开发样本 原16像素 超差帧',11,num(r.get('post_geometry_above')),'持续重捕统计.csv')
    cnt(d,'report_data','开发样本 原16像素 持续窗口',23,num(r.get('matched_post_recovery_frames')),'持续重捕统计.csv')
    cnt(d,'report_data','开发样本 原16像素 最长超差',11,num(r.get('post_longest_excursion_frames')),'持续重捕统计.csv')
    r=findrow(st,seed='646232',method='broad16') or {}
    cnt(d,'report_data','开发样本 宽尺度 超差帧',8,num(r.get('post_geometry_above')),'持续重捕统计.csv')
    cnt(d,'report_data','开发样本 宽尺度 最长超差',5,num(r.get('post_longest_excursion_frames')),'持续重捕统计.csv')
    ind=rows_of(st,cohort='independent')
    add(d,'report_data','三联独立序列首次恢复 80/80/200 ms','2,2,5 帧','/'.join(sorted(set(x['initial_recovery_lag_frames'] for x in ind))), sorted([int(num(x['initial_recovery_lag_frames'])) for x in ind if x['method']=='local16'])==[2,2,5],'持续重捕统计.csv')
    cnt(d,'report_data','独立序列持续比较帧合计 189',189,sum(int(num(x['matched_post_recovery_frames'])) for x in ind if x['method']=='local16'),'持续重捕统计.csv')
    cnt(d,'report_data','独立序列超差帧合计 0',0,sum(int(num(x['post_geometry_above'])) for x in ind),'持续重捕统计.csv')
    for me,er,fb in [('local16',342964,26),('broad16',342933,26)]:
        rr=findrow(pr,cohort='independent',scenario='stress',method=me) or {}
        cnt(d,'report_data','独立压力 %s 译码后误码'%me,er,num(rr.get('ldpc_errors')),'配对汇总.csv')
        cnt(d,'report_data','独立压力 %s 含误码码字'%me,fb,num(rr.get('bad_codewords')),'配对汇总.csv')
        cnt(d,'report_data','独立压力 %s 信息比特'%me,6998400,num(rr.get('info_bits')),'配对汇总.csv')
        rr=findrow(pr,cohort='independent',scenario='natural',method=me) or {}
        cnt(d,'report_data','独立自然 %s 译码后误码'%me,0,num(rr.get('ldpc_errors')),'配对汇总.csv')
    # 双光斑
    for me,above,ev,lon in [('local16',37,5,9),('broad16',11,0,2)]:
        rr=rows_of(st2,cohort='independent',method=me)
        cnt(d,'report_data','双光斑 %s 超差帧(3种子合计)'%me,above,sum(int(num(x['post_geometry_above'])) for x in rr),'双光斑压力/持续重捕统计.csv')
        cnt(d,'report_data','双光斑 %s 连续超差事件'%me,ev,sum(int(num(x['post_loss_events3'])) for x in rr),'双光斑压力/持续重捕统计.csv')
        cnt(d,'report_data','双光斑 %s 最长连续超差'%me,lon,max(int(num(x['post_longest_excursion_frames'])) for x in rr),'双光斑压力/持续重捕统计.csv')
    for me,er,bad,ber in [('local16',599781,96,0.0857025891632373),('broad16',521553,84,0.0745246056241427)]:
        rr=findrow(pr2,cohort='independent',scenario='stress',method=me) or {}
        cnt(d,'report_data','双光斑 %s 译码后误码'%me,er,num(rr.get('ldpc_errors')),'双光斑压力/配对汇总.csv')
        cnt(d,'report_data','双光斑 %s 含误码码字'%me,bad,num(rr.get('bad_codewords')),'双光斑压力/配对汇总.csv')
        chk(d,'report_data','双光斑 %s 整段BER'%me,ber,num(rr.get('ldpc_ber')),'双光斑压力/配对汇总.csv',tol=1e-12)
        cnt(d,'report_data','双光斑 %s 码字数'%me,216,num(rr.get('codewords')),'双光斑压力/配对汇总.csv')
    for me,rms in [('local16',0.000673460280322696),('broad16',0.000604117710473126)]:
        rr=findrow(pr2,cohort='independent',scenario='stress',method=me) or {}
        chk(d,'report_data','双光斑 %s 亮帧指向RMS'%me,rms,num(rr.get('pointing_rms_m')),'双光斑压力/配对汇总.csv',tol=1e-12)
    log=rdtext(os.path.join(B,d,'持续跟踪回放.log')); log2=rdtext(os.path.join(B,d,'双光斑回放.log'))
    cnt(d,'marker_log','持续跟踪回放 SUSTAINED_PAIR 数',8,log.count('SUSTAINED_PAIR'),'持续跟踪回放.log')
    add(d,'marker_log','持续跟踪 NUMERIC/FICURE 标记','存在','存在','SUSTAINED_NUMERIC_PASS' in log and 'SUSTAINED_FIGURE_SAVED' in log,'持续跟踪回放.log')
    add(d,'marker_log','双光斑回放 NUMERIC/FICURE 标记','存在','存在','SUSTAINED_NUMERIC_PASS' in log2 and 'SUSTAINED_FIGURE_SAVED' in log2,'双光斑回放.log')
    cnt(d,'report_data','接收逐种子行数 16',16,len(rs or []),'接收逐种子.csv')
    ind2=rdtext(os.path.join(B,d,'独立核对.txt'))
    add(d,'marker_log','独立核对声明已复算帧数与事件','存在','存在','independently recomputed' in ind2,'独立核对.txt')

def d8():
    d='10m重捕定位改进_20261128'
    v=table(d,'配对结果汇总.csv'); ev=table(d,'重捕事件.csv'); fr=table(d,'逐帧定位与功率.csv'); lf=table(d,'原失败样本首帧局部功率.csv')
    cnt(d,'report_data','逐帧配对记录 640',640,len(fr or []),'逐帧定位与功率.csv')
    cnt(d,'report_data','重捕事件记录 16',16,len(ev or []),'重捕事件.csv')
    for me,rms,ber,bad,errs in [('8',0.000580,0.02306,24,105350),('16',0.000378,0.01844,24,84248)]:
        rr=findrow(v,cohort='validation',scenario='natural',centroid_radius_px=me) or {}
        chk(d,'report_data','验证自然 指向RMS %spx'%me,rms,num(rr.get('pointing_rms_m')),'配对结果汇总.csv',tol=5e-6)
        chk(d,'report_data','验证自然 译码后BER %spx'%me,ber,num(rr.get('ldpc_ber')),'配对结果汇总.csv',tol=5e-5)
        cnt(d,'report_data','验证自然 含误码码字 %spx'%me,bad,num(rr.get('bad_codewords')),'配对结果汇总.csv')
        cnt(d,'report_data','验证自然 译码后误码 %spx'%me,errs,num(rr.get('ldpc_errors')),'配对结果汇总.csv')
        cnt(d,'report_data','验证自然 码字数 %spx'%me,141,num(rr.get('codewords')),'配对结果汇总.csv')
    for me,rms,ber,bad,errs in [('8',0.000668,0.09020,48,412053),('16',0.000547,0.08600,46,392880)]:
        rr=findrow(v,cohort='validation',scenario='stress',centroid_radius_px=me) or {}
        chk(d,'report_data','验证压力 指向RMS %spx'%me,rms,num(rr.get('pointing_rms_m')),'配对结果汇总.csv',tol=5e-6)
        chk(d,'report_data','验证压力 译码后BER %spx'%me,ber,num(rr.get('ldpc_ber')),'配对结果汇总.csv',tol=5e-5)
        cnt(d,'report_data','验证压力 含误码码字 %spx'%me,bad,num(rr.get('bad_codewords')),'配对结果汇总.csv')
        cnt(d,'report_data','验证压力 译码后误码 %spx'%me,errs,num(rr.get('ldpc_errors')),'配对结果汇总.csv')
    r=findrow(v,cohort='validation',scenario='natural',centroid_radius_px='8') or {}
    cnt(d,'report_data','验证帧数 234',234,num(r.get('frames')),'配对结果汇总.csv')
    cnt(d,'report_data','验证信息位 4568400',4568400,num(r.get('info_bits')),'配对结果汇总.csv')
    # 开发样本 646120 首帧局部功率占比
    r8=findrow(lf,centroid_radius_px='8') or {}; r16=findrow(lf,centroid_radius_px='16') or {}
    chk(d,'report_data','8px 首帧含功率占比',0.4637,num(r8.get('fraction_noiseless_power_in_disk')),'原失败样本首帧局部功率.csv',tol=5e-4)
    chk(d,'report_data','16px 首帧含功率占比',0.8024,num(r16.get('fraction_noiseless_power_in_disk')),'原失败样本首帧局部功率.csv',tol=5e-4)
    for px,gd in [('8',12),('16',4)]:
        rr=findrow(ev,wave_seed='646120',centroid_radius_px=px,event='2') or {}
        cnt(d,'report_data','646120 长失光几何恢复帧 %spx'%px,gd,num(rr.get('geometry_recovery_frames')),'重捕事件.csv')
        cnt(d,'report_data','646120 长失光首条重捕指令 %spx'%px,2,num(rr.get('first_reacquire_frames')),'重捕事件.csv')
        cnt(d,'report_data','646120 长失光功率恢复帧 %spx'%px,2,num(rr.get('power_recovery_frames')),'重捕事件.csv')
    # 逐帧复算 646232 压力 26 帧窗口超差数
    rows=[x for x in fr if x['wave_seed']=='646232' and x['scenario']=='stress']
    for px,exp in [('8',14),('16',11)]:
        col='r%s_position_error_m'%px
        sel=[x for x in rows if int(num(x['frame0']))>=54]
        bad=sum(1 for x in sel if (num(x[col]) or 0)>8.3333e-4)
        cnt(d,'report_data','646232 压力回光后3帧起超差计数 %spx'%px,exp,bad,'逐帧定位与功率.csv(复算24/26帧窗口)')
    rows120=[x for x in fr if x['wave_seed']=='646120' and x['scenario']=='stress']
    for px,expms in [('8',480),('16',160)]:
        col='r%s_position_error_m'%px
        for x in rows120:
            f=int(num(x['frame0']))
            if f<51: continue
            if all((num(y[col]) or 9)<=8.3333e-4 for y in rows120 if f<=int(num(y['frame0']))<f+3):
                cnt(d,'report_data','646120 长失光连续位置恢复 %spx'%px,expms,(f-51)*40,'逐帧定位与功率.csv(复算)')
                break
    log=rdtext(os.path.join(B,d,'回放对照.log'))
    cnt(d,'marker_log','回放对照 PAIRED_PASS 数',8,log.count('PAIRED_PASS'),'回放对照.log')
    add(d,'marker_log','CENTROID_NUMERIC_PASS / FIGURES_SAVED','存在','存在','CENTROID_NUMERIC_PASS' in log and 'CENTROID_FIGURES_SAVED' in log,'回放对照.log')
    ind=rdtext(os.path.join(B,d,'独立核对.txt'))
    add(d,'marker_log','独立核对声明 640 帧/16 记录/16 通信行','640/16/16','640/16/16', '640 frames' in ind and '16 recovery records' in ind,'独立核对.txt')

def d9():
    d='5m与10m同条件验证_20261127'
    v=table(d,'配对汇总.csv'); sc=table(d,'散射精度.csv'); wd=table(d,'波动诊断.csv'); pd=table(d,'配对差与种子间95区间.csv')
    cnt(d,'report_data','配对汇总行数 8',8,len(v or []),'配对汇总.csv')
    for dist,rad,nz,w,scint,ook,ld,fb in [(5,'3','0.4',64.465,4.55e-8,0.0,0.0,0),(10,'3','0.4',3.857,0.02056,0.12658,0.0195746,16),
                                        (5,'0.55','0.4',24.578,0.01934,0.0,0.0,0),(10,'0.55','0.4',0.746,0.15524,0.40952,0.41263,148)]:
        r=findrow(v,distance_m=str(dist),radius_mm=rad,noise_uA=nz) or {}
        chk(d,'report_data','%sm/%smm 平均功率 µW'%(dist,rad),w,(num(r.get('mean_w_seed_equal')) or 0)*1e6,'配对汇总.csv',tol=0.002)
        chk(d,'report_data','%sm/%smm 闪烁指数'%(dist,rad),scint,num(r.get('scintillation_seed_equal')),'配对汇总.csv',tol=2e-5 if scint>1e-3 else 1e-6)
        chk(d,'report_data','%sm/%smm 未编码BER'%(dist,rad),ook,num(r.get('ook_ber')),'配对汇总.csv',tol=5e-5)
        chk(d,'report_data','%sm/%smm 译码后BER'%(dist,rad),ld,num(r.get('ldpc_ber')),'配对汇总.csv',tol=5e-5)
        cnt(d,'report_data','%sm/%smm 含误码码字'%(dist,rad),fb,num(r.get('failed_codewords')),'配对汇总.csv')
    r=findrow(v,distance_m='10',radius_mm='3',noise_uA='0.4') or {}
    cnt(d,'report_data','载荷比特 9728768',9728768,num(r.get('ook_bits')),'配对汇总.csv')
    cnt(d,'report_data','信息比特 4795200',4795200,num(r.get('info_bits')),'配对汇总.csv')
    cnt(d,'report_data','码字数 148',148,num(r.get('codewords')),'配对汇总.csv')
    cnt(d,'report_data','2µA 10m/3mm 含误码码字 148',148,num((findrow(v,distance_m='10',radius_mm='3',noise_uA='2') or {}).get('failed_codewords')),'配对汇总.csv')
    for dist,ld,hd,r3,r055 in [(5,0.07519,0.14794,648.28,64.29),(10,0.18352,0.34915,40.98,3.024)]:
        r=findrow(sc,distance_m=str(dist)) or {}
        chk(d,'report_data','%sm 144² 全图L2标准误'%dist,ld,num(r.get('L2_SE_half_rel')),'散射精度.csv',tol=5e-5)
        chk(d,'report_data','%sm 288² 全图L2标准误'%dist,hd,num(r.get('L2_SE_native_rel')),'散射精度.csv',tol=5e-5)
        chk(d,'report_data','%sm 3mm NEE 散射功率 nW'%dist,r3,(num(r.get('R3mm_NEE_w')) or 0)*1e9,'散射精度.csv',tol=0.02)
        chk(d,'report_data','%sm 0.55mm NEE 散射功率 nW'%dist,r055,(num(r.get('R0p55mm_NEE_w')) or 0)*1e9,'散射精度.csv',tol=0.01)
    sh5=max(num(x['max_ballistic_outer_2mm_share']) for x in wd if x['distance_m']=='5')
    sh10=max(num(x['max_ballistic_outer_2mm_share']) for x in wd if x['distance_m']=='10')
    chk(d,'report_data','5m 边带最大弹道功率占比',0.00015,sh5*100,'波动诊断.csv',tol=5e-5)
    chk(d,'report_data','10m 边带最大弹道功率占比',0.039,sh10*100,'波动诊断.csv',tol=5e-4)
    r=findrow(pd,radius_mm='3',noise_uA='0.4',metric_10m_minus_5m='ldpc_ber') or {}
    chk(d,'report_data','3mm/0.4µA 配对BER差 95%下限(pp)',-1.33,(num(r.get('lower95')) or 0)*100,'配对差与种子间95区间.csv',tol=0.01)
    chk(d,'report_data','3mm/0.4µA 配对BER差 95%上限(pp)',5.48,(num(r.get('upper95')) or 0)*100,'配对差与种子间95区间.csv',tol=0.01)
    cnt(d,'report_data','配对差表行数 16',16,len(pd or []),'配对差与种子间95区间.csv')
    g=rdtext(os.path.join(B,d,'GUI验收.log')); old=rdtext(os.path.join(B,d,'旧档和分析工具回归.log'))
    add(d,'marker_log','界面验收 451925/10827/4/59','存在','存在', '451925' in g and '10827' in g,'GUI验收.log')
    add(d,'marker_log','旧档回归 96 帧 3827712 比特','存在','存在', '3827712' in old and '96' in old,'旧档和分析工具回归.log')
    for w in ('5','10'):
        lg=rdtext(os.path.join(B,d,'运行_%sm.log'%w))
        add(d,'marker_log','%sm 运行日志非空'%w,'存在','存在', bool(lg.strip()),'运行_%sm.log'%w)

def d10():
    d='5m动态散射_20261129'
    v=table(d,'结果\\配对功率汇总.csv'); s=table(d,'结果\\逐种子功率与能量.csv')
    cnt(d,'report_data','配对功率汇总行数 9',9,len(v or []),'结果/配对功率汇总.csv')
    cnt(d,'report_data','逐种子功率与能量行数 36',36,len(s or []),'结果/逐种子功率与能量.csv')
    for reg,hits,lo,hi,rlo,rhi in [('24 mm 方窗','99/100/100',3.137,3.169,9.98,10.03),('3 mm 圆孔','13/16/16',0.412,0.507,25.0,27.7),('0.55 mm 圆孔','1/2/2',0.0317,0.0634,70.7,100.0)]:
        rr=rows_of(v,region=reg)
        cnt(d,'report_data','%s 散射命中数'%reg,hits,'/'.join(x['scatter_hits'] for x in rr),'结果/配对功率汇总.csv')
        chk(d,'report_data','%s 散射功率下限 µW'%reg,lo,min(num(x['scatter_w']) for x in rr)*1e6,'结果/配对功率汇总.csv',tol=0.002)
        chk(d,'report_data','%s 散射功率上限 µW'%reg,hi,max(num(x['scatter_w']) for x in rr)*1e6,'结果/配对功率汇总.csv',tol=0.002)
        chk(d,'report_data','%s 跨父包相对标准误下限 %%'%reg,rlo,min(num(x['mc_rse_pct']) for x in rr),'结果/配对功率汇总.csv',tol=0.2)
        chk(d,'report_data','%s 跨父包相对标准误上限 %%'%reg,rhi,max(num(x['mc_rse_pct']) for x in rr),'结果/配对功率汇总.csv',tol=0.3)
    js=json.loads(rdtext(os.path.join(B,d,'结果','验证.json')))
    chk(d,'report_data','零梯度最大落点差 m',5.19e-14,js['limiting_cases']['zero_gradient_max_landing_delta_m'],'结果/验证.json',tol=5e-16)
    chk(d,'report_data','步长细化共同入窗光线条数',37,js['step_refinement']['both_in_scattered_window'],'结果/验证.json')
    chk(d,'report_data','步长细化落点RMS µm',2.61,js['step_refinement']['window_landing_rms_um'],'结果/验证.json',tol=0.01)
    chk(d,'report_data','能量账本闭合残差',8.88e-16,js['step_refinement']['max_ledger_closure_rel'],'结果/验证.json',tol=5e-17)
    sh=rdtext(os.path.join(B,d,'R2025a结果复核.log'))
    add(d,'marker_log','R2025a 结果复核日志含 PASS','PASS','PASS','PASS' in sh.upper(),'R2025a结果复核.log')
    mn=rdtext(os.path.join(B,d,'R2025a最小验证.log'))
    add(d,'marker_log','R2025a 最小验证日志非空','存在','存在', bool(mn.strip()),'R2025a最小验证.log')
    add(d,'report_data','配置.json 可解析','存在','存在', bool(rdtext(os.path.join(B,d,'结果','配置.json')).strip()),'结果/配置.json')

def d11():
    d='三维光强界面验收_20261128'
    lg=rdtext(os.path.join(B,d,'界面验收.log'))
    add(d,'marker_log','界面验收日志含 PASS','PASS','PASS','PASS' in lg,'界面验收.log')
    pngs=[f for f in os.listdir(os.path.join(B,d)) if f.lower().endswith('.png')]
    cnt(d,'structure','截图产物数 3',3,len(pngs),'目录清单')
    add(d,'structure','存在验收脚本','verify_spot_view.m','verify_spot_view.m', os.path.exists(os.path.join(B,d,'verify_spot_view.m')),'目录清单')
    tok(d,'marker_log','日志声明 5 m 归档双向一致','5 m',[d],'界面验收.log')

def d12():
    d='参数公式界面验收_20261129'
    eq=rdtext(r'E:\UWLD\uwld_parameter_equations.m'); hp=rdtext(r'E:\UWLD\uwld_parameter_help.m')
    covered=set(); groups=0
    for l in eq.splitlines():
        if not (l.startswith('[') or l.startswith('"')): continue
        ks=re.findall(r'"([a-z0-9_]+)"', l.split(", '")[0])
        if not ks: continue
        groups+=1; covered|=set(ks)
    rows=[l for l in hp.splitlines() if re.match(r"^'[a-z0-9_]+',\d,", l)]
    keys=[re.match(r"^'([a-z0-9_]+)'", l).group(1) for l in rows]
    g=re.search(r'groups = \[(.*?)\];', hp)
    ngrp=len(re.findall(r'"[^"]+"', g.group(1))) if g else 0
    cnt(d,'report_data','公式组数 37',37,groups,'E:/UWLD/uwld_parameter_equations.m')
    cnt(d,'report_data','带 LaTeX 公式的参数(63)',63,len(covered),'E:/UWLD/uwld_parameter_equations.m')
    cnt(d,'report_data','参数字典控件总数 73',73,len(keys),'E:/UWLD/uwld_parameter_help.m')
    cnt(d,'report_data','纯文本说明控件 10',10,len([k for k in keys if k not in covered]),'E:/UWLD/uwld_parameter_help.m')
    cnt(d,'report_data','参数分组数 5',5,ngrp,'E:/UWLD/uwld_parameter_help.m')
    lg=rdtext(os.path.join(B,d,'R2025a验收.log'))
    add(d,'marker_log','日志声明 63 LaTeX + 10 文本','63/10','63/10','63 LaTeX rows and 10 text-only rows' in lg,'R2025a验收.log')
    pngs=[f for f in os.listdir(os.path.join(B,d)) if f.lower().endswith('.png')]
    cnt(d,'structure','截图产物数 3',3,len(pngs),'目录清单')

block('10m重捕后持续跟踪_20261128', d7)
block('10m重捕定位改进_20261128', d8)
block('5m与10m同条件验证_20261127', d9)
block('5m动态散射_20261129', d10)
block('三维光强界面验收_20261128', d11)
block('参数公式界面验收_20261129', d12)
dump(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work\rows_b.json')
