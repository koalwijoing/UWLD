"""Assess seeded dynamic CIR snapshots and keep full-path weights absolute."""
import csv
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from scipy.io import loadmat, savemat
from scipy.stats import t

ROOT = Path(__file__).resolve().parent
RAW = ROOT / "原始"
OUT = ROOT / "结果"
CONFIG = json.loads((ROOT / "冻结协议.json").read_text(encoding="utf-8"))
EDGES = np.r_[-np.inf, CONFIG["delay_ps_edges"], np.inf]
NAMES = ["全窗口", "R3mm", "R055mm"]
ORDERS = ["弹道", "1", "2", "3", "4+"]
C = 299_792_458.


def load(name):
    return loadmat(RAW / name, simplify_cells=True)


def write(name, rows):
    assert rows
    with (OUT / name).open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, list(rows[0]))
        w.writeheader()
        w.writerows(rows)


def coarse(m):
    return m.reshape(144,2,144,2).sum((1,3))


def hist_for(ev, p, ball):
    e = np.atleast_2d(ev)
    assert len(e)>0 and e.shape[1]==23
    n, distance, tx_power = p["water_index"], p["distance_m"], p["input_w"]
    physical_path = e[:,15]
    excess_uniform = n*(physical_path-distance)/C
    optical_path = n*physical_path+e[:,16]
    delay = excess_uniform+e[:,16]/C
    taps = np.zeros((3,len(ORDERS),len(EDGES)-1))
    taps[:,0,np.searchsorted(EDGES,0,side="right")-1] = ball/tx_power
    for region in range(3):
        mask = e[:,18+region]>0
        for order in range(1,5):
            use = mask & (np.minimum(e[:,1],4)==order)
            taps[region,order] = np.histogram(delay[use]*1e12,EDGES,weights=e[use,17]/tx_power)[0]
    return taps, delay, excess_uniform, optical_path


def metrics(sets, snap, seed, frame, design):
    g = len(sets)
    p = snap["p"]
    ball = snap["ball_w"]
    maps = np.stack([coarse(q["map_w"]) for q in sets])
    axis = snap["x_m"].reshape(144,2).mean(1)
    core = np.maximum(abs(axis[:,None]),abs(axis[None,:]))<=.003
    m = maps.mean(0)
    se = maps.std(0,ddof=1)/np.sqrt(g)
    ss = np.stack([q["score_w"] for q in sets])
    powers = ss.sum(1)
    rng_check = max(abs(q["closure_rel"]) for q in sets)
    result = dict(wave_seed=seed,frame=frame,t_s=snap["t_s"],design=design,
                  groups=g,N_per_seed=CONFIG["parents_per_group"],cpu_s=sum(q["cpu_s"] for q in sets),
                  scatter_all_L2_pct=100*np.linalg.norm(se)/np.linalg.norm(m),
                  scatter_core_L2_pct=100*np.linalg.norm(se[core])/np.linalg.norm(m[core]),
                  transport_closure_max=rng_check)
    rows=[]; taps=[]; differences=[]; timings=[]
    for i,q in enumerate(sets):
        ev=q["events"]
        h, dt, dt0, opl=hist_for(ev,p,ball)
        taps.append(h)
        expect=ball+powers[i]
        tol = CONFIG["invariants"]["bookkeeping_relative"]
        err = h.sum((1,2))*p["input_w"]-expect
        assert np.max(abs(err)/expect)<=tol
        assert np.max(abs(h[:,1:,:].sum((1,2))*p["input_w"]-powers[i]))<=1e-15
        assert np.all(ev[:,17]>0) and np.all(opl>0)
        # Candidates sharing a parent are correlated, so count parents for statistical diagnostics.
        for r,name in enumerate(NAMES):
            mask=ev[:,18+r]>0
            P=ev[mask,17]
            tau=dt[mask]
            weights=P/P.sum()
            mean=np.dot(weights,tau)
            v=np.dot(weights,(tau-mean)**2)
            wn=ss[i,:,r]
            by_type=np.bincount(ev[mask,2].astype(int),weights=P,minlength=3)
            order=np.minimum(ev[mask,1].astype(int),4)
            op=np.bincount(order,weights=P,minlength=5)
            assert abs(op.sum()-powers[i,r])<=1e-15
            rows.append(dict(wave_seed=seed,frame=frame,t_s=snap["t_s"],design=design,
                mc_seed=q["mc_seed"],region=name,paths=len(P),parent_hits=np.count_nonzero(wn),
                parent_ess=wn.sum()**2/(wn@wn),max_parent_share=wn.max()/wn.sum(),
                scatter_W=P.sum(),ball_W=ball[r],CIR_total_W=p["input_w"]*h[r].sum(),CIR_total_delta_W=err[r],
                mean_excess_ps=1e12*mean,scatter_rms_spread_ps=1e12*np.sqrt(v),
                joint_rms_spread_ps=1e12*np.sqrt(np.dot(P,tau**2)/expect[r]-(np.dot(P,tau)/expect[r])**2),
                index_excess_mean_fs=1e15*np.dot(weights,tau-dt0[mask]),
                negative_reference_share=P[tau<0].sum()/P.sum(),ordinary_W=by_type[1],conditional_W=by_type[2],
                order1_W=op[1],order2_W=op[2],order3_W=op[3],order4plus_W=op[4],
                lower_overflow_W=p["input_w"]*h[r,1:,0].sum(),upper_overflow_W=p["input_w"]*h[r,1:,-1].sum()))
            timings.append(mean)
    for j, lab in enumerate(("window","r3","r055")):
        result[f"{lab}_mean_W"]=powers[:,j].mean()
        result[f"{lab}_rse_pct"]=100*powers[:,j].std(ddof=1)/np.sqrt(g)/powers[:,j].mean()
    return result, rows, np.stack(taps), powers, np.stack(timings).reshape(g,3)


def paired_time(data, baseline, wave, frame):
    rows=[]; contrasts=[]
    h, P, mu=data; a, Q, c=baseline
    critical=t.ppf(1-.05/(2*2*(EDGES.size-1)*len(CONFIG["wave_seeds"])*len(NAMES)),len(P)-1)
    for k,region in enumerate(NAMES):
        u=h[:,k,1:,:].sum(1)
        v=a[:,k,1:,:].sum(1)
        d=u/u.sum(1,keepdims=True)-v/v.sum(1,keepdims=True)
        mean=d.mean(0)
        se=d.std(0,ddof=1)/np.sqrt(len(d))
        resolved=(abs(mean)>critical*se)&(se>0)
        dp=P[:,k]-Q[:,k]
        dm=1e12*(mu[:,k]-c[:,k])
        rho=np.corrcoef(P[:,k],Q[:,k])[0,1]
        rows.append(dict(wave_seed=wave,frame=frame,reference_frame=CONFIG["frames"][0],
                         region=region,scatter_delta_nW=dp.mean()*1e9,
                         paired_se_W=dp.std(ddof=1)/np.sqrt(len(P)),
                         independent_se_W=np.hypot(P[:,k].std(ddof=1),Q[:,k].std(ddof=1))/np.sqrt(len(P)),
                         CRN_power_corr=rho,mean_delay_delta_ps=dm.mean(),
                         mean_delay_SE_ps=dm.std(ddof=1)/np.sqrt(len(P)),
                         shape_gap_TV=.5*np.abs(mean).sum(),
                         shape_MC_L2_SE=np.linalg.norm(se),resolved_bins=int(resolved.sum())))
        for j in range(len(mean)):
            contrasts.append(dict(wave_seed=wave,frame=frame,region=region,left_ps=EDGES[j],right_ps=EDGES[j+1],
                                  scatter_shape_difference=mean[j],paired_se=se[j],
                                  simultaneous_low=mean[j]-critical*se[j],simultaneous_high=mean[j]+critical*se[j],
                                  resolved=bool(resolved[j])))
    return rows,contrasts


def convergence():
    a=load("legacy_638000_001_681001.mat")
    b=load("加密步长对照.mat")
    ea=a["events"]; eb=b["events"]
    ax={tuple(row[:4]):i for i,row in enumerate(ea)}
    bx={tuple(row[:4]):i for i,row in enumerate(eb)}
    key=sorted(ax.keys()&bx.keys())
    ma=np.stack([ea[ax[k]] for k in key])
    mb=np.stack([eb[bx[k]] for k in key])
    p=load("wave_638000_001.mat")["p"]
    dd=(p["water_index"]*(mb[:,15]-ma[:,15])+mb[:,16]-ma[:,16])*1e12/C
    reports=[]
    for k,region in enumerate(NAMES):
        x=a["score_w"][:,k].sum()
        y=b["score_w"][:,k].sum()
        use=(ma[:,18+k]>0)&(mb[:,18+k]>0)
        reports.append(dict(region=region,common_paths=int(use.sum()),coarse_paths=int((ea[:,18+k]>0).sum()),
                           finer_paths=int((eb[:,18+k]>0).sum()),
                           relative_power_delta_pct=100*(y/x-1),
                           delay_difference_RMS_ps=np.sqrt(np.mean(dd[use]**2)),
                           delay_difference_peak_ps=np.max(np.abs(dd[use]))))
    write("光程步长对照.csv",reports)


def figure(summary, bank):
    plt.rcParams.update({"font.family":["Microsoft YaHei","DejaVu Sans"],"axes.unicode_minus":False,
                         "axes.spines.right":False,"axes.spines.top":False})
    fig,axs=plt.subplots(1,2,figsize=(11,4.5),layout="constrained")
    colors=["#315e7a","#2b866f","#a35845"]
    seed=638000
    for frame,color in zip(CONFIG["frames"],colors):
        h,P,mu=bank[(seed,frame)]
        for region,ax in ((1,axs[0]),(2,axs[1])):
            q=h[:,region,1:,:].sum(1).mean(0)
            mass=q.sum()
            percent=np.cumsum(q)/mass
            ax.step(EDGES[1:-1],percent[:-1],where="post",color=color,
                    label=f"{(frame-1)/25:.2f} s")
    for ax,rad in zip(axs,("3 mm","0.55 mm")):
        ax.set(xlim=(-.07,10),ylim=(0,1.025),xlabel="相对参考飞行时间 (ps)",
               ylabel="散射抽头累计占比",title=f"接收半径 {rad}")
        ax.set_xscale("symlog",linthresh=.15)
        ax.legend(frameon=False)
    fig.suptitle("5 m 动态 CIR 原型 · 三个冻结流快照",fontweight="bold",fontsize=15)
    fig.savefig(OUT/"动态CIR快照累积时延.png",dpi=185)
    plt.close(fig)

    fig,axs=plt.subplots(1,2,figsize=(11,4.5),layout="constrained",sharey=True)
    a=[x for x in summary if x["wave_seed"]==638000]
    for k,ax,title in ((0,axs[0],"144×144 全窗"),(1,axs[1],"144×144 中心方区")):
        field=("scatter_all_L2_pct","scatter_core_L2_pct")[k]
        for j,(method,col) in enumerate(zip(("legacy","region"),colors)):
            data=sorted((x for x in a if x["design"]==method),key=lambda x:x["frame"])
            ax.bar(np.arange(len(data))+(j-.5)*.33,[x[field] for x in data],width=.32,color=col,
                   label=("末段旧提议","末段分区提议")[j])
        ax.axhline(10,color="#777d87",ls="--",lw=1)
        ax.set(title=title,ylim=(0,120),xticks=range(3),xticklabels=["0.00 s","0.04 s","2.00 s"],ylabel="散射均值图 L2 相对标准误 (%)")
        ax.legend(frameon=False)
    fig.suptitle("固定父包与候选方向预算的散射取样对照",fontweight="bold",fontsize=15)
    fig.savefig(OUT/"散射空间采样精度对照.png",dpi=185)
    plt.close(fig)


def main():
    groups=CONFIG["mc_seeds"]
    summaries=[]; all_paths=[]; bank={}; cubes=[]; names=[]
    spatial=[]; cir_rows=[]
    for wave in CONFIG["wave_seeds"]:
        for frame in CONFIG["frames"]:
            snap=load(f"wave_{wave}_{frame:03d}.mat")
            assert (snap["wave_seed"],snap["frame"])==(wave,frame)
            for design in (("legacy","region") if wave==638000 else ("legacy",)):
                q=[load(f"{design}_{wave}_{frame:03d}_{g}.mat") for g in groups]
                for item,group in zip(q,groups):
                    assert (item["wave_seed"],item["frame"],item["mc_seed"])==(wave,frame,group)
                s,rows,h,p,mu=metrics(q,snap,wave,frame,design)
                all_paths.extend(rows)
                summaries.append(s)
                j=h.mean(0)
                se=h.std(0,ddof=1)/np.sqrt(len(groups))
                for i,r in enumerate(NAMES):
                    for k,o in enumerate(ORDERS):
                        for z in range(len(EDGES)-1):
                            cir_rows.append(dict(wave_seed=wave,frame=frame,t_s=snap["t_s"],design=design,
                                 region=r,scatter_order=o,delay_left_ps=EDGES[z],delay_right_ps=EDGES[z+1],
                                 bin_gain=j[i,k,z],bin_gain_se=se[i,k,z]))
                cubes.append(h)
                names.append((wave,frame,snap["t_s"],design))
                spatial.append(dict(wave_seed=wave,frame=frame,design=design,
                                    scatter_map_w=np.stack([u["map_w"] for u in q]).mean(0),ballistic_map_w=snap["B_w"]))
                if design=="legacy": bank[(wave,frame)]=(h,p,mu)
    by=[]; bins=[]
    for wave in CONFIG["wave_seeds"]:
        ref=bank[(wave,CONFIG["frames"][0])]
        for frame in CONFIG["frames"][1:]:
            r,z=paired_time(bank[(wave,frame)],ref,wave,frame)
            by.extend(r)
            bins.extend(z)
    write("逐快照散射精度.csv",summaries)
    write("逐组接收时延与功率闭合.csv",all_paths)
    write("CIR逐阶抽头.csv",cir_rows)
    write("同父历史时序差.csv",by)
    write("时延分布配对差.csv",bins)
    convergence()
    savemat(OUT/"动态CIR抽头与动态空间图.mat",
            {"gain":np.stack(cubes),"labels":np.array(names,dtype=object),"delay_edges_ps":EDGES,
             "regions":np.array(NAMES,dtype=object),"orders":np.array(ORDERS,dtype=object),
             "mc_seeds":groups,"spatial":np.array(spatial,dtype=object)},do_compression=True)
    figure(summaries,bank)
    print(f"{len(cubes)} cases and {len(all_paths)} seed-region closures verified.")


if __name__=="__main__":
    main()



