
import os, json, sys
base = r'E:/UWLD/研究'
dirs = ['动态散射阶段一二_20261129','动态散射阶段三_20261129','动态散射阶段三预算补充_20261129',
        '动态散射阶段四短序列_20261129','动态散射估计器与应用验收_20261129','阶段四配对功率矩独立验收_20261130']
inv = {}
big = []
allrows = []
for d in dirs:
    root = os.path.join(base, d)
    rec = []
    for dp, dns, fns in os.walk(root):
        dns.sort()
        for fn in sorted(fns):
            p = os.path.join(dp, fn)
            try: sz = os.path.getsize(p)
            except OSError: continue
            rel = os.path.relpath(p, root).replace('\\','/')
            rec.append([rel, sz])
            allrows.append((d, rel, sz))
            if sz >= 200*1024*1024: big.append((d, rel, sz))
    inv[d] = rec
json.dump(inv, open(r'E:/UWLD/研究/项目总体复核_20261130_105513/03_研究目录_动态散射/work/inventory.json','w',encoding='utf8'), ensure_ascii=False)
print('total files', sum(len(v) for v in inv.values()))
for d in dirs:
    tot = sum(r[1] for r in inv[d])
    print(f'{d}: files={len(inv[d])} bytes={tot} MB={tot/1048576:.1f}')
print('--- files >= 50MB ---')
for d, rel, sz in sorted(allrows, key=lambda x:-x[2])[:25]:
    print(f'{sz/1048576:9.1f} MB  {d}/{rel}')
print('--- >=200MB count:', len(big))
