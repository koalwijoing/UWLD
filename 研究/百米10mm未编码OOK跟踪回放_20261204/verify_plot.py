from pathlib import Path
import csv
import math
import statistics
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

here = Path(__file__).resolve().parent
with (here/'逐帧回放.csv').open(encoding='utf-8-sig') as f:
    rows = list(csv.DictReader(f))
with (here/'分组统计.csv').open(encoding='utf-8-sig') as f:
    summaries = list(csv.DictReader(f))
for row in summaries:
    samples = [x for x in rows if x['method']==row['method'] and x['valid']=='1']
    column = {'own':'valid','common4':'common4','primary_available':'primary_pair',
              'fixed_low_available':'fixed_low'}[row['cohort']]
    samples = [x for x in samples if x[column]=='1']
    assert len(samples)==int(row['frames'])
    assert sum(int(x['errors']) for x in samples)==int(row['errors'])
    assert sum(float(x['ber'])>0.003 for x in samples)==int(row['above_target'])
    assert 39872*len(samples)==int(row['bits'])
    assert math.isclose(statistics.mean(float(x['power_on_mW']) for x in samples),float(row['mean_mW']),rel_tol=1e-12)
plt.rcParams['font.family'] = 'Microsoft YaHei'
fig, ax=plt.subplots(figsize=(8,3.8), layout='constrained')
for method,label,color in [('fixed','固定光轴','#28466c'),('protected','滤波保护跟踪','#007e79')]:
    pts=[x for x in rows if x['method']==method and x['primary_pair']=='1']
    ax.plot([float(x['time_s']) for x in pts],[float(x['power_on_mW']) for x in pts],label=label,color=color,lw=1.8)
weak=[x for x in rows if x['method']=='fixed' and x['fixed_low']=='1']
ax.scatter([float(x['time_s']) for x in weak],[float(x['power_on_mW']) for x in weak],s=22,color='#c55b31',label='固定光轴功率最低的 10 帧',zorder=4)
ax.set(xlabel='信道时间 (s)',ylabel='OOK “1” 电平的孔径功率 (mW)',title='100 m 链路 · 10 mm 接收半径 · 98 个共同有效帧')
ax.grid(axis='y',alpha=.22)
ax.legend(loc='best',fontsize=9,ncol=2)
fig.savefig(here/'固定与跟踪孔径功率.png',dpi=180)
print('16 grouped summaries verified')
