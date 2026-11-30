import io
from docx import Document
p = r'C:\Users\qq226\Desktop\基金\水下激光通信仿真组会报告_20261129.docx'
doc = Document(p)
lines = []
lines.append('PARAGRAPHS: %d' % len([x for x in doc.paragraphs if x.text.strip()]))
for x in doc.paragraphs:
    t = x.text.strip()
    if t:
        lines.append(t)
lines.append('---TABLES---')
for i, tb in enumerate(doc.tables):
    lines.append('[table %d] rows=%d cols=%d' % (i, len(tb.rows), len(tb.columns)))
    for r in tb.rows[:8]:
        lines.append(' | '.join(c.text.strip() for c in r.cells))
io.open(r'E:\UWLD\研究\项目总体复核_20261130_105513\04_E盘外与外部实验\docx_extract.txt','w',encoding='utf-8').write('\n'.join(lines))
print('WROTE', len(lines))
