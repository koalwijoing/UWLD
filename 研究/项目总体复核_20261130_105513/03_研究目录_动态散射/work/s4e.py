
# -*- coding: utf-8 -*-
import csv, os
R = r'E:/UWLD/研究/动态散射阶段三预算补充_20261129'
with open(os.path.join(R,'权重与分区/最高权重父历史.csv'),encoding='utf-8-sig',newline='') as f:
    rows=list(csv.DictReader(f))
def fl(s):
    try: return float(s)
    except: return None
print('regions:', sorted(set(r['region'] for r in rows)))
seen=set()
for r in rows:
    k=r['region']
    if k in seen: continue
    seen.add(k)
    print(f"  region={k:<8} rank={r['rank']:>3} design={r['design']} ff={r['first_flight_m'][:9]} lr={r['first_flight_likelihood_ratio'][:8]} lastz={r['last_analog_z_m'][:8]} anal={r['analog_power_scale_w'][:10]} cond={r['conditional_power_scale_w'][:10]} candz={r['candidate_collision_z_m'][:8]} path={r['candidate_actual_path_m'][:8]} pq={r['candidate_p_over_q'][:7]}")
# search 0.933 & analog>0
for r in rows:
    ff=fl(r['first_flight_m']); an=fl(r['analog_power_scale_w'])
    if ff and 0.925<ff<0.94 and an and an>0:
        lz=fl(r['last_analog_z_m'])
        print(f"  HIT region={r['region']} ff={ff:.4f} lr={r['first_flight_likelihood_ratio'][:8]} lastz={r['last_analog_z_m'][:9]} axial_before={5.0-lz if lz else None} anal={an:.4e} cond={r['conditional_power_scale_w'][:10]}")
        break
