"""Read-only MAT aggregation for checkpointed optical transport runs."""
import argparse
import csv
import json
from pathlib import Path
import numpy as np
from scipy.io import loadmat, savemat


ROOT = Path(__file__).resolve().parent
RESEARCH = ROOT.parent
REGIONS = ("window", "R3mm", "R055mm", "center", "middle", "outer")
THRESHOLDS = (3e-3, 8e-3, 12e-3)


def csv_write(name, rows):
    if not rows:
        return
    target = ROOT / name
    tmp = target.with_suffix(target.suffix + ".part")
    with tmp.open("w", encoding="utf-8-sig", newline="") as f:
        out = csv.DictWriter(f, list(rows[0]))
        out.writeheader()
        out.writerows(rows)
    tmp.replace(target)


def load_run(path):
    d = loadmat(path, simplify_cells=True)
    result = d.get("result", d.get("r"))
    batch = d["batch"]
    return result, batch


def old_audit():
    root = RESEARCH / "动态散射阶段三_20261129"
    rows = []
    for cohort, pattern in [
        ("angle", "光晕专项/*32_*.mat"),
        ("angle", "光晕专项/iid8_*.mat"),
        ("depth", "光晕专项/depth*.mat"),
        ("medium", "剖面与覆盖/wave*.mat"),
    ]:
        for fn in sorted(root.glob(pattern)):
            d = loadmat(fn, simplify_cells=True)
            if cohort == "medium":
                t = d["trace"]
                n = t["rows"]["score_w"].shape[0]
                seed, name, k = t["mc_seed"], t["case_name"], 8
                wave, time_s, depth = t["config"]["wave_seed"], t["time_s"], .15
            else:
                n = d["r"]["score_w"].shape[0]
                seed = d["seed"]
                if cohort == "angle":
                    name, k, depth = d["design"], d["K"][d["d"]-1], .15
                    wave = d["config"]["wave_seed"]
                else:
                    k, depth = 8, float(d["depths"][d["j"]-1])
                    name, wave = f"depth{round(100*depth)}", d["p"]["wave_seed"]
                time_s = 0
            assert n == 8192
            rows.append(dict(file=fn.name, cohort=cohort, design=name, wave_seed=wave,
                             snapshot_s=time_s, mc_seed=seed, parent_count=n, K=k, terminal_depth_m=depth))
    assert len(rows) == 63
    csv_write("历史阶段三实际预算核对.csv", rows)
    print(f"PASS {len(rows)} old raw MAT verified: every run had 8192 parents")
    for design, whole, center in [("depth60_K8", 98.3455345254525, 64.2834332481876),
                                 ("depth15_product32", 99.531184425529, 38.9023423195653)]:
        ratio = np.sqrt(8192/768000)
        print(design, "768000 x3 extrapolation, whole/center:", whole*ratio, center*ratio)


def rebin(maps, n):
    s = maps.shape[-1]
    assert s % n == 0
    group = s // n
    combined = maps.reshape(len(maps), n, group, n, group).sum(axis=(2, 4))
    np.testing.assert_allclose(maps.sum(axis=(1, 2)), combined.sum(axis=(1, 2)), rtol=1e-13)
    return combined


def pixel_masks(n):
    x = (np.arange(n)-n/2+.5)*.024/n
    abs_xy = np.maximum(np.abs(x)[:, None], np.abs(x)[None, :])
    return (np.ones((n, n), bool), abs_xy <= .003,
            (abs_xy > .003) & (abs_xy <= .008), abs_xy > .008)


def map_summary(name, n_parent, maps):
    rows = []
    for n in [288, 144, 96]:
        native = rebin(maps, n)
        mean = native.mean(axis=0)
        se = native.std(axis=0, ddof=1) / np.sqrt(len(native))
        for area, mask in zip(("whole", "center", "middle", "outer"), pixel_masks(n)):
            norm = np.linalg.norm(mean[mask])
            l2 = np.linalg.norm(se[mask]) / norm if norm else np.nan
            rows.append(dict(design=name, n_per_family=n_parent, grid=n, region=area,
                             l2_rse_pct=100*l2, power_w=float(mean[mask].sum())))
    return rows


def power_row(name, family, n_parent, region, scores, family_means, cpu):
    count = len(scores)
    mean = scores.mean()
    se = scores.std(ddof=1) / np.sqrt(count)
    order = np.sort(scores)[::-1]
    positive = order[order > 0]
    total = scores.sum()
    square = np.square(scores).sum()
    seed_se = family_means.std(ddof=1)/np.sqrt(len(family_means)) if len(family_means) > 1 else np.nan
    t_value = 4.30265273 if len(family_means) == 3 else np.nan
    return dict(design=name, family=family, n_per_family=n_parent, region=region, mean_w=mean,
                mc_se_w=se, mc_rse_pct=100*se/mean if mean else np.nan,
                ess=total**2/square if square else 0, contributing_parents=len(positive),
                max_parent_share=order[0]/total if total else np.nan,
                top_one_pct_share=order[:int(np.ceil(.01*count))].sum()/total if total else np.nan,
                positive_median_w=np.median(positive) if len(positive) else np.nan,
                positive_p99_w=np.quantile(positive, .99) if len(positive) else np.nan,
                mc_lo95_w=max(0, mean-1.96*se) if mean else np.nan,
                mc_hi95_w=mean+1.96*se if mean else np.nan,
                seed_se_w=seed_se, seed_t_lo95_w=max(0, mean-t_value*seed_se) if len(family_means)==3 else np.nan,
                seed_t_hi95_w=mean+t_value*seed_se, seed_min_w=float(np.min(family_means)),
                seed_max_w=float(np.max(family_means)), cpu_s=cpu)


def top_details(name, batch, result, values):
    ans = []
    for j, region in enumerate(REGIONS):
        count = min(50, np.count_nonzero(values[:, j]))
        if not count:
            continue
        cand = np.argsort(values[:, j])[-count:]
        for parent in cand:
            row = result["strongest_conditional"][parent, j, :]
            largest_w, p, q, arc, x, y, z, event = row
            has_conditional = largest_w > 0
            az = result["last_collision_m"][parent]
            ans.append(dict(design=name, family=batch["family"], chunk_seed=batch["seed"],
                            parent_index_1based=parent+1, region=region, power_scale_w=values[parent, j],
                            analog_power_scale_w=float(result["analog_score_w"][parent, j])*batch["N"],
                            conditional_power_scale_w=float(result["conditional_score_w"][parent, j])*batch["N"],
                            first_flight_m=result["first_flight_m"][parent],
                            first_flight_stratum=result["first_stratum"][parent],
                            first_flight_likelihood_ratio=result["launch_weight"][parent],
                            trajectory_order=result["order"][parent],
                            last_analog_x_m=az[0], last_analog_y_m=az[1], last_analog_z_m=az[2],
                            largest_candidate_power_scale_w=largest_w*batch["N"],
                            candidate_collision_order=int(event) if has_conditional else "",
                            candidate_collision_x_m=x if has_conditional else "",
                            candidate_collision_y_m=y if has_conditional else "",
                            candidate_collision_z_m=z if has_conditional else "",
                            candidate_actual_path_m=arc if has_conditional else "",
                            candidate_p_per_sr=p if has_conditional else "",
                            candidate_q_per_sr=q if has_conditional else "",
                            candidate_p_over_q=p/q if has_conditional else ""))
    return ans


def scan_groups(max_budget):
    plan = json.loads((ROOT/"预算协议.json").read_text(encoding="utf-8"))
    budgets = [n for n in plan["packets_per_family"] if n <= max_budget]
    families = plan["seed_families"]
    groups = {}
    top = []
    for family in families:
        prefix = ROOT/"原始分批"
        files = sorted(prefix.glob(f"family{family}_block*.mat"))
        for target in [x for x in budgets if x == max_budget]:
            assert len(files)>0, f"missing family {family}"
        map_power = np.zeros((288, 288))
        map_cond = map_power.copy()
        values = []
        done = 0
        cpu = 0.0
        for file in files:
            if done >= max_budget:
                break
            r, b = load_run(file)
            n = b["N"]
            assert b["family"] == family and b["start"] == done and b["end"] == done+n
            assert abs(r["closure_rel"]) < 1e-10
            sc = r["score_w"]*n
            np.testing.assert_allclose(r["map_w"].sum(), r["score_w"][:, 0].sum(), rtol=1e-11)
            np.testing.assert_allclose(r["score_w"][:, 3:].sum(axis=1), r["score_w"][:, 0], atol=1e-20)
            values.append(sc)
            map_power += r["map_w"]*n
            map_cond += r["conditional_map_w"]*n
            cpu += b["CPU_s"]
            done += n
            top.extend(top_details("legacy", b, r, sc))
            if done in budgets:
                groups.setdefault(("legacy", done), {})[family] = (np.vstack(values), map_power.copy()/done,
                                                                    map_cond.copy()/done, cpu)
        assert done == max_budget, f"incomplete {family} at {done}"
    for design in ("region60", "region_all"):
        region_files = list((ROOT/"权重与分区").glob(design+"_*.mat"))
        if not region_files:
            continue
        if len(region_files) != 6:
            print("Region pilot still running:", design)
            continue
        for family in families:
            a = []
            maps = []
            conds = []
            total_cpu = 0
            for file in sorted((ROOT/"权重与分区").glob(f"{design}_{family}_block*.mat")):
                r, b = load_run(file)
                np.testing.assert_allclose(r["map_w"].sum(), r["score_w"][:, 0].sum(), rtol=1e-11)
                assert abs(r["closure_rel"]) < 1e-10
                sc = r["score_w"]*b["N"]
                a.append(sc)
                maps.append(r["map_w"])
                conds.append(r["conditional_map_w"])
                top.extend(top_details(design, b, r, sc))
                total_cpu += b["CPU_s"]
            groups.setdefault((design, 32768), {})[family] = (np.vstack(a), np.mean(maps, axis=0),
                                                                np.mean(conds, axis=0), total_cpu)
    return groups, top


def summarize(groups, top, max_budget):
    map_rows, region_power, histogram = [], [], []
    archive = {}
    for (design, n), group in groups.items():
        assert len(group)==3
        maps = np.stack([a[1] for a in group.values()])
        cond = np.stack([a[2] for a in group.values()])
        power = np.vstack([a[0] for a in group.values()])
        base_rows = map_summary(design, n, maps)
        cond_var = cond.var(axis=0, ddof=1).sum()
        analog_var = (maps-cond).var(axis=0, ddof=1).sum()
        full_var = maps.var(axis=0, ddof=1).sum()
        cpu = sum(a[3] for a in group.values())
        for row in base_rows:
            row["cpu_s"] = cpu
            row["analog_var_share_whole288"] = float(analog_var/full_var)
            row["conditional_var_share_whole288"] = float(cond_var/full_var)
            row["conditional_power_share_whole288"] = float(cond.sum()/maps.sum())
        map_rows.extend(base_rows)
        for i, region in enumerate(REGIONS):
            family_means = np.array([a[0][:, i].mean() for a in group.values()])
            region_power.append(power_row(design, -1, n, region, power[:, i], family_means, cpu))
            for fam, a in group.items():
                region_power.append(power_row(design, fam, n, region, a[0][:, i], np.array([a[0][:, i].mean()]), a[3]))
            if n == max_budget or design != "legacy":
                values = power[:, i]
                edges = np.r_[0, np.logspace(-13, -1, 60), np.inf]
                counts, _ = np.histogram(values[values > 0], bins=edges)
                masses, _ = np.histogram(values[values > 0], bins=edges, weights=values[values > 0])
                histogram.append(dict(design=design,n_per_family=n,region=region, bin_lo_w=0., bin_hi_w=0.,
                                      count=int(np.count_nonzero(values==0)), contribution_share=0.0))
                for j in range(len(counts)):
                    histogram.append(dict(design=design,n_per_family=n,region=region, bin_lo_w=edges[j],
                                          bin_hi_w=edges[j+1],count=counts[j],contribution_share=masses[j]/values.sum()))
        for num in [288,144,96]:
            nm = rebin(maps,num)
            nc = rebin(cond,num)
            tag = f"{design}_{n}_g{num}"
            archive[tag] = nm
            archive[tag+"_conditional"] = nc
            archive[tag+"_mean"] = nm.mean(0)
            archive[tag+"_se"] = nm.std(axis=0,ddof=1)/np.sqrt(3)
    ranks = []
    for name in sorted(set(x["design"] for x in top)):
        for region in REGIONS:
            d = [x for x in top if x["design"]==name and x["region"]==region]
            for rank,x in enumerate(sorted(d,key=lambda row:row["power_scale_w"],reverse=True)[:50],1):
                ranks.append(dict(rank=rank,**x))
    csv_write("权重与分区/预算区域功率.csv",region_power)
    csv_write("权重与分区/预算光晕精度.csv",map_rows)
    csv_write("权重与分区/最高权重父历史.csv",ranks)
    csv_write("权重与分区/权重概率直方图.csv",histogram)
    savemat(ROOT/"权重与分区"/"各预算原始种子图和标准误.mat",archive,do_compression=True)
    print("Budget results written:", sorted(groups))
    return map_rows


def budget_scenarios(rows):
    estimates = []
    for grid, zone in [(288, "whole"), (144, "whole"), (288, "center"), (288, "outer")]:
        same=sorted((r for r in rows if r["design"]=="legacy" and r["grid"]==grid and r["region"]==zone),
                    key=lambda r:r["n_per_family"])
        if len(same)<2:
            continue
        a,b=same[-2:]
        alpha=np.log(a["l2_rse_pct"]/b["l2_rse_pct"])/np.log(b["n_per_family"]/a["n_per_family"])
        ideal=b["n_per_family"]*max(1,(b["l2_rse_pct"]/10)**2)
        estimates.append(dict(grid=grid,region=zone,observed_n_per_family=b["n_per_family"],
                              observed_l2_rse_pct=b["l2_rse_pct"],last_two_empirical_exponent=alpha,
                              ideal_sqrt_n_per_family_10pct=int(np.ceil(ideal)),
                              ideal_sqrt_total_3seed_10pct=int(np.ceil(3*ideal)),
                              ideal_sqrt_aggregate_cpu_h=b["cpu_s"]*ideal/b["n_per_family"]/3600))
    csv_write("权重与分区/10pct预算外推_仅理想平方根情景.csv",estimates)


def plot(rows):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    plt.rcParams.update({"font.sans-serif": ["Microsoft YaHei", "SimHei"], "axes.unicode_minus": False})
    fig,axes=plt.subplots(1,2,figsize=(11.5,4.8),layout="constrained")
    for n,reg,label in [(288,"whole","288×288 全图"),(144,"whole","144×144 全图"),
                        (288,"center","中心方区"),(288,"outer","外围方环")]:
        data=sorted((r for r in rows if r["design"]=="legacy" and r["grid"]==n and r["region"]==reg),
                    key=lambda r:r["n_per_family"])
        axes[0].loglog([r["n_per_family"] for r in data],[r["l2_rse_pct"] for r in data],marker="o",label=label)
    axes[0].axhline(10,color=".45",linestyle="--")
    axes[0].set(xlabel="每种子父包数",ylabel="相对 L2 标准误（%）",title="冻结估计器 · 三种子预算对照")
    from matplotlib.ticker import NullFormatter, NullLocator
    ticks=[32768,128000,256000,768000]
    axes[0].set_xticks(ticks,labels=[f"{v:,}" for v in ticks])
    axes[0].xaxis.set_minor_locator(NullLocator())
    axes[0].xaxis.set_minor_formatter(NullFormatter())
    axes[0].legend()
    schemes=("legacy","region60","region_all")
    labels=("原估计器","分区方向 · 末端 0.60 m","分区方向 · 全程")
    width=.23
    for j,(d,label) in enumerate(zip(schemes,labels)):
        r=[x for x in rows if x["design"]==d and x["grid"]==288 and x["n_per_family"]==32768]
        if not r:
            continue
        vals=[next(x["l2_rse_pct"] for x in r if x["region"]==a) for a in ["whole","center","middle","outer"]]
        axes[1].bar(np.arange(4)+(j-1)*width,vals,width,label=label)
    axes[1].set(xticks=np.arange(4),xticklabels=["全图","中心","中间","外围"],ylabel="相对 L2 标准误（%）",title="固定 32,768 父包／种子的分区对照")
    axes[1].axhline(10,color=".45",linestyle="--")
    axes[1].legend(loc="upper center",bbox_to_anchor=(.5,-.15),ncol=2)
    for a in axes: a.grid(alpha=.2)
    fig.savefig(ROOT/"权重与分区"/"采样预算与分区效果.png",dpi=160)


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--budget",type=int,default=768000)
    parser.add_argument("--audit-only",action="store_true")
    args=parser.parse_args()
    old_audit()
    if not args.audit_only:
        groups, top=scan_groups(args.budget)
        rows=summarize(groups,top,args.budget)
        budget_scenarios(rows)
        plot(rows)

