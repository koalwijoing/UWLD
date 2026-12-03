"""Compare visible on-screen text per page between two gui_tour inventories (before/after).

Counts characters of visible labels, buttons, check boxes, text areas, selected drop-down items,
panel and axes titles and table headers (tooltips excluded). "Long texts" are labels or text areas
of at least 25 characters, i.e. explanatory sentences rather than names or numbers.
"""
import csv
import sys
from collections import defaultdict
from pathlib import Path


def load(folder):
    rows = list(csv.DictReader(open(Path(folder) / "text_inventory.tsv", encoding="utf-8"), delimiter="\t"))
    per = defaultdict(lambda: [0, 0])   # visible chars, long texts
    longest = []
    for r in rows:
        if r["kind"] != "visible" or r["shot"] == "00_chrome":
            continue
        n = int(r["chars"])
        shot = r["shot"].split("_", 1)[1]
        per[shot][0] += n
        if n >= 25 and r["type"].endswith(("Label", "TextArea")):
            per[shot][1] += 1
            longest.append((n, shot, r["text"]))
    return per, sorted(longest, reverse=True)


before, lb = load(sys.argv[1])
after, la = load(sys.argv[2])
print(f"{'page':40s} {'chars before':>12s} {'after':>7s} {'long texts before':>18s} {'after':>6s}")
groups = defaultdict(lambda: [0, 0, 0, 0])
for shot in sorted(set(before) | set(after)):
    b = before.get(shot, [0, 0]); a = after.get(shot, [0, 0])
    for g in (shot.split("_", 1)[0], "TOTAL"):
        groups[g][0] += b[0]; groups[g][1] += a[0]; groups[g][2] += b[1]; groups[g][3] += a[1]
    print(f"{shot:40s} {b[0]:12d} {a[0]:7d} {b[1]:18d} {a[1]:6d}")
for g, (cb, ca, lb_, la_) in groups.items():
    print(f"{'SUM ' + g:40s} {cb:12d} {ca:7d} {lb_:18d} {la_:6d}   chars {100 * (ca - cb) / cb:+.0f}%")
if len(sys.argv) > 3:
    print("--- longest labels/text areas,", sys.argv[3])
    for n, shot, text in (la if sys.argv[3] == "after" else lb)[:30]:
        print(n, shot, text[:150])
