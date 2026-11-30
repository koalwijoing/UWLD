
import csv, os
OUT = r'E:\UWLD\研究\阶段四五六独立复核_20261130\03_阶段六'
path=os.path.join(OUT,'audit_阶段六_主表.csv')
rows=list(csv.DictReader(open(path,encoding='utf-8-sig')))
add=[
 dict(item_id='C6-DEL-01',module='交付物',claim='结果/动态CIR抽头与动态空间图.mat 的抽头立方',
      reported='gain 维度依次为工况/MC组/区域/阶次/时延箱',recalc='gain 形状 (12,4,3,5,21)；delay_edges_ps 22 个边界与 冻结协议.json 完全一致；组均值与组标准误与 CIR逐阶抽头.csv 逐行相同（最大差 0，n=3780）',
      method='scipy.io.loadmat 读 gain/labels/delay_edges_ps，按 labels=(wave,frame,t_s,design) 建索引，对 4 组取均值与 ddof=1 标准误，与 CSV 比对',
      tolerance='0',grade='A',note='12 个工况 = 9 legacy + 3 region，标签顺序与 CSV 一致'),
 dict(item_id='C6-DEL-02',module='交付物',claim='弹道分量与 ball_w 一致',
      reported='弹道为参考时延零超时延单抽头',recalc='gain[0,0,0,0,4]·input_w = 6.39278612067049e-05 W = ball_w[0]（逐位相同），且弹道只落在第 5 个箱 [0,0.025) ps',
      method='读 MAT gain 与 wave MAT 的 ball_w 比对',tolerance='0',grade='A',note='B_w 求和同样等于 ball_w[0]'),
 dict(item_id='C6-DEL-03',module='交付物',claim='动态空间图（绝对尺度）',
      reported='9 个主快照记录空间图与弹道分量',recalc='spatial 12 项存在，各含 wave_seed/frame/design + 288×288 的 scatter_map_w 与 ballistic_map_w',
      method='读 MAT 的 spatial 结构',tolerance='—',grade='B',
      note='空间图数值与方差分解属另一审计员范围（本任务明确不含空间方差分解），本轮只验证结构完整性与维度'),
]
w=csv.DictWriter(open(path,'w',encoding='utf-8-sig',newline=''),fieldnames=['item_id','module','claim','reported','recalc','method','tolerance','grade','note'])
w.writeheader(); w.writerows(rows); w.writerows(add)
from collections import Counter
print('total items', len(rows)+len(add), dict(Counter(r['grade'] for r in rows+add)))
