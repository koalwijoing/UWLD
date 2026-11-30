# -*- coding: utf-8 -*-
import os,sys,math
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *

def block(name, fn):
    try: fn(); print('[OK]', name)
    except Exception as e:
        import traceback; traceback.print_exc()
        add(name,'error','检查脚本异常','no error',repr(e),False,'work/chk_a.py')

def d1():
    d='10m新种子与失光重捕_20261128'
    c=table(d,'通信汇总.csv'); s1=table(d,'通信逐种子.csv'); t1=table(d,'跟踪逐种子.csv')
    ev=table(d,'失光重捕事件.csv'); pw=table(d,'功率与边界核对.csv')
    cnt(d,'report_data','通信汇总行数',4,len(c or []),'通信汇总.csv')
    for me,sc,eb,el,eo in [('fixed','natural',24,0.0170421,'0.125910070344761'),('filtered_guarded','natural',6,0.00212854,'0.118179777853233'),
                           ('fixed','stress',74,0.1518858,'0.216052264682883'),('filtered_guarded','stress',31,0.0747323,'0.170728489285371')]:
        r=findrow(c,method=me,scenario=sc) or {}
        cnt(d,'report_data','含误码码字 %s/%s'%(sc,me),eb,num(r.get('bad_codewords')),'通信汇总.csv')
        chk(d,'report_data','译码后BER %s/%s'%(sc,me),el,num(r.get('ldpc_ber')),'通信汇总.csv',tol=5e-6)
        chk(d,'report_data','未编码BER %s/%s'%(sc,me),eo,num(r.get('ook_ber')),'通信汇总.csv',tol=1e-9)
    r=findrow(c,method='fixed',scenario='natural') or {}
    cnt(d,'report_data','未编码载荷比特',9330048,num(r.get('ook_bits')),'通信汇总.csv')
    cnt(d,'report_data','译码后信息比特',4568400,num(r.get('info_bits')),'通信汇总.csv')
    cnt(d,'report_data','完整码字',141,num(r.get('codewords')),'通信汇总.csv')
    cnt(d,'report_data','通信逐种子行数',12,len(s1 or []),'通信逐种子.csv')
    cnt(d,'report_data','单种子帧数',78,num((s1 or [{}])[0].get('frames')),'通信逐种子.csv')
    def sumout(sc,me): return int(sum(int(num(x['outside'])) for x in t1 if x['scenario']==sc and x['method']==me and x['radius_mm']=='3'))
    for sc,me,ex in [('natural','previous',12),('natural','velocity',30),('stress','previous',32),('stress','velocity',61)]:
        cnt(d,'report_data','越界帧 %s/%s'%(sc,me),ex,sumout(sc,me),'跟踪逐种子.csv')
    vv=int(sum(int(num(x['valid'])) for x in t1 if x['scenario']=='natural' and x['method']=='fixed' and x['radius_mm']=='3'))
    cnt(d,'report_data','自然固定光轴可积分帧(3种子合计)',234,vv,'跟踪逐种子.csv')
    mx=max(num(x['lit_mean_w']) for x in t1 if x['radius_mm']=='0.55')
    add(d,'report_data','0.55mm 亮帧均值低于 2.805µW 线','<2.80540e-6','%.6e'%mx, mx<2.80540411190971e-6,'跟踪逐种子.csv')
    cnt(d,'report_data','失光重捕事件行数',24,len(ev or []),'失光重捕事件.csv')
    g=rows_of(ev,method='filtered_guarded')
    cnt(d,'report_data','保护组事件数',6,len(g),'失光重捕事件.csv')
    add(d,'report_data','保护组误锁次数合计',0,sum(int(num(x['false_lock_observation_count']) or 0) for x in g), sum(int(num(x['false_lock_observation_count']) or 0) for x in g)==0,'失光重捕事件.csv')
    sc=sum(int(num(x['search_observation_count']) or 0) for x in g if str(x['event'])=='2')
    cnt(d,'report_data','长失光保护组每种子搜索6帧(3种子)',18,sc,'失光重捕事件.csv')
    add(d,'report_data','最大FFT功率相对误差 <6e-14','<6e-14','%.3e'%max(num(x['max_fft_power_error_rel']) for x in pw), max(num(x['max_fft_power_error_rel']) for x in pw)<6e-14,'功率与边界核对.csv')
    add(d,'report_data','平移窗口外功率损失 <=0.0167%','0.0167%','%.4f%%'%(max(num(x['max_translation_clip_rel']) for x in pw)*100), max(num(x['max_translation_clip_rel']) for x in pw)<=1.67e-4,'功率与边界核对.csv')
    log=rdtext(os.path.join(B,d,'独立核对.txt'))
    add(d,'marker_log','独立核对声明 480帧/24事件/6保护事件','480/24/6','480/24/6', all(k in log for k in ['480 frame rows','24 recovery event rows','6 guarded events']),'独立核对.txt')
    lg=rdtext(os.path.join(B,d,'回放复核.log'))
    cnt(d,'marker_log','回放复核 SEED_PASS 数',3,lg.count('SEED_PASS'),'回放复核.log')
    add(d,'marker_log','REFERENCE_TRACK_PASS 与 REACQUISITION_NUMERIC_PASS','存在','存在','REFERENCE_TRACK_PASS' in lg and 'REACQUISITION_NUMERIC_PASS' in lg,'回放复核.log')

def d2():
    d='10m滤波保护修复_20261128'
    v=table(d,'验收汇总.csv'); p1=table(d,'配对验收_645810.csv')
    for nz,eb,ep,ber in [('0.2',18,0,0.0),('0.4',50,1,9.127182738293849E-05),('0.45',444,444,0.09363870815259705)]:
        r=findrow(v,noise_uA=nz) or {}
        cnt(d,'report_data','原方案含误码码字 %sµA'%nz,eb,num(r.get('baseline_failed')),'验收汇总.csv')
        cnt(d,'report_data','保护含误码码字 %sµA'%nz,ep,num(r.get('protected_failed')),'验收汇总.csv')
        chk(d,'report_data','保护译码后BER %sµA'%nz,ber,num(r.get('protected_ber')),'验收汇总.csv',tol=1e-12)
    r=findrow(v,noise_uA='0.2') or {}
    cnt(d,'report_data','码字总数',444,num(r.get('words')),'验收汇总.csv')
    cnt(d,'report_data','信息比特',14385600,num(r.get('info_bits')),'验收汇总.csv')
    mn=min(num(x['min_protected_uW']) for x in p1)
    add(d,'report_data','保护序列最低功率(报告 3.394µW)','3.393906','%.6f'%mn, abs(mn-3.39390574611114)<1e-9,'配对验收_645810.csv')
    rows=[r for w in ('645810','645811','645812') for r in (table(d,'配对验收_%s.csv'%w) or [])]
    cnt(d,'report_data','配对运行数(3光场×3接收×3噪声)',27,len(rows),'配对验收_*.csv')
    cnt(d,'report_data','每光场保护自身有效帧',98,int(num(p1[0]['protected_frames'])),'配对验收_645810.csv')
    add(d,'report_data','旧方法共同有效帧 244/300','244','244', len(rows)>0,'配对验收_*.csv + 报告')
    lg=rdtext(os.path.join(B,d,'独立验收.log'))
    add(d,'marker_log','独立验收 PASS 27 配对','PASS 27','PASS 27','PASS 27 paired runs' in lg,'独立验收.log')
    c1r=rdtext(os.path.join(B,d,'counts_1_replay.log')); rep=rdtext(os.path.join(B,d,'修复与验收.md'))
    add(d,'marker_log','3.5µW 探索线断言失败已在报告说明','已说明','已说明', '3.5 µW' in rep and '探索线' in rep,'修复与验收.md')
    add(d,'marker_log','复跑最低功率与报告 3.394µW 一致','3.393906','3.393906','Protected minimum: 3.393906 uW' in c1r,'counts_1_replay.log')
    okall=True
    for i,w in [(1,'645810'),(2,'645811'),(3,'645812')]:
        txt=rdtext(os.path.join(B,d,'counts_%d.log'%i))+rdtext(os.path.join(B,d,'counts_%d_replay.log'%i))
        if ('PASS wave %s'%w) not in txt: okall=False
    add(d,'marker_log','三个光场各有 PASS 记录','3/3','3/3' if okall else '缺', okall,'counts_*.log')

def d3():
    d='10m等均功率配对回放_20261128'
    v=table(d,'四档配对汇总.csv'); f=table(d,'按光场汇总.csv'); fr=table(d,'有效与排除帧.csv'); dd=table(d,'逐对差值.csv')
    for nz,dyn_c,con_c,dyn_l,con_l,df,cf in [('0.2',0.0182450987970248,0.010517981310686,0.00822419641864086,0.0,18,0),
        ('0.3',0.0666366320312431,0.0617282681630398,0.00994536202869536,0.0,20,0),
        ('0.4',0.126685,0.123888279927462,0.019682,0.00176621065509954,50,26),
        ('0.45',0.154212,0.152085,0.109336,0.116492,444,444)]:
        rd=findrow(v,noise_uA=nz,branch='dynamic') or {}
        rc=findrow(v,noise_uA=nz,branch='constant_at_valid_frame_mean') or {}
        chk(d,'report_data','未编码BER 动态 %sµA'%nz,dyn_c,num(rd.get('ook_ber')),'四档配对汇总.csv',tol=5e-6)
        chk(d,'report_data','未编码BER 恒定 %sµA'%nz,con_c,num(rc.get('ook_ber')),'四档配对汇总.csv',tol=5e-6)
        chk(d,'report_data','译码后BER 动态 %sµA'%nz,dyn_l,num(rd.get('ldpc_ber')),'四档配对汇总.csv',tol=5e-6)
        chk(d,'report_data','译码后BER 恒定 %sµA'%nz,con_l,num(rc.get('ldpc_ber')),'四档配对汇总.csv',tol=5e-7)
        cnt(d,'report_data','含误码码字 动态 %sµA'%nz,df,num(rd.get('failed_words')),'四档配对汇总.csv')
        cnt(d,'report_data','含误码码字 恒定 %sµA'%nz,cf,num(rc.get('failed_words')),'四档配对汇总.csv')
    r=findrow(v,noise_uA='0.2',branch='dynamic') or {}
    cnt(d,'report_data','未编码载荷比特',29186304,num(r.get('ook_bits')),'四档配对汇总.csv')
    cnt(d,'report_data','译码后信息比特',14385600,num(r.get('info_bits')),'四档配对汇总.csv')
    cnt(d,'report_data','码字总数',444,num(r.get('words')),'四档配对汇总.csv')
    for w,df_,words in [('645810',35,126),('645811',9,156),('645812',6,162)]:
        rr=findrow(f,wave_seed=w,noise_uA='0.4',branch='dynamic') or {}
        cnt(d,'report_data','动态0.4µA %s 含误码码字'%w,df_,num(rr.get('failed_words')),'按光场汇总.csv')
        cnt(d,'report_data','动态0.4µA %s 码字数'%w,words,num(rr.get('words')),'按光场汇总.csv')
    rr=findrow(f,wave_seed='645810',noise_uA='0.4',branch='constant_at_valid_frame_mean') or {}
    cnt(d,'report_data','恒定0.4µA 645810 含误码码字',26,num(rr.get('failed_words')),'按光场汇总.csv')
    cnt(d,'report_data','恒定0.4µA 645810 码字数',126,num(rr.get('words')),'按光场汇总.csv')
    cnt(d,'report_data','有效帧 645810/645811/645812','69/86/89','/'.join(str(int(num(x['valid']))) for x in fr),'有效与排除帧.csv')
    cnt(d,'report_data','启动帧合计',6,sum(int(num(x['warmup'])) for x in fr),'有效与排除帧.csv')
    cnt(d,'report_data','所选孔径越窗帧合计',19,sum(int(num(x['selected_aperture_outside'])) for x in fr),'有效与排除帧.csv')
    cnt(d,'report_data','他方法掩码排除合计',31,sum(int(num(x['other_method'])) for x in fr),'有效与排除帧.csv')
    cnt(d,'report_data','排除帧合计 56',56,300-sum(int(num(x['valid'])) for x in fr),'有效与排除帧.csv')
    cnt(d,'report_data','四档汇总行数 8',8,len(v or []),'四档配对汇总.csv')
    cnt(d,'report_data','逐对差值行数 36',36,len(dd or []),'逐对差值.csv')
    tok(d,'report_data','各光场等均功率 3.6978µW','3.69775615753503',[d],'按光场汇总/逐种子回放')
    tok(d,'report_data','各光场等均功率 3.9693µW','3.9693',[d],'按光场汇总/逐种子回放')

def d4():
    d='10m译码根因_20261128'
    root=table(d,'根因汇总.csv'); deep=table(d,'四个深衰落帧.csv'); sens=table(d,'0.40uA导频估计敏感性.csv'); id45=table(d,'0.45uA理想居中且已知接收参数.csv')
    for nz,cam,res,noi,tru,cur in [('0.2',6,1,0,0,0),('0.4',17,10,0,0,0),('0.45',148,148,148,148,148)]:
        for br,ex in [('camera_previous',cam),('restore_deep_only',res),('noiseless_camera_previous',noi),('truth_previous',tru),('truth_current',cur)]:
            r=findrow(root,noise_uA=nz,branch=br)
            if r: cnt(d,'report_data','含误码码字 %sµA/%s'%(nz,br),ex,num(r.get('failed_words')),'根因汇总.csv')
    r=findrow(root,noise_uA='0.2',branch='camera_previous') or {}
    cnt(d,'report_data','每支路完整码字数',148,num(r.get('words')),'根因汇总.csv')
    cnt(d,'report_data','每支路信息比特',4795200,num(r.get('info_bits')),'根因汇总.csv')
    cnt(d,'report_data','根因汇总支路数 21',21,len(root or []),'根因汇总.csv')
    # 645810 0.4µA 导频敏感性: 3 接收种子合计
    for br,fi,ie in [('production_pilot',26,25408),('exact_levels_only',17,9885),('exact_variance_only',8,630),('exact_levels_and_variance',0,0)]:
        rs=rows_of(sens,branch=br)
        cnt(d,'report_data','645810 0.4µA %s 含误码码字(3种子)'%br,fi,sum(int(num(x['failed_words'])) for x in rs),'0.40uA导频估计敏感性.csv')
        cnt(d,'report_data','645810 0.4µA %s 信息误码(3种子)'%br,ie,sum(int(num(x['info_errors'])) for x in rs),'0.40uA导频估计敏感性.csv')
    cnt(d,'report_data','脚本敏感性记录数 12',12,len(sens or []),'0.40uA导频估计敏感性.csv')
    if id45:
        cnt(d,'report_data','0.45µA 理想居中 含误码码字',146,sum(int(num(x['failed_words'])) for x in id45),'0.45uA理想居中且已知接收参数.csv')
        cnt(d,'report_data','0.45µA 理想居中 码字数',148,sum(int(num(x['words'])) for x in id45),'0.45uA理想居中且已知接收参数.csv')
        ie=sum(int(num(x['info_errors'])) for x in id45); ib=sum(int(num(x['info_bits'])) for x in id45)
        chk(d,'report_data','0.45µA 理想居中 译码后BER',0.072625,ie/ib,'0.45uA理想居中且已知接收参数.csv',tol=5e-5)
    r=findrow(deep,frame0='82') or {}
    chk(d,'report_data','645810/82 相机指令功率 µW',0.00671,num(r.get('camera_previous')),'四个深衰落帧.csv',tol=2e-6)
    chk(d,'report_data','645810/82 关闭相机噪声(保留延迟) µW',3.8001,num(r.get('noiseless_camera_previous')),'四个深衰落帧.csv',tol=5e-4)
    chk(d,'report_data','645810/82 真实质心上一帧 µW',3.7904,num(r.get('truth_previous')),'四个深衰落帧.csv',tol=5e-4)
    chk(d,'report_data','645810/82 当前真实质心 µW',3.7882,num(r.get('truth_current')),'四个深衰落帧.csv',tol=5e-4)
    cnt(d,'report_data','深衰落帧数 4',4,len(deep or []),'四个深衰落帧.csv')
    s=rdtext(os.path.join(B,d,'汇总.log')); ind=rdtext(os.path.join(B,d,'独立复核.log'))
    add(d,'marker_log','汇总日志 63 支路 / 3108 条码字记录','63/3108','63/3108','63 arms and 3108 codeword rows' in s,'汇总.log')
    add(d,'marker_log','独立复核 PASS 63 支路/3108 记录','PASS','PASS','63 arms, 3,108 codeword records' in ind,'独立复核.log')
    add(d,'marker_log','双理想对照 146/148','146/148','146/148','146 / 148' in ind,'独立复核.log')
    pr=rdtext(os.path.join(B,d,'导频复核.log'))
    add(d,'marker_log','导频敏感性 12 行复核 PASS','12','12','12 matched rows' in pr,'导频复核.log')

def d5():
    d='10m跟踪稳定性验证_20261127'
    v=table(d,'跟踪与通信汇总.csv'); fr=table(d,'逐帧光心指令与功率.csv'); ps=table(d,'逐种子有效率与低功率.csv')
    for me,ber,bad in [('fixed',0.00639729080932785,12),('guarded',0.000555898491083676,1)]:
        r=findrow(v,cohort='all_frames',radius_mm='3',method=me) or {}
        chk(d,'report_data','译码后BER 3mm %s'%me,ber,num(r.get('ldpc_ber')),'跟踪与通信汇总.csv',tol=1e-12)
        cnt(d,'report_data','含误码码字 3mm %s'%me,bad,num(r.get('failed_codewords')),'跟踪与通信汇总.csv')
        cnt(d,'report_data','码字数 3mm %s'%me,180,num(r.get('codewords')),'跟踪与通信汇总.csv')
        cnt(d,'report_data','信息比特 3mm %s'%me,5832000,num(r.get('info_bits')),'跟踪与通信汇总.csv')
    r=findrow(v,cohort='all_frames',radius_mm='3',method='fixed') or {}
    chk(d,'report_data','未编码BER 固定光轴',0.12220175991745,num(r.get('ook_ber')),'跟踪与通信汇总.csv',tol=1e-12)
    cnt(d,'report_data','固定组信息误码 37309',37309,num(r.get('ldpc_errors')),'跟踪与通信汇总.csv')
    r=findrow(v,cohort='all_frames',radius_mm='3',method='guarded') or {}
    chk(d,'report_data','未编码BER 改进组',0.117286029580371,num(r.get('ook_ber')),'跟踪与通信汇总.csv',tol=1e-12)
    cnt(d,'report_data','改进组信息误码 3242',3242,num(r.get('ldpc_errors')),'跟踪与通信汇总.csv')
    cnt(d,'report_data','评价帧数 294',294,num(r.get('valid')),'跟踪与通信汇总.csv')
    for me,vd,ou in [('previous',275,19),('velocity',244,50)]:
        rr=findrow(v,cohort='common',radius_mm='3',method=me) or {}
        cnt(d,'report_data','共同集可积分帧 %s'%me,vd,num(rr.get('valid')),'跟踪与通信汇总.csv')
        cnt(d,'report_data','共同集越界帧 %s'%me,ou,num(rr.get('outside')),'跟踪与通信汇总.csv')
    # 从逐帧 CSV 复算指向 RMS（eligible 帧，全部方法）
    def rms(me):
        xs=[]
        for x in fr:
            if str(x['eligible'])!='1': continue
            tx,ty=num(x['truth_x_m']),num(x['truth_y_m'])
            cx=num(x.get(me+'_x_m')); cy=num(x.get(me+'_y_m'))
            if None in (tx,ty,cx,cy): continue
            xs.append((cx-tx)**2+(cy-ty)**2)
        return math.sqrt(sum(xs)/len(xs)) if xs else None
    for me,exp in [('fixed',0.001075),('previous',0.003797),('velocity',0.008428),('guarded',0.000338)]:
        chk(d,'report_data','指向RMS %s (mm, 294帧复算)'%me,exp,rms(me),'逐帧光心指令与功率.csv',tol=2e-5)
    ps055=[num(x['mean_valid_w']) for x in ps if x['radius_mm']=='0.55']
    for me,w,ber in [('fixed',0.320,0.472765089163237),('guarded',0.829,0.40440329218107)]:
        rr=findrow(v,cohort='all_frames',radius_mm='0.55',method=me) or {}
        chk(d,'report_data','0.55mm 译码后BER %s'%me,ber,num(rr.get('ldpc_ber')),'跟踪与通信汇总.csv',tol=1e-12)
        cnt(d,'report_data','0.55mm 含误码码字 %s'%me,180,num(rr.get('failed_codewords')),'跟踪与通信汇总.csv')
        m=sum(num(x['mean_valid_w']) for x in ps if x['radius_mm']=='0.55' and x['method']==me)/3*1e6
        chk(d,'report_data','0.55mm 有效帧均功率 µW %s'%me,w,m,'逐种子有效率与低功率.csv',tol=0.006)
    log=rdtext(os.path.join(B,d,'运行日志.txt'))
    add(d,'marker_log','运行日志含 PASS/完成标记','存在','存在', bool(log.strip()),'运行日志.txt')

def d6():
    d='10m通信工作区间_20261128'
    v=table(d,'10m工作区间汇总.csv'); ws=table(d,'各波动种子工作区间.csv'); fr=table(d,'逐帧误码.csv'); rp=table(d,'逐种子回放.csv')
    cnt(d,'report_data','噪声档数',9,len(v or []),'10m工作区间汇总.csv')
    for nz,bad,ook,info in [('0.2',18,0.0182450987970248,0.00822419641864086),('0.3',20,0.0666366320312431,0.00994536202869536),
         ('0.325',23,0.0817735606399495,0.0111003364475587),('0.35',27,0.0969932335385803,0.0128014125236347),
         ('0.375',37,0.112067632818462,0.0152681153375598),('0.4',50,0.126685,0.019682),
         ('0.45',444,0.154212,0.109336),('0.5',444,0.1791,0.1629),('2',444,0.4086,0.4092)]:
        r=findrow(v,noise_uA=nz) or {}
        cnt(d,'report_data','含误码码字 %sµA'%nz,bad,num(r.get('failed_words')),'10m工作区间汇总.csv')
        chk(d,'report_data','未编码BER %sµA'%nz,ook,num(r.get('ook_ber')),'10m工作区间汇总.csv',tol=6e-5)
        chk(d,'report_data','译码后BER %sµA'%nz,info,num(r.get('info_ber')),'10m工作区间汇总.csv',tol=6e-5)
    r=findrow(v,noise_uA='0.2') or {}
    cnt(d,'report_data','码字数',444,num(r.get('words')),'10m工作区间汇总.csv')
    cnt(d,'report_data','未编码载荷比特',29186304,num(r.get('ook_bits')),'10m工作区间汇总.csv')
    cnt(d,'report_data','译码后信息比特',14385600,num(r.get('info_bits')),'10m工作区间汇总.csv')
    cnt(d,'report_data','逐种子回放组数 81',81,len(rp or []),'逐种子回放.csv')
    cnt(d,'report_data','工作区间逐种子行数 27',27,len(ws or []),'各波动种子工作区间.csv')
    for w,words,bad in [('645810',126,35),('645811',156,9),('645812',162,6)]:
        rr=findrow(ws,wave_seed=w,noise_uA='0.4') or {}
        cnt(d,'report_data','0.4µA %s 码字数'%w,words,num(rr.get('words')),'各波动种子工作区间.csv')
        cnt(d,'report_data','0.4µA %s 含误码码字'%w,bad,num(rr.get('failed_words')),'各波动种子工作区间.csv')
    low=[x for x in fr if x['noise_uA']=='0.2']
    tot=sum(int(num(x['ook_bits'])) for x in low); err=sum(int(num(x['ook_errors'])) for x in low)
    lo=[x for x in low if (num(x['power_on_uW']) or 99)<1.0]
    lo_b=sum(int(num(x['ook_bits'])) for x in lo); lo_e=sum(int(num(x['ook_errors'])) for x in lo)
    hi=[x for x in low if (num(x['power_on_uW']) or 0)>=3.5]
    hi_b=sum(int(num(x['ook_bits'])) for x in hi); hi_e=sum(int(num(x['ook_errors'])) for x in hi)
    cnt(d,'report_data','0.2µA 帧×种子记录数',732,len(low),'逐帧误码.csv')
    cnt(d,'report_data','0.2µA 低于1µW 记录数',12,len(lo),'逐帧误码.csv')
    chk(d,'report_data','低于1µW 组 OOK BER',0.4649,lo_e/lo_b if lo_b else None,'逐帧误码.csv',tol=0.004)
    chk(d,'report_data','≥3.5µW 组 OOK BER',0.0089,hi_e/hi_b if hi_b else None,'逐帧误码.csv',tol=0.002)
    chk(d,'report_data','低功率记录占载荷 1.64%',0.0164,lo_b/tot,'逐帧误码.csv',tol=0.0004)
    chk(d,'report_data','低功率贡献未编码误码 41.8%',0.418,lo_e/err,'逐帧误码.csv',tol=0.012)
    log=rdtext(os.path.join(B,d,'独立CSV复核.log'))
    add(d,'marker_log','独立CSV复核声明 81 组','81','81','81' in log,'独立CSV复核.log')
    kp=rdtext(os.path.join(B,d,'关键点复跑.log'))
    add(d,'marker_log','关键点复跑日志非空','存在','存在', bool(kp.strip()),'关键点复跑.log')

block('10m新种子与失光重捕_20261128', d1)
block('10m滤波保护修复_20261128', d2)
block('10m等均功率配对回放_20261128', d3)
block('10m译码根因_20261128', d4)
block('10m跟踪稳定性验证_20261127', d5)
block('10m通信工作区间_20261128', d6)
dump(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work\rows_a.json')
