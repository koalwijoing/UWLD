# -*- coding: utf-8 -*-
import os,sys,csv,json
sys.stdout.reconfigure(encoding='utf-8')
OUT=r'E:\UWLD\研究\项目总体复核_20261130_105513\02_研究目录_常规'
DIRS=['10m新种子与失光重捕_20261128','10m滤波保护修复_20261128','10m等均功率配对回放_20261128','10m译码根因_20261128',
'10m跟踪稳定性验证_20261127','10m通信工作区间_20261128','10m重捕后持续跟踪_20261128','10m重捕定位改进_20261128',
'5m与10m同条件验证_20261127','5m动态散射_20261129','三维光强界面验收_20261128','参数公式界面验收_20261129',
'参数分类界面验收_20261128','各向异性与Málaga验收_20261128','接收机与BER专项_20261128','项目整改验收_20261128','末端散射分层_frozen']
struct=json.load(open(os.path.join(OUT,'work','struct.json'),encoding='utf-8'))
rows=json.load(open(os.path.join(OUT,'work','audit_rows.json'),encoding='utf-8'))
checks=[r for r in rows if r[1] in ('report_data','marker_log')]
nchk=len(checks); nok=sum(1 for r in checks if r[5]=='1')
STATUS={d:'PASS' for d in DIRS}
STATUS.update({'三维光强界面验收_20261128':'FAIL','参数公式界面验收_20261129':'FAIL','参数分类界面验收_20261128':'FAIL',
 '各向异性与Málaga验收_20261128':'PARTIAL','项目整改验收_20261128':'PARTIAL','末端散射分层_frozen':'PARTIAL'})
ISSUES={
'10m新种子与失光重捕_20261128':'无阻断项。清单 38/38 全部为目录内产物且重算一致；报告 4 组 BER/码字计数、234 帧、12/30/32/61 越界帧、24 事件行均与 CSV 复算一致；480 帧/24 事件/6 保护事件与 独立核对.txt 一致。回放批处理 MATLAB 退出清理异常已在报告说明。',
'10m滤波保护修复_20261128':'清单 28 项中 13 项指向外部（E:/UWLD 生产源码、历史归档），其 1 项外部文档（E:/UWLD/使用说明.md）现行哈希已变，非目录产物；目录内 15 项全一致。counts_1.log 保留 3.5µW 断言失败，报告已说明为"首跑探索线"，实测最低 3.393906µW 与 修复与验收.md 的 3.394µW 一致。',
'10m等均功率配对回放_20261128':'清单 32 项（19 目录内 + 13 外部）全部一致；四档 8 行汇总、36 对差值、69/86/89 有效帧与 6+19+31=56 排除帧全部复算一致。无缺项。',
'10m译码根因_20261128':'清单 51 项（38 目录内 + 13 外部）全部一致；根因汇总 21 支路、148 码字表、0.40/0.45µA 导频敏感性 12 行 3 种子合计（26/25408、17/9885、8/630、0/0）、146/148 与 7.2625% 全部复算一致。仿真结果.mat 288MB 仅核对 bytes（未重算 sha）。',
'10m跟踪稳定性验证_20261127':'清单 24/24 全为目录内且一致；四种对准方法的指向 RMS（1.075/3.797/8.428/0.338mm）均可由 逐帧光心指令与功率.csv 在 294 个 eligible 帧上复算一致；BER 12.220%/11.729%、译码后 0.640%→0.0556%、12/180→1/180、0.55mm 47.28%→40.44% 逐项一致。无缺项。',
'10m通信工作区间_20261128':'清单 43 项（33 目录内 + 10 外部）中 1 项外部（E:/UWLD/uwld_current_replay_data.m）现行哈希已变；9 档 444 码字、81 组回放、732/12/693 记录与 1.64%/41.8% 贡献率均从逐帧 CSV 复算一致。仿真结果.mat 仅核对 bytes。',
'10m重捕后持续跟踪_20261128':'清单 45 项（43 目录内 + 2 跨目录输入）全部一致；开发样本 11/23→8/23、最长 11→5、独立三序列 189 帧与 0 超差、双光斑 37→11 超差与 599781→521553 误码全部复算一致。仿真结果.mat 110MB×(3) 中 1 个 ≥200MB 仅核对 bytes。',
'10m重捕定位改进_20261128':'清单 41 项（39 目录内 + 2 跨目录输入）全部一致；640 帧配对表复算出 646232 压力 24 帧窗口超差 14/26→11/26、646120 几何恢复 480→160ms，与报告完全一致。仿真结果.mat 仅核对 bytes。',
'5m与10m同条件验证_20261127':'清单 54 项（48 目录内 + 6 外部）中 5 项外部（E:/UWLD/uwld_app.m、uwld_link_panel.m、uwld_receiver_replay.m、uwld_receiver_session.m、uwld_run.m）现行哈希已变，属生产代码演进，非目录产物；目录内 48 项全一致。2 个 310MB 仿真结果.mat 仅核对 bytes。8 组配对、散射 7.52/14.79/18.35/34.91%、NEE 648.28/40.98nW、95% 区间 −1.33~5.48pp 全部一致。',
'5m动态散射_20261129':'清单 25 项（17 目录内 + 8 外部）全部一致；9 行配对功率、命中数 99/100/100、13/16/16、1/2/2 与 5.19e-14/2.61µm/8.88e-16 三项验证指标全部一致。报告已声明双孔径功率未达 10% 精度、样本偏少（属已声明的研究限制，非缺陷）。',
'三维光强界面验收_20261128':'无中文报告、无交付清单、无 CSV/MAT 数据产物；仅 1 行 PASS 日志、3 张截图与 1 个 verify_spot_view.m，无法独立复核（日志中的 5m 双向一致声明无对应数据）。',
'参数公式界面验收_20261129':'无中文报告、无清单、无数据产物；日志两条 PASS 的 63 LaTeX 行/10 文本行/五个分组已用生产源码 uwld_parameter_equations.m 与 uwld_parameter_help.m 独立复核一致（63/10/73/5），但目录内无可校验记录与清单。',
'参数分类界面验收_20261128':'无中文报告、无清单、无数据；R2025a最终验收.log 记录断言失败（旧版脚本断言行），R2025a分类通过.log 为 22:17:41 的 PASS（脚本 22:17:06 已改），目录内无说明文件解释该矛盾，日志命名"最终验收"与内容不符。73 控件/5 分组已由生产源码复核一致。',
'各向异性与Málaga验收_20261128':'清单 30 项（21 目录内 + 9 外部）中 8 项外部（7 个 E:/UWLD 生产 .m 与 使用说明.md）现行哈希已变；报告与"第二次复核"称漂移仅 2 项，本轮实测为 8 项；"第二次复核当前指纹"9 项现仅 4 项一致。另保留 2 份失败界面日志（界面终验.log 报 Children 属性错误、界面回归.log 断言失败）与 1 份早期断言失败（界面验收.log 束腰采样不足），最终 PASS 为 最终界面验收.log；报告未说明这些中间失败。',
'接收机与BER专项_20261128':'清单 40 项（21 目录内 + 19 外部）中 2 项外部生产 .m 现行哈希已变；constant.log 未入清单（目录内 21/22 覆盖）。60 工况、12 LDPC 点、10 档回放、401593/402551、24373、0.12%/3.54%/5.50% 三项噪声方差偏差全部复算一致。',
'项目整改验收_20261128':'清单 83 项中 74 项指向 E:/UWLD 生产源码/参数，其中 15 项现行哈希与清单不符——该目录验收的是旧版代码，对本轮生产代码已过期；目录内 9 项全部一致。另 6 个日志未入清单，含 3 份中间失败/中断日志（数值验收.log Mie 偏差、数值复验.log mkdir 报错、最终数值验收.log onCleanup 警告），最终 PASS 为 最终交付数值验收.log。报告引用的 1,565,384/1,555,405/1,569,290 与 3,827,712 在本目录无数据文件，仅报告文字与"96 frames"日志；可在 接收机与BER专项_20261128/archive.log 与 5m与10m/旧档和分析工具回归.log 复核。',
'末端散射分层_frozen':'仅有 README + 2 个 .m，无交付清单/日志/数据产物；README 记录的两份 SHA256 与实际文件一致；但 README 指向的同目录 diagnostic_compatibility.json 不存在，"384 种子 / 144² 相对 L2 标准误 5.20%"无本地数据或日志支撑（需重跑数小时才能复现）。',
}
with open(os.path.join(OUT,'dir_status.csv'),'w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f)
    w.writerow(['dir','status','report_file','manifest_file','manifest_rows','manifest_pass','log_files','data_files','size_mb','issues'])
    for d in DIRS:
        st=struct[d]; m=st['man']
        rep='; '.join(st['report']) if st['report'] else '无'
        man=st['manifest'] or '无'
        mrows=m['rows'] if st['manifest'] else 0
        mpass='%d/%d'%(m['hit'],m['rows']) if st['manifest'] else '0/0'
        w.writerow([d,STATUS[d],rep,man,mrows,mpass,len(st['logs']),len(st['data']),'%.1f'%(st['bytes']/1048576),ISSUES[d]])
print('dir_status.csv written')
from collections import Counter
c=Counter(STATUS.values()); print(c)
tot_files=sum(struct[d]['n'] for d in DIRS); tot_mb=sum(struct[d]['bytes'] for d in DIRS)/1048576
tot_rows=sum(struct[d]['man']['rows'] for d in DIRS if struct[d]['manifest'])
tot_hit=sum(struct[d]['man']['hit'] for d in DIRS if struct[d]['manifest'])
tot_in=sum(struct[d]['man']['in_rows'] for d in DIRS if struct[d]['manifest'])
tot_out=sum(struct[d]['man']['out_rows'] for d in DIRS if struct[d]['manifest'])
mism_in=sum(len(struct[d]['man']['mism_in']) for d in DIRS)
mism_out=sum(len(struct[d]['man']['mism_out']) for d in DIRS)
big=sum(len(struct[d]['man']['big']) for d in DIRS)
print('files=%d size=%.1fMB rows=%d hit=%d in=%d out=%d mismIn=%d mismOut=%d big=%d checks=%d ok=%d'%(tot_files,tot_mb,tot_rows,tot_hit,tot_in,tot_out,mism_in,mism_out,big,nchk,nok))
json.dump({'files':tot_files,'mb':round(tot_mb,1),'rows':tot_rows,'hit':tot_hit,'in':tot_in,'out':tot_out,
           'mism_in':mism_in,'mism_out':mism_out,'big':big,'nchk':nchk,'nok':nok,'status':dict(c)}, open(os.path.join(OUT,'work','totals.json'),'w',encoding='utf-8'), ensure_ascii=False)
