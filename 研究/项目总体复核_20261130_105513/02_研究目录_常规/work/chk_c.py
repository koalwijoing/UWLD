# -*- coding: utf-8 -*-
import os,sys,re,json,hashlib,datetime
sys.path.insert(0, r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work')
from audlib import *
def block(name, fn):
    try: fn(); print('[OK]', name)
    except Exception as e:
        import traceback; traceback.print_exc(); add(name,'error','检查脚本异常','no error',repr(e),False,'work/chk_c.py')

def d13():
    d='参数分类界面验收_20261128'
    hp=rdtext(r'E:\UWLD\uwld_parameter_help.m')
    rows=[l for l in hp.splitlines() if re.match(r"^'[a-z0-9_]+',\d,", l)]
    g=re.search(r'groups = \[(.*?)\];', hp); ngrp=len(re.findall(r'"[^"]+"', g.group(1))) if g else 0
    cnt(d,'report_data','参数控件总数 73',73,len(rows),'E:/UWLD/uwld_parameter_help.m')
    cnt(d,'report_data','参数分组数 5',5,ngrp,'E:/UWLD/uwld_parameter_help.m')
    lg=rdtext(os.path.join(B,d,'R2025a验收.log')); lg2=rdtext(os.path.join(B,d,'R2025a分类通过.log'))
    add(d,'marker_log','R2025a验收.log 声明 73 控件/5 分组','73/5','73/5','73 controls, 5 categories' in lg,'R2025a验收.log')
    add(d,'marker_log','R2025a分类通过.log 声明 PASS','PASS','PASS','PASS parameter help: 73 controls' in lg2,'R2025a分类通过.log')
    fin=rdtext(os.path.join(B,d,'R2025a最终验收.log'))
    add(d,'marker_log','R2025a最终验收.log 为断言失败记录','断言失败','断言失败','断言失败' in fin,'R2025a最终验收.log')
    m=rdtext(os.path.join(B,d,'verify_parameter_organization.m'))
    m59=m.splitlines()[58] if len(m.splitlines())>58 else ''
    add(d,'marker_log','失败日志与实际脚本断言行不一致（脚本已改）','日志断言含 相机读出噪声 / 现脚本不含','%s'%('现脚本符合' if '相机读出噪声' not in m else '现脚本仍含'),'相机读出噪声' in fin and '相机读出噪声' not in m,'verify_parameter_organization.m:59 vs R2025a最终验收.log')
    t_m=os.path.getmtime(os.path.join(B,d,'verify_parameter_organization.m'))
    t_l=os.path.getmtime(os.path.join(B,d,'R2025a最终验收.log'))
    t_p=os.path.getmtime(os.path.join(B,d,'R2025a分类通过.log'))
    add(d,'marker_log','修正顺序：失败日志→脚本修改→PASS 日志','T_fail<T_script<T_pass','T_fail<T_script<T_pass' if (t_l<t_m<t_p) else '顺序不符', t_l<t_m<t_p,'文件时间戳')
    has_md=any(f.endswith('.md') for f in os.listdir(os.path.join(B,d)))
    add(d,'structure','目录内 md 验收报告','存在','存在' if has_md else '缺失', has_md,'目录清单')

def d14():
    d='各向异性与Málaga验收_20261128'
    js=json.loads(rdtext(os.path.join(B,d,'验收指标.json')))
    chk(d,'report_data','基线光场算例数 9',9,js['baseline_cases'],'验收指标.json')
    chk(d,'report_data','最大窗口功率相对误差',1.48e-14,js['power_error'],'验收指标.json',tol=5e-16)
    chk(d,'report_data','合成样本 Málaga KS',0.0124,js['synthetic_ks'],'验收指标.json',tol=5e-5)
    chk(d,'report_data','合成样本 对数正态 KS',0.0726,js['synthetic_lognormal_ks'],'验收指标.json',tol=5e-5)
    cnt(d,'report_data','归档拟合组数 12',12,js['archive_fits'],'验收指标.json')
    fit=table(d,'归档功率拟合.csv')
    cnt(d,'report_data','拟合表行数 12',12,len(fit or []),'归档功率拟合.csv')
    cnt(d,'report_data','触及搜索边界组数 11',11,sum(1 for r in fit if r['bounded']=='1'),'归档功率拟合.csv')
    cnt(d,'report_data','闪烁低于模型下限 9 组',9,sum(1 for r in fit if (num(r['scintillation']) or 1)<0.07080078125),'归档功率拟合.csv')
    cnt(d,'report_data','样本 KS 优于对数正态 2 组',2,sum(1 for r in fit if (num(r['ks_malaga']) or 9)<(num(r['ks_lognormal']) or 0)),'归档功率拟合.csv')
    r=findrow(fit,distance_m='5',wave_seed='645810',radius_mm='3') or {}
    chk(d,'report_data','5m/3mm Málaga KS (约0.538)',0.538,num(r.get('ks_malaga')),'归档功率拟合.csv',tol=5e-4)
    az=table(d,'方位角与光斑对照.csv')
    cnt(d,'report_data','方向性对照行数 12',12,len(az or []),'方位角与光斑对照.csv')
    exp={'isotropic':(0.135,0.102,1.155,1.177),'tilt40_az0':(0.061,0.114,1.147,1.176),
         'tilt90_az0':(0.036,0.116,1.147,1.170),'tilt90_az90':(0.158,0.039,1.167,1.149)}
    for k,(sx,sy,wx,wy) in exp.items():
        rr=rows_of(az,condition=k)
        chk(d,'report_data','%s 质心x标准差 mm'%k,sx,sum(num(x['center_sd_x_mm']) for x in rr)/len(rr),'方位角与光斑对照.csv',tol=0.002)
        chk(d,'report_data','%s 质心y标准差 mm'%k,sy,sum(num(x['center_sd_y_mm']) for x in rr)/len(rr),'方位角与光斑对照.csv',tol=0.002)
        chk(d,'report_data','%s x二阶矩半径 mm'%k,wx,sum(num(x['mean_width_x_mm']) for x in rr)/len(rr),'方位角与光斑对照.csv',tol=0.002)
        chk(d,'report_data','%s y二阶矩半径 mm'%k,wy,sum(num(x['mean_width_y_mm']) for x in rr)/len(rr),'方位角与光斑对照.csv',tol=0.002)
    nl=rdtext(os.path.join(B,d,'数值终验.log'))
    add(d,'marker_log','数值终验 WAVE PASS 9 例/1.48e-14','存在','存在','WAVE PASS cases=9 power_error=1.48e-14' in nl,'数值终验.log')
    add(d,'marker_log','数值终验 MALAGA PASS n=1200','存在','存在','MALAGA PASS synthetic n=1200' in nl,'数值终验.log')
    add(d,'marker_log','数值终验 ARCHIVE PASS 12 fits','存在','存在','ARCHIVE PASS 12 fits' in nl,'数值终验.log')
    fin=rdtext(os.path.join(B,d,'最终界面验收.log'))
    add(d,'marker_log','最终界面验收 GUI PASS 22/22','存在','存在','22/22 fitted frames' in fin,'最终界面验收.log')
    u1=rdtext(os.path.join(B,d,'界面终验.log')); u2=rdtext(os.path.join(B,d,'界面回归.log'))
    add(d,'marker_log','目录含 2 份失败界面日志（终验/回归）','2','%d'%(('Children' in u1) + ('断言失败' in u2)), ('Children' in u1) and ('断言失败' in u2),'界面终验.log + 界面回归.log')
    # 第二次复核当前指纹 现存一致性
    fp=table(d,'第二次复核当前指纹.csv')
    ok=0; tot=0
    for r in fp or []:
        p=r['Path']; tot+=1
        if os.path.exists(p):
            h=hashlib.sha256(open(p,'rb').read()).hexdigest().upper()
            if h==r['Hash'].upper(): ok+=1
    add(d,'manifest','第二次复核“当前指纹”现存一致项','%d/%d'%(tot,tot),'%d/%d'%(ok,tot), ok==tot,'第二次复核当前指纹.csv')

def d15():
    d='接收机与BER专项_20261128'
    v=table(d,'BER功率噪声汇总.csv'); l=table(d,'LDPC定功率工作点.csv'); a=table(d,'10m回放汇总.csv'); n=table(d,'物理噪声方差核对.csv')
    cnt(d,'report_data','恒定功率工况数 60',60,len(v or []),'BER功率噪声汇总.csv')
    r=findrow(v,power_on_uW='4.08',sigma_uA='2') or {}
    chk(d,'report_data','4.08µW/2µA 解析 BER',0.403306,num(r.get('analytic_ber')),'BER功率噪声汇总.csv',tol=1e-5)
    cnt(d,'report_data','4.08µW/2µA 已知门限误码',401593,num(r.get('known_threshold_errors')),'BER功率噪声汇总.csv')
    cnt(d,'report_data','4.08µW/2µA 生产导频误码',402551,num(r.get('pilot_threshold_errors')),'BER功率噪声汇总.csv')
    cnt(d,'report_data','4.08µW/2µA 比特数 996800',996800,num(r.get('bits')),'BER功率噪声汇总.csv')
    cnt(d,'report_data','LDPC 工作点数 12',12,len(l or []),'LDPC定功率工作点.csv')
    for p,s,fw,ber in [('4.08','0.3',0,0.0),('4.08','0.4',0,0.0),('4.08','0.5',18,0.1421),('4.08','2',18,0.0),('20','2',0,0.0)]:
        rr=findrow(l,power_on_uW=p,sigma_uA=s) or {}
        cnt(d,'report_data','LDPC %sµW/%sµA 失败码字'%(p,s),fw,num(rr.get('failed_codewords')),'LDPC定功率工作点.csv')
        if ber:
            chk(d,'report_data','LDPC %sµW/%sµA 译码后BER'%(p,s),ber,num(rr.get('info_ber')),'LDPC定功率工作点.csv',tol=5e-5)
        if rr: cnt(d,'report_data','LDPC %sµW/%sµA 码字数 18'%(p,s),18,num(rr.get('codewords')),'LDPC定功率工作点.csv')
    cnt(d,'report_data','10m 回放档数 10',10,len(a or []),'10m回放汇总.csv')
    for cond,ook,info,fw in [('0.2',0.009104,0.0,0),('0.3',0.057498,0.0,0),('0.4',0.118340,0.004250,8),
                             ('0.5',0.171820,0.154132,177),('2',0.406275,0.405910,177)]:
        rr=None
        for x in a or []:
            if ('等效 %s µA'%cond) == x['condition'].strip(): rr=x; break
        if not rr: continue
        chk(d,'report_data','10m 等效%sµA OOK BER'%cond,ook,num(rr.get('ook_ber')),'10m回放汇总.csv',tol=1e-5)
        if info: chk(d,'report_data','10m 等效%sµA 译码后BER'%cond,info,num(rr.get('info_ber')),'10m回放汇总.csv',tol=1e-5)
        cnt(d,'report_data','10m 等效%sµA 含误码码字'%cond,fw,num(rr.get('failed_codewords')),'10m回放汇总.csv')
        cnt(d,'report_data','10m 等效%sµA 码字数 177'%cond,177,num(rr.get('codewords')),'10m回放汇总.csv')
        cnt(d,'report_data','10m 等效%sµA 信息比特 5734800'%cond,5734800,num(rr.get('info_bits')),'10m回放汇总.csv')
    r=findrow(a,condition='等效 0.4 µA') or {}
    cnt(d,'report_data','0.4µA 译码后误码数 24373',24373,num(r.get('info_errors')),'10m回放汇总.csv')
    # 物理噪声方差
    mx_mc=0; mx_rep=0; mx_wf=0
    for x in n or []:
        th=num(x['decision_theory_a2']); mc=num(x['gaussian_mc_a2']); rp=num(x['replay_decision_a2']); wf=num(x['replay_waveform_sample_a2'])
        if th and mc: mx_mc=max(mx_mc,abs(mc-th)/th)
        if th and rp: mx_rep=max(mx_rep,abs(rp-th)/th)
        if th and wf: mx_wf=max(mx_wf,abs(wf-4*th)/(4*th))
    chk(d,'report_data','解析方差 vs 独立抽样 最大相对差',0.0012,mx_mc,'物理噪声方差核对.csv',tol=0.0004)
    chk(d,'report_data','回放方差 最大偏差',0.0354,mx_rep,'物理噪声方差核对.csv',tol=0.003)
    chk(d,'report_data','波形采样 vs 4σ² 最大偏差',0.0550,mx_wf,'物理噪声方差核对.csv',tol=0.005)
    ar=rdtext(os.path.join(B,d,'archive.log')); co=rdtext(os.path.join(B,d,'constant.log')); ld=rdtext(os.path.join(B,d,'ldpc.log'))
    add(d,'marker_log','archive.log 96帧/3827712/三方法误码','存在','存在', all(k in ar for k in ['96 frames','3827712','1565384 / 1555405 / 1569290']),'archive.log')
    add(d,'marker_log','constant.log 60 工况 PASS','存在','存在','PASS 60 constant cases' in co,'constant.log')
    add(d,'marker_log','ldpc.log 12 点 36 run PASS','存在','存在','PASS constant LDPC matrix, 36 runs' in ld,'ldpc.log')
    # 历史三方法误码在逐种子 CSV 中
    tok(d,'report_data','三方法历史误码可在逐种子CSV找到','1565384',[d],'10m逐种子回放.csv')

def d16():
    d='项目整改验收_20261128'
    ph=table(d,'相位谱格点对照.csv'); pf=table(d,'相函数接收功率对照.csv')
    r=findrow(ph,window_m='0.024',grid='288',subharmonics='3',area='0') or {}
    chk(d,'report_data','24mm/轴比3/90°/3级 中心采样 结构函数比',1.596,num(r.get('structure_perpendicular_rel')),'相位谱格点对照.csv',tol=5e-4)
    chk(d,'report_data','24mm/轴比3/90°/3级 中心采样 梯度方差比',1.254,num(r.get('gradient_perpendicular_rel')),'相位谱格点对照.csv',tol=5e-4)
    r=findrow(ph,window_m='0.024',grid='288',subharmonics='3',area='1') or {}
    chk(d,'report_data','24mm/轴比3/90°/3级 面积平均 结构函数比',0.932,num(r.get('structure_perpendicular_rel')),'相位谱格点对照.csv',tol=5e-4)
    chk(d,'report_data','24mm/轴比3/90°/3级 面积平均 梯度方差比',0.966,num(r.get('gradient_perpendicular_rel')),'相位谱格点对照.csv',tol=5e-4)
    cnt(d,'report_data','相位谱格点表行数 8',8,len(ph or []),'相位谱格点对照.csv')
    for mname in ('Mie mixture','Petzold'):
        rr=findrow(pf,model=mname) or {}
        add(d,'report_data','相函数对照含 %s 行'%mname,'存在','存在' if rr else '缺失', bool(rr),'相函数接收功率对照.csv')
    add(d,'report_data','Petzold 参考表 55 个数据点','55','%d'%len([x for x in rdtext(r'E:\UWLD\参数\petzold_average_particle.csv').splitlines() if x.strip()]), len([x for x in rdtext(r'E:\UWLD\参数\petzold_average_particle.csv').splitlines() if x.strip()])==55,'E:/UWLD/参数/petzold_average_particle.csv')
    vr=rdtext(os.path.join(B,d,'verify_repairs.m'))
    add(d,'report_data','相函数试算 2 种子/16384 光子包','2/16384','2/16384','mc_count=2' in vr and 'packets=16384' in vr,'verify_repairs.m')
    tok(d,'report_data','历史回放 3,827,712 比特在本目录可查','3,827,712',[d],'本目录 CSV/日志')
    tok(d,'report_data','历史三方法误码在本目录可查','1,565,384',[d],'本目录 CSV/日志')
    fin=rdtext(os.path.join(B,d,'最终交付数值验收.log'))
    cnt(d,'marker_log','最终交付数值验收 PASS 行数',6,fin.count('PASS'),'最终交付数值验收.log')
    add(d,'marker_log','最终交付数值验收含 96 帧归档回归','存在','存在','exact archival BER regression, 96 frames' in fin,'最终交付数值验收.log')
    nv=rdtext(os.path.join(B,d,'数值验收.log')); nf=rdtext(os.path.join(B,d,'数值复验.log')); nz=rdtext(os.path.join(B,d,'最终数值验收.log'))
    add(d,'marker_log','中间失败日志 3 份（Mie/mkdir/onCleanup）','3','%d'%(('Mie 相函数' in nv)+('mkdir' in nf)+('onCleanup' in nz)), ('Mie 相函数' in nv) and ('mkdir' in nf) and ('onCleanup' in nz),'数值验收.log + 数值复验.log + 最终数值验收.log')
    add(d,'marker_log','界面终验 PASS','存在','存在','PASS current R2025a GUI' in rdtext(os.path.join(B,d,'最终交付界面验收.log')),'最终交付界面验收.log')
    tok(d,'report_data','跨目录可复核历史三方法误码','1,565,384',['接收机与BER专项_20261128'],'接收机与BER专项/archive.log')

def d17():
    d='末端散射分层_frozen'
    dp=os.path.join(B,d)
    rd=rdtext(os.path.join(dp,'README.md'))
    for f,exp in [('terminal_scatter_experiment.m','E38D7A5A00C4B333AB1B6E35FEC1DC0B8176DEB33FB5D5D39F0EA8F1BBE36935'),
                  ('first_flight_strata.m','C940453D99858A760116F168C89EB9C7B76A381B724761DCAE5508668B66256D')]:
        h=hashlib.sha256(open(os.path.join(dp,f),'rb').read()).hexdigest().upper()
        add(d,'manifest','README 记录 %s 的 SHA256 与实际一致'%f,exp,h,h==exp,'README.md + 实际重算')
    add(d,'structure','README 声称的同目录 diagnostic_compatibility.json','存在','不存在',
        os.path.exists(os.path.join(dp,'diagnostic_compatibility.json')),'README.md 第 6 行')
    add(d,'structure','目录内交付清单 CSV','存在','缺失', any(f.lower().endswith('.csv') for f in os.listdir(dp)),'目录清单')
    add(d,'structure','目录内运行日志','存在','缺失', any(f.lower().endswith('.log') for f in os.listdir(dp)),'目录清单')
    add(d,'structure','目录内数据/图产物','存在','缺失', any(f.lower().endswith(('.csv','.mat','.png','.json')) for f in os.listdir(dp)),'目录清单')
    add(d,'report_data','README 声明 384 种子/5.20% 有本地数据支持','有','无(仅 README 文字)',
        any(f.lower().endswith(('.csv','.mat','.log')) for f in os.listdir(dp)),'README.md')
    add(d,'report_data','README 引用的备份路径存在','存在','存在', os.path.exists(r'E:\UWLD_10m散射光晕验证_20261126\正式验证_20261127\frozen'),'README.md 第 4 行')

block('参数分类界面验收_20261128', d13)
block('各向异性与Málaga验收_20261128', d14)
block('接收机与BER专项_20261128', d15)
block('项目整改验收_20261128', d16)
block('末端散射分层_frozen', d17)
dump(r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规\work\rows_c.json')
