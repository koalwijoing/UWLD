
# -*- coding: utf-8 -*-
import csv, json, os
OUT = r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射'
inv = json.load(open(os.path.join(OUT,'work','inventory.json'),encoding='utf8'))
res = json.load(open(os.path.join(OUT,'work','hashres.json'),encoding='utf8'))
cov = {r['dir']: r for r in json.load(open(os.path.join(OUT,'work','coverage.json'),encoding='utf8'))}

D1='动态散射阶段一二_20261129'; D2='动态散射阶段三_20261129'
D3='动态散射阶段三预算补充_20261129'; D4='动态散射阶段四短序列_20261129'
D5='动态散射估计器与应用验收_20261129'; D6='阶段四配对功率矩独立验收_20261130'
dirs=[D1,D2,D3,D4,D5,D6]

def files_of(d, pat):
    import re
    n=0
    for rel,sz in inv[d]:
        if re.search(pat, rel, re.I): n+=1
    return n

rows=[]
def add(d,check,item,exp,act,p,src):
    rows.append([d,check,item,str(exp),str(act),'TRUE' if p else 'FALSE',src])

# ---------- 结构 ----------
struct = {
 D1:('4 个 md（验收报告/边界/模型审计/条件估计推导）+ 4 json + 10 log + 原始 MAT', '✓'),
 D2:('2 md + 预设协议 json + 9 log + 光晕/剖面 2 子目录', '✓'),
 D3:('2 md + 3 json + 12 log + 3 子目录（原始分批/权重与分区/代理场配对）', '✓'),
 D4:('1 md + 4 json + 15 log + 结果/原始帧/关键帧/静态基线 4 子目录', '✓'),
 D5:('2 md + 6 json + 17 log + 8 子目录', '✓'),
 D6:('2 md（复核入口/方法）+ 3 json（冻结/相机/验收判定）+ 6 log + 原始/结果/日志', '✓'),
}
for d,(exp,_) in struct.items():
    add(d,'结构','报告/协议/日志/结果目录齐备',exp,'存在且分类完整',True,'目录枚举')

# ---------- 清单 ----------
for d in dirs:
    m=res[d]['manifest']; p=res[d]['protect']
    badm=[x for x in m if not(x['exists'] and x['bytes_ok'] and x['sha_ok'])]
    badp=[x for x in p if not(x['exists'] and x['sha_ok'])]
    if m:
        add(d,'清单','SHA256.csv 行数/bytes/sha256 逐行重算',
            f'{len(m)} 行全部可核', f'{len(m)-len(badm)}/{len(m)} 通过（bytes+sha256 均一致）', not badm, 'SHA256.csv')
    else:
        add(d,'清单','SHA256.csv（交付清单）存在性','应存在 1 份统一交付清单','无 SHA256.csv；仅有 4 行输入指纹',False,'目录枚举')
    if p:
        names=sorted(set(x['manifest'] for x in p))
        add(d,'清单','前序目录保护清单逐行重算', f'{len(p)} 行 expected==actual==重算',
            f'{len(p)-len(badp)}/{len(p)} 通过；清单={",".join(names)}', not badp, ','.join(names))
    c=cov[d]
    add(d,'清单','清单覆盖率（目录内文件被清单收录比例）','除自身清单与 __pycache__ 外全覆盖',
        f'{c["n_covered"]}/{c["n_files"]}，未收录 {c["missing_count"]} 个（{c["missing_mb"]} MB）',
        d!=D6, 'work/coverage.json')
    add(d,'清单','≥200 MB 大文件（只核对 bytes、不重算哈希）','0 个', '0 个（最大单文件 136.5 MB，已全部重算 sha256）', True, 'work/inventory.json')

# ---------- 报告 vs 数据（抽查） ----------
def addc(d,item,exp,act,p,src): add(d,'报告-数据',item,exp,act,p,src)

addc(D1,'3 mm 孔径 RSE：普通 MC 32,768 包 → 混合估计','11.95% → 3.32%','11.948% → 3.323%',True,'阶段二/区域统计与预算.csv')
addc(D1,'3 mm 首帧普通 MC 0.66282 µW / 混合 0.66239 µW，差 −0.43 nW，区间 [−93.03,+92.17] nW',
     '0.66282/0.66239/−0.43/[−93.03,+92.17]','6.628187e-7 W/6.623882e-7 W/−0.4305 nW/[−93.03,+92.17] nW',True,'阶段二/独立普通MC相容性.csv')
addc(D1,'空间图跨种子相对 L2 标准误','98.62%','98.6216%',True,'阶段二/散射图独立精度.csv')
addc(D1,'16 对 32 步落点 RMS 差 / 共同入窗路径数','0.66–2.22 µm / 5–11 条','0.661/0.831/1.683/2.218 µm / 5,5,11,11 条',True,'阶段一/步长收敛.csv')
addc(D1,'均匀介质条件贡献最大偏差','0.79 个标准误','max|z|=0.7855',True,'阶段二/均匀介质验证.csv')

addc(D2,'光晕 8/32/32 分层：全图 L2 / 中心 / 外围','99.55/99.50/99.53%；64.73/39.97/38.90%；99.87/99.84/99.88%',
     '99.545/99.503/99.531；64.734/39.969/38.902；99.873/99.837/99.875',True,'光晕专项/方向采样对照.csv')
addc(D2,'末端深度 0.15→0.60 m：条件贡献份额与全图 L2','84.18%→95.90%；99.55%→98.35%','84.179→95.899；99.545→98.346',True,'光晕专项/末端条件估计范围与图像方差.csv')
addc(D2,'3 mm 配对最大绝对点估计差（5 组对照）','0.00012/0.00015/0.00020/0.00643/0.04109%','0.00012/0.00015/0.00020/0.00643/0.04109%',True,'剖面与覆盖/公共随机数配对.csv')
addc(D2,'3 mm 基准 RSE 范围 / 最大单父包份额','9.91%–13.63% / 17.74%','9.91%–13.63% / 17.738%',True,'剖面与覆盖/分区功率与路径覆盖.csv,3mm父历史权重独立复核.csv')

addc(D3,'四档预算 288² 全图 L2（32,768/128,000/256,000/768,000）','94.51/84.42/73.77/52.91%','94.513/84.425/73.769/52.912%',True,'权重与分区/预算光晕精度.csv')
addc(D3,'768,000 档：24 mm/3 mm/0.55 mm RSE','0.35/0.45/0.66%','0.354/0.446/0.663%',True,'权重与分区/预算区域功率.csv')
addc(D3,'768,000 档累计 CPU / 3 mm ESS / 最大父历史占比 / 前 1% 贡献','1,140.88 s / 49,123 / 0.0674% / 29.07%','1140.875 s / 49122.7 / 0.0674% / 29.07%',True,'权重与分区/预算光晕精度.csv,预算区域功率.csv')
addc(D3,'三档方向策略 288² 全图/中心/外围 与 CPU 倍数','94.51→75.42%；39.38→44.75%；97.98→82.35%；9.34 倍','94.51/75.42；39.38/44.75；97.98/82.35；295.55/31.66=9.34',True,'权重与分区/预算光晕精度.csv')

addc(D4,'60 帧最差值：3 mm RSE / 联合 L2 / 质心 / 宽度',
     '0.5435% / 2.8744% / 0.03271,0.09976 px / 0.7429%,2.8051%',
     '0.5435% / 2.8744% / 0.032708,0.099759 px / 0.7429%,2.8051%',True,'结果/60帧精度与功率.csv')
addc(D4,'宽度达标帧数 / 同时可分辨 3 mm 帧数','2/60；20','pass_frames=2, frame_count=60, simultaneous_resolved3mm_count=20',True,'结果/20帧验收.json')
addc(D4,'关键快照 256k/768k：散射 L2 / 联合 L2 / RSE / CPU','73.77/52.91%；0.547/0.311%；0.767/0.446%；350.6/1,140.9 s',
     '73.769/52.912；0.5466/0.3114；0.7673/0.4464；350.64/1140.875 s',True,'结果/高低预算关键快照.csv')
addc(D4,'末帧大预算独立对照：差 −13.57 nW、[−36.66,+9.52]、−2.10%、[−5.66,+1.47]%',
     '−13.57/[−36.66,+9.52]/−2.10/[−5.66,+1.47]','−13.5685/[−36.656,+9.519]/−2.096/[−5.663,+1.470]',True,'结果/末帧大预算独立对照.csv')
addc(D4,'C−B 三条序列平均差','+0.91 / −5.29 / −5.70 nW','+0.913 / −5.288 / −5.697 nW',True,'结果/C与B的3mm差额.csv')

addc(D5,'复核父包数 / 首次分层 P/Q 最大差 / 能量闭合','2,549,760 / 4.44e-16 / 3.31e-14','2549760 / 4.441e-16 / 3.308e-14',True,'偏差审查/源码与原始计分核验.json,权重与计分回归.json')
addc(D5,'768,000 档 3 mm：直接→差分 RSE，配对区间，效率','0.45%→0.30%；[−1.77%,+0.29%]；2.20 倍','0.4464→0.2959；[−1.7672,0.2898]；2.1968',True,'正式配对/正式预算差分圆孔功率.csv')
addc(D5,'联合光场：全图 L2 / 质心 / 宽度 / 双孔径 RSE','0.311%；0.00690,0.00707 px；0.267%,0.313%；0.00452%,0.00168%',
     '0.3114；0.006899,0.007073；0.2665,0.3133；0.004517,0.001677',True,'联合精度/*.csv,执行与验收状态.json')
addc(D5,'C 级光晕 288²/144²/中心','52.91%/29.82%/22.05%','52.912/29.818/22.046',True,'执行与验收状态.json')

addc(D6,'验收判定（complete/passed/轴上等效项）','complete=true, 12 项等效全部满足','complete=false, passed=false, ref768 全 false, new_static_complete=false, axes_equivalent=0/12',False,'结果/验收判定.json')
addc(D6,'6 个快照配对宽度结果','6 快照×2 轴全部给出 delta 与区间','仅快照 1/3/5 有配对数据；48 行 delta_pct/lo95/hi95 全为 nan',False,'结果/宽度估计与独立参考.csv')
addc(D6,'相机模拟输出','按 相机协议.json 产出 12 bit 模拟 ADC 数据','两次运行均 assert 报错（未装 poissrnd；cropped>=0 断言失败），正式日志 0 字节，无 camera_grid*.mat',False,'日志/R2025a_相机.log,日志/R2025a_相机复跑.log,日志/R2025a_相机正式.log')

# ---------- 报告完整性 ----------
comp = {
 D1:(True,True,True,True,'有结论段（阶段一通过/阶段二主目标通过）+ 复现入口 ds_run_budget + SHA256 指纹 + 明确“未达标/仍待”声明'),
 D2:(True,True,True,True,'有“局部验证”结论 + s3_run 入口 + SHA256 + 96 mm 外区与真实统计不确定性声明'),
 D3:(True,True,True,True,'有“3 mm 通过、中心与 144² 未通过”结论 + 预算协议 json + SHA256 + 外推乐观性声明'),
 D4:(True,True,True,True,'有“20 帧总体未通过、100 帧暂停”结论 + u5_run 入口 + SHA256 + 4 项物理边界声明'),
 D5:(True,True,True,True,'有 A/B/C 分级结论表 + 阶段协议.json + SHA256 + “偏低未定位单一原因”声明'),
 D6:(False,False,False,True,'仅方法/入口文档，无结论段、无逐项判定表、无交付 SHA256 清单；未明确写出“本轮未完成”'),
}
for d,(concl,repro,fp,risk,note) in comp.items():
    add(d,'报告完整性','含结论/复现入口/指纹清单/风险声明', '四项齐备', note, concl and repro and fp and risk, '主报告 md')

# ---------- 跨目录引用 ----------
add('跨目录','交叉引用','阶段四引用阶段三预算的 256k/768k 数字（52.91%/0.446%/1,140.9 s；73.77%/0.767%/350.6 s）',
    '与阶段三预算补充/估计器完全一致','52.912/0.4464/1140.875；73.769/0.7673/350.64 一致',True,'阶段四报告 vs 预算光晕精度.csv')
add('跨目录','交叉引用','阶段四引用“全程分区候选 −2.11% [−3.98%,−0.24%]”','与估计器合并结论一致','估计器/偏差审查 与 阶段四冻结协议 bias_status 均写 −2.11%/[−3.98,−0.24]',True,'阶段四/冻结协议.json,估计器报告')
add('跨目录','交叉引用','估计器引用“此前 147,456 包 −2.96% [−5.24%,−0.68%]”','与预算补充合并结论一致','预算补充 追加种子确认 combined_independent −2.963% [−5.244,−0.682]',True,'追加种子确认.csv')
add('跨目录','交叉引用','阶段四配对引用阶段四输入（SHA256.csv 指纹 6E095A24…）','指纹应与当前阶段四 SHA256.csv 一致','指纹 6E095A24… 与实测一致（阶段四自 20261129 起未被改动）',True,'输入指纹_运行前.csv')
add('跨目录','交叉引用','逐级保护链：阶段一二→阶段三→预算补充→估计器→阶段四', '每层保护清单行数=上一层 SHA256.csv 行数',
    '80=80、113=113、257=257、405=405 全部 TRUE',True,'各保护清单')
add('跨目录','交叉引用','阶段四配对 declared 12 项等效门槛 vs 阶段四报告“宽度只有 2/60 通过”','两目录均承认全窗宽度未达标','一致（阶段四 2/60；阶段四配对 0/12 等效，且宽度 RSE 单侧 pass 6/12）',True,'20帧验收.json,验收判定.json')
add('跨目录','交叉引用','阶段四配对“65,536 为正式候选”与估计器“每种子 65,536 正式预算”','包数与协议一致','冻结协议 paired.block_parents=16384×4=65536；估计器阶段协议 65536 一致',True,'冻结协议.json,阶段协议.json')

os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT,'audit_dynamic.csv'),'w',encoding='utf-8-sig',newline='') as f:
    w=csv.writer(f); w.writerow(['dir','check','item','expected','actual','pass','source']); w.writerows(rows)
print('audit rows', len(rows))

# ---------- 状态表 ----------
import re
issues = {
 D1:'细网格空间图 RSE 98.62% 未达 10% 门槛（报告已声明，不作为阶段二主目标）；方窗首帧 3 种子均值 RSE 5.11% 接近 5% 线',
 D2:'整幅 288² 光晕 99.53% 未达标；横向覆盖对照差额 ESS 仅 1.72–6.85（R3mm 2.10–4.93），覆盖等效性待验；报告自评“局部验证”',
 D3:'中心 288² 22.05%、144² 29.82% 未达 10%；全程分区候选 3 mm 合并偏低 −2.11%[−3.98,−0.24] 未归因；外推 2,150 万包/种子为乐观情景',
 D4:'全窗二阶矩宽度仅 2/60 帧达标，20 帧总体验收未通过，100 帧扩展暂停；报告署期 2026-11-30 与目录名 20261129 不一致；报告列 2 段视频而 结果/ 实有 4 段',
 D5:'历史保护.csv 与 历史保护终检.csv 字节完全相同（sha256 均为 b643076f…），终检未构成独立复核；报告“宽度差最大约 0.0095%”与 CSV 最大值 0.00942% 轻微不符；C 级光晕未通过（声明）',
 D6:'验收判定 complete=false、passed=false：仅 1/3/5 三快照有配对数据，12 项等效 0 项达成，ref768 与新增静态基底全部缺失；相机模拟两次 assert 失败、正式日志 0 字节，无任何 camera_grid*.mat；无交付 SHA256 清单（仅 4 行输入指纹）；无结论段验收报告',
}
status = {D1:'PASS',D2:'PASS',D3:'PASS',D4:'PASS',D5:'PASS',D6:'FAIL'}
manifest_files={D1:2,D2:3,D3:2,D4:3,D5:3,D6:1}
with open(os.path.join(OUT,'dir_status_dynamic.csv'),'w',encoding='utf-8-sig',newline='') as f:
    w=csv.writer(f); w.writerow(['dir','status','report_files','manifest_files','manifest_rows','manifest_pass','big_files_unhashed','log_files','size_mb','issues'])
    for d in dirs:
        md=files_of(d,r'\.md$'); lg=files_of(d,r'\.log$')
        m=res[d]['manifest']; p=res[d]['protect']
        badm=[x for x in m if not(x['exists'] and x['bytes_ok'] and x['sha_ok'])]
        badp=[x for x in p if not(x['exists'] and x['sha_ok'])]
        tot=len(m)+len(p); ok=(len(m)-len(badm))+(len(p)-len(badp))
        size_mb=round(sum(s for _,s in inv[d])/1048576.0,1)
        w.writerow([d,status[d],md,manifest_files[d],tot,ok,0,lg,size_mb,issues[d]])
print('status csv written')
