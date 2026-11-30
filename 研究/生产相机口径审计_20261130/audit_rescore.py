"""生产相机口径审计 · 指标重算（只读已有输出，不跑新仿真，不改任何历史文件）。

生产代码以“弹道 + 固定静态光晕”的全窗质心作定位真值。本脚本：
1. 核对 audit_truth_shift.m 重建的生产真值 cj 与各研究归档的逐帧真值一致；
2. 以同一帧的弹道质心 cb 作替代真值，按各研究原脚本的指标定义重算指向 RMS、恢复时间与超差计数；
3. UWLD-Sim 盲测：从 6F 源归档重建每帧弹道质心，按盲测的误差定义重算统计。
判据（审计方案第 1 步）：替代真值使指标相对变化超过 5%，或使计数/时间改变，即标为“敏感”。
"""
import csv
import json
import math
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
R = HERE.parent
P = R.parent
OUT = HERE / "结果"
NATIVE_PITCH = 0.024 / 288
TOL = 5 * 2 * NATIVE_PITCH          # reacquire_tolerance_camera_px × 相机像元（原生 2×2 合并）= 0.8333 mm
DWELL = 3
FRAME_MS = 40
THRESH = 0.05                       # 相对变化 5%


def read(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def num(s):
    return math.nan if s in ("", None, "NaN") else float(s)


def flag(r, key):
    return r[key] in ("1", "true", "True")


def load_delta():
    D = {}
    for r in read(OUT / "逐帧真值偏移.csv"):
        D[(r["source"], int(r["seed"]), r["scenario"], int(r["frame0"]))] = (
            num(r["cb_x_m"]), num(r["cb_y_m"]), num(r["cj_x_m"]), num(r["cj_y_m"]))
    return D


def attach(rows, D, source, seedcol, scen_map=None):
    """给研究逐帧行附上生产真值 _t（归档）与弹道质心 _b；返回归档真值与重建 cj 的最大差（m）。"""
    worst = 0.0
    for r in rows:
        sc = r.get("scenario", "natural")
        if scen_map:
            sc = scen_map[sc]
        cbx, cby, cjx, cjy = D[(source, int(r[seedcol]), sc, int(r["frame0"]))]
        tx, ty = num(r["truth_x_m"]), num(r["truth_y_m"])
        r["_t"], r["_b"] = (tx, ty), (cbx, cby)
        if math.isfinite(tx):
            worst = max(worst, abs(tx - cjx), abs(ty - cjy))
        else:
            assert not math.isfinite(cjx), (source, r[seedcol], sc, r["frame0"])
    return worst


def err(r, prefix, which):
    t = r["_t"] if which == "t" else r["_b"]
    return math.hypot(num(r[prefix + "_x_m"]) - t[0], num(r[prefix + "_y_m"]) - t[1])


def delta(r):
    return math.hypot(r["_t"][0] - r["_b"][0], r["_t"][1] - r["_b"][1])


def rms(v):
    v = list(v)
    return math.sqrt(sum(x * x for x in v) / len(v)) if v else math.nan


def pooled(per_seed):
    """与原脚本一致：各种子 RMS 的平方均值再开方。"""
    return math.sqrt(sum(x * x for x in per_seed) / len(per_seed))


def latency(good):
    """首次连续 DWELL 帧满足条件的起点（零起点帧数）；无则 NaN。与原脚本 conv(...)==dwell 一致。"""
    for i in range(len(good) - DWELL + 1):
        if all(good[i:i + DWELL]):
            return i
    return math.nan


RESULTS = []
REPRO = []


def add(study, metric, unit, published, prod, ball, bound=None, note=""):
    if unit in ("mm", "µm", "px", "%") and math.isfinite(prod) and prod != 0:
        rel = (ball - prod) / prod
        sens = "敏感" if abs(rel) > THRESH else "稳健"
    else:
        rel = math.nan
        same_ = (prod == ball) or (isinstance(prod, float) and isinstance(ball, float) and math.isnan(prod) and math.isnan(ball))
        sens = "不变" if same_ else "改变"
    RESULTS.append(dict(study=study, metric=metric, unit=unit, published=published, production_truth=prod,
                        ballistic_truth=ball, relative_change=rel, delta_rms_over_metric=bound, verdict=sens, note=note))


def rows_by(rows, **kw):
    return [r for r in rows if all(r[k] == v for k, v in kw.items())]


def same(a, b):
    return (a == b) or (math.isnan(a) and math.isnan(b))


def pointing_block(S, rows, seedcol, seeds, scenarios, methods, ref, pub, names, lit_rule, label_frames):
    """按原脚本定义：各种子在评价帧上的指向 RMS，平方均值合并；先用归档真值复现逐种子值。"""
    for sc in scenarios:
        for m in methods:
            per = {"t": [], "b": []}
            dl = []
            for s in seeds:
                use = [r for r in rows if int(r[seedcol]) == s and r.get("scenario", "natural") == sc and lit_rule(r)]
                for w in per:
                    per[w].append(rms(err(r, m, w) for r in use))
                dl += [delta(r) for r in use]
                if ref is not None:
                    key = (s, sc, m)
                    assert abs(per["t"][-1] - ref[key]) < 1e-12, (S, key, per["t"][-1], ref[key])
            prod, ball = 1e3 * pooled(per["t"]), 1e3 * pooled(per["b"])
            add(S, f"{label_frames[sc]}指向 RMS·{names[m]}", "mm", pub.get((sc, m), ""), prod, ball,
                1e3 * rms(dl) / prod)


def study5(D):
    S = "#5 10m跟踪稳定性"
    src = R / "10m跟踪稳定性验证_20261127"
    rows = read(src / "逐帧光心指令与功率.csv")
    REPRO.append(dict(study=S, file="逐帧光心指令与功率.csv", frames=len(rows),
                      max_truth_diff_m=attach(rows, D, "case_10m", "seed")))
    seeds = sorted({int(r["seed"]) for r in rows})
    ref = {(int(r["seed"]), "natural", r["method"]): num(r["pointing_rms_all_m"])
           for r in read(src / "逐种子有效率与低功率.csv") if num(r["radius_mm"]) == 3}
    pub = {("natural", "guarded"): 0.338, ("natural", "fixed"): 1.075, ("natural", "previous"): 3.797,
           ("natural", "velocity"): 8.428}
    names = {"guarded": "滤波保护", "fixed": "固定光轴", "previous": "沿用上一帧", "velocity": "匀速预测"}
    pointing_block(S, rows, "seed", seeds, ["natural"], list(names), ref, pub, names,
                   lambda r: flag(r, "eligible"), {"natural": "自然序列 294 帧"})
    # 相机估计本身对真值的误差（报告未引用；有估计的启动后帧）
    use = [r for r in rows if flag(r, "eligible") and math.isfinite(num(r["camera_x_m"]))]
    prod, ball = 1e3 * rms(err(r, "camera", "t") for r in use), 1e3 * rms(err(r, "camera", "b") for r in use)
    add(S, f"相机估计误差 RMS（{len(use)} 帧，报告未引用）", "mm", "", prod, ball, 1e3 * rms(delta(r) for r in use) / prod)


def study1(D):
    S = "#1 10m新种子与失光重捕"
    src = R / "10m新种子与失光重捕_20261128"
    rows = read(src / "逐帧光心指令与功率.csv")
    REPRO.append(dict(study=S, file="逐帧光心指令与功率.csv", frames=len(rows),
                      max_truth_diff_m=attach(rows, D, src.name, "wave_seed")))
    seeds = sorted({int(r["wave_seed"]) for r in rows})
    ref = {(int(r["wave_seed"]), r["scenario"], r["method"]): num(r["lit_pointing_rms_m"])
           for r in read(src / "跟踪逐种子.csv") if num(r["radius_mm"]) == 3}
    names = {"fixed": "固定光轴", "previous": "沿用上一帧", "velocity": "匀速预测", "filtered_guarded": "滤波保护"}
    pub = {("natural", "fixed"): 1.11, ("natural", "filtered_guarded"): 0.42}
    pointing_block(S, rows, "wave_seed", seeds, ["natural", "stress"], list(names), ref, pub, names,
                   lambda r: flag(r, "eligible") and not flag(r, "dark"),
                   {"natural": "自然序列亮帧", "stress": "失光压力亮帧"})
    ev = read(src / "失光重捕事件.csv")
    pub_geo = {646120: 480, 646121: 80, 646122: 120}
    for s in seeds:
        st = sorted([r for r in rows if int(r["wave_seed"]) == s and r["scenario"] == "stress"], key=lambda r: int(r["frame0"]))
        for e, (ret, stop) in enumerate(((26, 42), (51, 79)), start=1):
            tail = [r for r in st if ret <= int(r["frame0"]) <= stop]
            for m in names:
                lag = {w: latency([err(r, m, w) <= TOL for r in tail]) for w in ("t", "b")}
                refr = [r for r in ev if int(r["wave_seed"]) == s and int(r["event"]) == e and r["method"] == m][0]
                assert same(lag["t"], num(refr["geometry_recovery_frames"])), (S, s, e, m)
                p = pub_geo[s] if (e == 2 and m == "filtered_guarded") else ""
                add(S, f"种子 {s} {'短' if e == 1 else '长'}失光几何恢复·{names[m]}", "ms", p,
                    lag["t"] * FRAME_MS, lag["b"] * FRAME_MS)


def run_lengths(bad):
    out, n = [], 0
    for b in bad:
        if b:
            n += 1
        elif n:
            out.append(n)
            n = 0
    if n:
        out.append(n)
    return out


def sustained(st, methods, which, r0=51):
    """#7 原脚本 sustained()：长失光回光后首次连续三帧位置恢复，随后在两方法共同的后续帧上计超差。"""
    f = [r for r in st if int(r["frame0"]) >= r0]
    first = [latency([err(r, m, which) <= TOL for r in f]) for m in methods]
    tail = f[int(max(first)) + DWELL:] if all(math.isfinite(x) for x in first) else []
    out = {}
    for m, lag in zip(methods, first):
        bad = [err(r, m, which) > TOL for r in tail]
        runs = run_lengths(bad)
        out[m] = dict(first=lag, n=len(tail), bad=sum(bad) if tail else math.nan,
                      runs3=sum(1 for L in runs if L >= 3) if tail else math.nan, longest=max([0] + runs))
    return out


def study7(D):
    S = "#7 10m重捕后持续跟踪"
    src = R / "10m重捕后持续跟踪_20261128"
    rows = read(src / "逐帧指令与接收功率.csv")
    REPRO.append(dict(study=S, file="逐帧指令与接收功率.csv", frames=len(rows),
                      max_truth_diff_m=attach(rows, D, src.name, "seed")))
    sec = read(src / "双光斑压力" / "逐帧指令与接收功率.csv")
    REPRO.append(dict(study=S, file="双光斑压力/逐帧指令与接收功率.csv", frames=len(sec),
                      max_truth_diff_m=attach(sec, D, src.name, "seed", {"stress": "secondary"})))
    methods = ["local16_command", "broad16_command"]
    names = {"local16_command": "原 16 像素", "broad16_command": "宽尺度定中心"}
    dev = sorted({int(r["seed"]) for r in rows if r["cohort"] == "development"})
    val = sorted({int(r["seed"]) for r in rows if r["cohort"] != "development"})
    ref = {(int(r["seed"]), r["scenario"], r["method"] + "_command"): num(r["pointing_rms_m"])
           for r in read(src / "接收逐种子.csv")}
    pub = {("natural", "local16_command"): 0.238, ("natural", "broad16_command"): 0.208,
           ("stress", "local16_command"): 0.518, ("stress", "broad16_command"): 0.509}
    pointing_block(S, rows, "seed", val, ["natural", "stress"], methods, ref, pub, names,
                   lambda r: flag(r, "eligible") and not flag(r, "dark"),
                   {"natural": "独立序列自然亮帧", "stress": "独立序列失光压力亮帧"})
    for label, data, seeds, refcsv, pubs in (
            ("原压力", rows, dev + val, src / "持续重捕统计.csv",
             {(646232, "local16_command"): "11/23，最长 11", (646232, "broad16_command"): "8/23，最长 5"}),
            ("双光斑压力", sec, sorted({int(r["seed"]) for r in sec}), src / "双光斑压力" / "持续重捕统计.csv", {})):
        refrows = read(refcsv)
        tot = {(w, m): [0, 0] for w in ("t", "b") for m in methods}
        for s in seeds:
            st = sorted([r for r in data if int(r["seed"]) == s and r.get("scenario") == "stress"],
                        key=lambda r: int(r["frame0"]))
            res = {w: sustained(st, methods, w) for w in ("t", "b")}
            for m in methods:
                rr = [r for r in refrows if int(r["seed"]) == s and r["method"] + "_command" == m][0]
                a = res["t"][m]
                assert same(a["first"], num(rr["initial_recovery_lag_frames"])) and a["n"] == int(rr["matched_post_recovery_frames"]) \
                    and same(float(a["bad"]), num(rr["post_geometry_above"])) and a["longest"] == int(rr["post_longest_excursion_frames"]), (S, label, s, m)
                b = res["b"][m]
                add(S, f"{label} 种子 {s} 首次位置恢复·{names[m]}", "ms", "", a["first"] * FRAME_MS, b["first"] * FRAME_MS)
                add(S, f"{label} 种子 {s} 恢复后超差帧/共同帧，最长连续·{names[m]}", "计数", pubs.get((s, m), ""),
                    f"{a['bad']}/{a['n']}，最长 {a['longest']}", f"{b['bad']}/{b['n']}，最长 {b['longest']}")
                if s in val or label == "双光斑压力":
                    for w, x in (("t", a), ("b", b)):
                        tot[(w, m)][0] += x["bad"] if x["n"] else 0
                        tot[(w, m)][1] += x["n"]
        for m in methods:
            p = {"双光斑压力": {"local16_command": "37/189", "broad16_command": "11/189"},
                 "原压力": {"local16_command": "0/189", "broad16_command": "0/189"}}[label][m]
            add(S, f"{label} 独立序列恢复后超差帧合计·{names[m]}", "计数", p,
                f"{tot[('t', m)][0]}/{tot[('t', m)][1]}", f"{tot[('b', m)][0]}/{tot[('b', m)][1]}")


def study8(D):
    S = "#8 10m重捕定位改进"
    src = R / "10m重捕定位改进_20261128"
    rows = read(src / "逐帧定位与功率.csv")
    REPRO.append(dict(study=S, file="逐帧定位与功率.csv", frames=len(rows),
                      max_truth_diff_m=attach(rows, D, src.name, "wave_seed")))
    methods = ["r8_command", "r16_command"]
    names = {"r8_command": "8 像素", "r16_command": "16 像素"}
    val = sorted({int(r["wave_seed"]) for r in rows if r["cohort"] != "development"})
    ref = {(int(r["wave_seed"]), r["scenario"], f"r{int(num(r['centroid_radius_px']))}_command"): num(r["pointing_rms_m"])
           for r in read(src / "接收逐种子.csv")}
    pub = {("natural", "r8_command"): 0.580, ("natural", "r16_command"): 0.378,
           ("stress", "r8_command"): 0.668, ("stress", "r16_command"): 0.547}
    pointing_block(S, rows, "wave_seed", val, ["natural", "stress"], methods, ref, pub, names,
                   lambda r: flag(r, "eligible") and not flag(r, "dark"),
                   {"natural": "独立序列自然亮帧", "stress": "独立序列失光压力亮帧"})
    ev = read(src / "重捕事件.csv")
    for s in val:
        st = sorted([r for r in rows if int(r["wave_seed"]) == s and r["scenario"] == "stress"], key=lambda r: int(r["frame0"]))
        for e, (ret, stop) in enumerate(((26, 42), (51, 79)), start=1):
            tail = [r for r in st if ret <= int(r["frame0"]) <= stop]
            for m in methods:
                lag = {w: latency([err(r, m, w) <= TOL for r in tail]) for w in ("t", "b")}
                rad = 8 if m == "r8_command" else 16
                refr = [r for r in ev if int(r["wave_seed"]) == s and int(r["event"]) == e
                        and int(num(r["centroid_radius_px"])) == rad][0]
                assert same(lag["t"], num(refr["geometry_recovery_frames"])), (S, s, e, m)
                p = 120 if e == 2 else (({"r8_command": 40, "r16_command": 0}[m]) if s == 646232 else 0)
                add(S, f"种子 {s} {'短' if e == 1 else '长'}失光几何恢复·{names[m]}", "ms", p,
                    lag["t"] * FRAME_MS, lag["b"] * FRAME_MS)
        tail = [r for r in st if 54 <= int(r["frame0"]) <= 79]
        for m in methods:
            c = {w: sum(err(r, m, w) > TOL for r in tail) for w in ("t", "b")}
            p = {"r8_command": "14/26", "r16_command": "11/26"}[m] if s == 646232 else ""
            add(S, f"种子 {s} 回光第 3 帧起超差帧·{names[m]}", "计数", p, f"{c['t']}/{len(tail)}", f"{c['b']}/{len(tail)}")


def study4(D):
    """#4 四个深衰落帧：纯延迟误差 = 当帧与上一帧真值之距（prepare_root_cause.m:30 truePrev）；
    指向误差只给 |Δ| 上界（CSV 无指令坐标）。"""
    S = "#4 10m译码根因"
    for r in read(R / "10m译码根因_20261128" / "四个深衰落帧.csv"):
        s, f = int(r["wave_seed"]), int(r["frame0"])
        f0 = f - 1
        a, b = D[("case_10m", s, "natural", f)], D[("case_10m", s, "natural", f0)]
        dj = 1e3 * math.hypot(a[2] - b[2], a[3] - b[3])
        db = 1e3 * math.hypot(a[0] - b[0], a[1] - b[1])
        assert abs(dj - num(r["pure_delay_error_mm"])) < 1e-9, (S, s, f, dj, r["pure_delay_error_mm"])
        dd = 1e3 * math.hypot(a[2] - a[0], a[3] - a[1])
        add(S, f"种子 {s} 第 {f} 帧纯延迟误差", "mm", num(r["pure_delay_error_mm"]), dj, db,
            note=f"该帧 |Δ| = {1e3 * dd:.0f} µm，指向误差 {num(r['pointing_error_mm']):.2f} mm、无噪估计误差 "
                 f"{num(r['noiseless_estimator_error_mm']):.3f} mm 的变化不超过 |Δ|")


SIX_F = Path(r"E:/UWOC/uwoc_joint_channel/stage6f_low_frequency_joint/results/joint_2lfm_r8j")
SIM = R / "UWLD-Sim光斑定位盲测_20261127_161346"


def bin2(a):
    return a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]


def centroid(a, x):
    """与 uwld_build_dataset 一致：[sum(clean,1)*x', sum(clean,2)'*x']/sum。行为 y、列为 x。"""
    m = a.sum()
    return float(a.sum(axis=0) @ x / m), float(a.sum(axis=1) @ x / m)


def prctile_local(v, p):
    """与盲测脚本 prctile_local 一致：r = p/100·(n−1)+1 处线性插值（即 numpy 默认 linear）。"""
    return float(np.percentile(np.asarray(v, float), p))


def study11():
    S = "#11 UWLD-Sim 盲测"
    bg = np.load(SIX_F / "共同散射背景.npz")
    smap = bg["a005_power_288_w"].mean(axis=0)               # 与 uwld_import_python 一致
    xn = (bg["edges_288_m"][:-1] + bg["edges_288_m"][1:]) / 2
    xc = (xn[0::2] + xn[1::2]) / 2
    pitch = float(np.mean(np.diff(xc)))
    labels = {(int(r["level"]), int(r["wave_seed"]), int(r["frame0"])): (num(r["truth_x_m"]), num(r["truth_y_m"]))
              for r in read(P / "数据集" / "UWLD-Sim-v0.1" / "labels.csv")}
    cb, worst, dl, share = {}, 0.0, {}, []
    for L in (0, 3, 6):
        for s in range(638000, 638005):
            J = np.load(SIX_F / f"L{L}" / f"seed{s}.npz")["joint_288_w"]
            for f in range(J.shape[0]):
                ball = np.maximum(J[f] - smap, 0)
                tj = centroid(bin2(ball + smap), xc)
                tb = centroid(bin2(ball), xc)
                lt = labels[(L, s, f)]
                worst = max(worst, abs(tj[0] - lt[0]), abs(tj[1] - lt[1]))
                cb[(L, s, f)] = tb
                dl.setdefault((L, s), []).append(math.hypot(lt[0] - tb[0], lt[1] - tb[1]))
                share.append(smap.sum() / ball.sum())
    REPRO.append(dict(study=S, file="数据集 labels.csv", frames=len(labels), max_truth_diff_m=worst))
    for (L, s), v in sorted(dl.items()):
        DSIM.append(dict(level=L, wave_seed=s, frames=len(v), delta_rms_um=1e6 * rms(v), delta_max_um=1e6 * max(v),
                         delta_rms_px=rms(v) / pitch))
    print(f"UWLD-Sim halo share mean {np.mean(share):.4f}")
    sc = read(SIM / "test_scores.csv")
    summ = read(SIM / "test_summary.csv")
    x1, y1 = xc[0], xc[-1]
    for r in sc:
        assert abs((num(r["truth_x_m"]) - x1) / pitch - num(r["truth_col0"])) < 1e-9
        bx, by = cb[(int(r["level"]), int(r["wave_seed"]), int(r["frame0"]))]
        r["_et"] = num(r["error_px"])
        r["_eb"] = math.hypot(num(r["pred_col0"]) - (bx - x1) / pitch, num(r["pred_row0"]) - (y1 - by) / pitch)
    test_delta = [d for (L, s), v in dl.items() if s == 638004 for d in v]
    bound_px = rms(test_delta) / pitch
    for grp in ("all", "high", "medium", "low"):
        for m in ("M0", "M1", "M2", "M3"):
            sel = [r for r in sc if r["method_id"] == m and r["valid"] == "1" and (grp == "all" or r["dose"] == grp)]
            ref = [r for r in summ if r["method_id"] == m and
                   ((grp == "all" and r["group_type"] == "all") or (r["group_type"] == "dose" and r["group_label"] == f"dose={grp}"))][0]
            st = {}
            for w in ("_et", "_eb"):
                e = np.array([r[w] for r in sel])
                st[w] = dict(le1=100 * np.mean(e <= 1), le2=100 * np.mean(e <= 2), median=float(np.median(e)),
                             rmse=float(np.sqrt(np.mean(e ** 2))), p95=prctile_local(e, 95), max=float(e.max()))
            t = st["_et"]
            assert abs(t["median"] - num(ref["median_error_valid_px"])) < 1e-9 and abs(t["rmse"] - num(ref["rmse_valid_px"])) < 1e-9 \
                and abs(t["le1"] / 100 - num(ref["success_le_1px_rate"])) < 1e-12 \
                and abs(t["p95"] - num(ref["p95_error_valid_px"])) < 1e-9, (S, grp, m)
            g = "全部" if grp == "all" else grp
            for key, unit, label in (("le1", "%", "≤1 px 比例"), ("median", "px", "中位误差"), ("rmse", "px", "RMSE"),
                                     ("p95", "px", "P95"), ("max", "px", "最大误差")):
                pub = num(ref[{"le1": "success_le_1px_rate", "median": "median_error_valid_px", "rmse": "rmse_valid_px",
                               "p95": "p95_error_valid_px", "max": "max_error_valid_px"}[key]])
                if key == "le1":
                    pub *= 100
                add(S, f"{g}·{m} {label}", unit, pub, t[key], st["_eb"][key],
                    bound_px / t[key] if unit == "px" else None)


DSIM = []


def write(name, rows):
    fields = list(dict.fromkeys(k for r in rows for k in r))
    with (OUT / name).open("w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=fields, restval="")
        w.writeheader()
        w.writerows(rows)


def main():
    D = load_delta()
    study5(D)
    study4(D)
    study1(D)
    study7(D)
    study8(D)
    study11()
    write("指标重算对照.csv", RESULTS)
    write("真值复现核对.csv", REPRO)
    write("UWLD-Sim真值偏移.csv", DSIM)
    for r in REPRO:
        print("REPRO", r)
    for r in RESULTS:
        print("RES", r["study"], "|", r["metric"], "|", r["published"], "|", r["production_truth"], "->", r["ballistic_truth"],
              "|", "" if not isinstance(r["relative_change"], float) or math.isnan(r["relative_change"]) else f"{100*r['relative_change']:+.1f}%",
              "|", r["verdict"])


if __name__ == "__main__":
    main()
