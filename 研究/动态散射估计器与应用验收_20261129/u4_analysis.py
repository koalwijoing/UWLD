"""Numerical analysis of the MATLAB outputs. Pixel integration is conservative."""
import csv
import json
from pathlib import Path
import numpy as np
from scipy.io import loadmat, savemat

ROOT=Path(__file__).resolve().parent
OLD=ROOT.parent/"动态散射阶段三预算补充_20261129"
REGIONS=("window","R3mm","R055mm","center","middle","outer")
DX=.024/288


def readmat(f):
    return loadmat(f,simplify_cells=True)


def write_csv(path, records):
    with (ROOT/path).open("w",newline="",encoding="utf-8-sig") as f:
        w=csv.DictWriter(f,fieldnames=list(records[0]))
        w.writeheader()
        w.writerows(records)


def rebin(a,n):
    k=288//n
    assert k*n==288
    out=a.reshape(*a.shape[:-2],n,k,n,k).sum(axis=(-3,-1))
    np.testing.assert_allclose(a.sum(axis=(-2,-1)),out.sum(axis=(-2,-1)),atol=1e-17)
    return out


def masks(n):
    x=((np.arange(n)-n/2+.5)*.024/n)
    r=np.maximum(abs(x[None,:]),abs(x[:,None]))
    return {"whole":np.ones((n,n),bool),"center":r<=.003,"middle":(r>.003)&(r<=.008),"outer":r>.008}


def family_grid(set_):
    return {s:np.stack([v[s] for v in set_]) for s in set_[0]}


def stats_maps(a, mask):
    mean=a.mean(axis=0)[mask]
    spread=a.std(axis=0,ddof=1)[mask]/np.sqrt(len(a))
    return float(np.linalg.norm(mean)), float(np.linalg.norm(spread))


def weighted_jobs(paths, keys):
    n, cpu=0,0.
    maps={k["label"]:np.zeros((288,288)) for k in keys}
    powers={k["label"]:[] for k in keys}
    var_cpu=0.
    for f in paths:
        d=readmat(f); b=d["batch"]; count=int(b["N"])
        n+=count
        cpu+=b["cpu_s"]
        var_cpu+=b.get("direct_cpu_s",0.)
        for k in keys:
            row=d[k["mat"]]
            maps[k["label"]]+=row["map_w"]*count
            powers[k["label"]].append(row["score_w"]*count)
    assert n>0
    for k in maps: maps[k]/=n
    return maps,{k:np.vstack(powers[k]) for k in powers},n,cpu,var_cpu


def control():
    reference=[]; ref_powers=[]; ref_cpu=0.
    for seed in [655101,655102,655103]:
        files=sorted((ROOT/"静态参考").glob(f"ref_{seed}_*.mat"))
        assert len(files)==47
        maps,values,n,cp,_=weighted_jobs(files,[{"label":"R","mat":"r"}])
        assert n==768000
        reference.append(maps["R"]);ref_powers.append(values["R"]);ref_cpu+=cp
    ref=np.stack(reference)
    result=[]; aperture=[]; crossing=[]
    archive={"reference":ref}
    for budget in [32768,65536]:
        pair=[]; power=[]; total_cp=0.; direct_cp=0.
        for seed in [655201,655202,655203]:
            files=sorted((ROOT/"配对差分").glob(f"pair_{seed}_*.mat"))[:budget//16384]
            r,v,n,cp,dcp=weighted_jobs(files,[{"label":"D","mat":"dynamic"},{"label":"S","mat":"static"}])
            assert n==budget
            pair.append(r); power.append(v); total_cp+=cp; direct_cp+=dcp
        a=family_grid(pair)
        for n in [288,144,96]:
            D,S,R=(rebin(x,n) for x in (a["D"],a["S"],ref))
            delta=D-S
            combined=R.mean(0)+delta.mean(0)
            tag=f"N{budget}_g{n}"
            archive[tag+"_dynamic"]=D
            archive[tag+"_static"]=S
            archive[tag+"_delta"]=delta
            archive[tag+"_corrected"]=combined
            for region,mask in masks(n).items():
                dx,ds=stats_maps(D,mask)
                sx,ss=stats_maps(S,mask)
                rx,rs=stats_maps(R,mask)
                _,delta_se=stats_maps(delta,mask)
                corr=(ds**2+ss**2-delta_se**2)/(2*ds*ss)
                se=np.hypot(delta_se,rs)
                norm=np.linalg.norm(combined[mask])
                factor=(ds*ds*direct_cp)/(se*se*total_cp)
                result.append(dict(budget_per_seed=budget,grid=n,region=region,paired_dynamic_L2_rse_pct=100*ds/dx,
                    paired_static_L2_rse_pct=100*ss/sx, independent_static_L2_rse_pct=100*rs/rx,
                    difference_se_w=delta_se,difference_se_rel_dynamic_pct=100*delta_se/dx,cross_pixel_covariance_ratio=corr,
                    cv_L2_rse_pct=100*se/norm,cv_se_ratio_to_direct=se/ds,cv_efficiency_vs_direct_excl_ref=factor,
                    signed_difference_negative_pixels=int(np.count_nonzero(delta.mean(0)[mask]<0)),
                    corrected_negative_pixels=int(np.count_nonzero(combined[mask]<0)),
                    static_ref_cpu_s=ref_cpu,direct_cpu_s=direct_cp,pair_cpu_s=total_cp))
            for seed in [655201,655202,655203]:
                for f in sorted((ROOT/"配对差分").glob(f"pair_{seed}_*.mat"))[:budget//16384]:
                    d=readmat(f)
                    rd,rs=d["dynamic"],d["static"]
                    valid=np.logical_and.reduce((
                        rd["status"]==1,rs["status"]==1,rd["order"]==rs["order"], rd["order"]>0,
                        rd["direction"][:,2]>=.5,rs["direction"][:,2]>=.5,
                        np.abs(rd["position_m"][:,:2]).max(1)<.012,np.abs(rs["position_m"][:,:2]).max(1)<.012))
                    u,v=rd["position_m"][valid,:2],rs["position_m"][valid,:2]
                    seg=lambda x:np.floor((x+.012)/(.024/n)).astype(int)
                    crossing.append(dict(grid=n,budget_per_seed=budget,family=seed,block=d["batch"]["block"],
                        common_analog_window=len(u),crossed_pixels=int(np.any(seg(u)!=seg(v),axis=1).sum()),
                        rms_landing_delta_um=1e6*np.sqrt(np.mean(((u-v)**2).sum(axis=1)))))
        y=np.vstack([b["D"] for b in power])
        z=np.vstack([b["S"] for b in power])
        r=np.vstack(ref_powers)
        for j,c in enumerate(REGIONS):
            diff=y[:,j]-z[:,j]
            se_diff=diff.std(ddof=1)/np.sqrt(len(diff))
            se_ref=r[:,j].std(ddof=1)/np.sqrt(len(r))
            mc=y[:,j].std(ddof=1)/np.sqrt(len(y))
            cv=r[:,j].mean()+diff.mean()
            aperture.append(dict(budget_per_seed=budget,region=c,dynamic_w=y[:,j].mean(),static_paired_w=z[:,j].mean(),
                static_ref_w=r[:,j].mean(),delta_w=diff.mean(),cv_w=cv,paired_rho=np.corrcoef(y[:,j],z[:,j])[0,1],
                direct_se_w=mc,delta_se_w=se_diff,ref_se_w=se_ref,cv_se_w=np.hypot(se_diff,se_ref),
                efficiency_excl_ref=(mc**2*direct_cp)/(np.hypot(se_diff,se_ref)**2*total_cp)))
        if budget==65536:
            save_static_comparison(y,z,r)
    write_csv("配对差分/控制变量空间方差.csv",result)
    write_csv("配对差分/控制变量接收功率.csv",aperture)
    write_csv("配对差分/真实接收路径跨像素.csv",crossing)
    savemat(ROOT/"配对差分"/"独立参考与带符号差分.mat",archive,do_compression=True)
    return result


def independent_test(a,b,cohort):
    rows=[]
    for j,k in enumerate(REGIONS):
        mu,nu=a[:,j].mean(),b[:,j].mean()
        se=np.hypot(a[:,j].std(ddof=1)/np.sqrt(len(a)),b[:,j].std(ddof=1)/np.sqrt(len(b)))
        d=nu-mu
        lo,hi=(d-1.96*se)/mu*100,(d+1.96*se)/mu*100
        rows.append(dict(cohort=cohort,region=k,reference_N=len(a),candidate_N=len(b),reference_w=mu,candidate_w=nu,
            candidate_RSE_pct=100*b[:,j].std(ddof=1)/np.sqrt(len(b))/nu,
            relative_diff_pct=100*d/mu,lo95_pct=lo,hi95_pct=hi,within_5pct=lo>=-5 and hi<=5,z=d/se))
    return rows


def save_static_comparison(y,z,r):
    write_csv("偏差审查/均匀场两估计器一致性.csv",independent_test(r,z,"static_legacy_minus_region"))


def region_bias():
    a,r0,new=[],[],[]
    weight_delta=0.
    cuts=np.array([0,4.85,4.98,5.02,np.inf])
    q=np.array([.70,.15,.10,.05])
    P=np.exp(-.5*cuts[:-1])*(-np.expm1(-.5*np.diff(cuts)))
    def take(f):
        nonlocal weight_delta
        d=readmat(f);r=d.get("r",d.get("result")); n=d["batch"]["N"]
        launch=r["launch_weight"]
        strata=r["first_stratum"].astype(int)-1
        weight_delta=max(weight_delta,np.max(abs(launch-P[strata]/q[strata])))
        assert abs(r["closure_rel"])<1e-10
        np.testing.assert_allclose(r["analog_score_w"]+r["conditional_score_w"],r["score_w"],atol=1e-20)
        return r["score_w"]*n
    for seed in [653101,653102,653103]:
        for f in sorted((OLD/"原始分批").glob(f"family{seed}_block*.mat"))[2:]:
            a.append(take(f))
    for pattern in ["region_all_*.mat","region_confirm_*.mat"]:
        for f in sorted((OLD/"权重与分区").glob(pattern)): r0.append(take(f))
    for f in sorted((ROOT/"偏差审查").glob("confirm_*.mat")): new.append(take(f))
    assert len(new)==6
    base,previous,fresh=map(np.vstack,(a,r0,new))
    assert weight_delta<1e-14
    rows=independent_test(base,previous,"previous_147456")
    rows+=independent_test(base,fresh,"new_98304")
    rows+=independent_test(base,np.vstack((previous,fresh)),"all_245760")
    write_csv("偏差审查/独立高预算偏差复核.csv",rows)
    (ROOT/"偏差审查"/"权重与计分回归.json").write_text(json.dumps(dict(max_P_over_Q_difference=weight_delta,
        checked_parent_count=len(base)+len(previous)+len(fresh),score_partition_reconstructed=True),indent=2),encoding="utf-8")
    return rows


def moments(a,x):
    xx,yy=np.meshgrid(x,x)
    mass=a.sum()
    cx,cy=(a*xx).sum()/mass,(a*yy).sum()/mass
    return np.array([cx,cy,2*np.sqrt((a*(xx-cx)**2).sum()/mass),2*np.sqrt((a*(yy-cy)**2).sum()/mass)])


def application():
    prior=readmat(OLD/"权重与分区"/"各预算原始种子图和标准误.mat")
    s=prior["legacy_768000_g288"]
    w=readmat(ROOT/"联合精度"/"wave_638000.mat")["d"]
    b=w["ballistic_w"];x=w["x_m"]
    J=s+b
    region_maps=[]
    for n in [288,144,96]:
        S,B,Jg=map(lambda a:rebin(a,n),(s,b,J))
        for name,mask in masks(n).items():
            norm,se=stats_maps(S,mask)
            j_norm,j_se=stats_maps(Jg,mask)
            region_maps.append(dict(grid=n,region=name,scatter_L2_rse_pct=100*se/norm,
                joint_L2_rse_pct=100*j_se/j_norm,scatter_to_joint_L2_pct=100*norm/j_norm,
                scatter_to_joint_integral_pct=100*S.mean(0)[mask].sum()/Jg.mean(0)[mask].sum(),
                ballistic_discretization_l2_pct=100*np.linalg.norm((rebin(w["wFine288"],n)-B)[mask])/np.linalg.norm(B[mask])))
    write_csv("联合精度/原生联合光场统计.csv",region_maps)
    pop=moments(J.mean(0),x)
    jk=np.stack([moments(np.delete(J,i,axis=0).mean(0),x) for i in range(3)])
    se=np.sqrt(2/3*np.square(jk-jk.mean(0)).sum(0))
    fine=moments(w["wFine288"]+s.mean(0),x)
    unit=["pixel","pixel","pct","pct"]
    rows=[dict(quantity=k,value=pop[i],unit_m="m",conditional_mc_se_m=se[i],
               acceptance_unit=unit[i],scaled_mc_se=se[i]/DX if i<2 else 100*se[i]/pop[i],
               scaled_ballistic_discretization=abs(fine[i]-pop[i])/DX if i<2 else 100*abs(fine[i]-pop[i])/pop[i])
          for i,k in enumerate(["centroid_x","centroid_y","width_x","width_y"])]
    write_csv("联合精度/质心与宽度.csv",rows)
    maps=dict(B=b,S=s,Joint=J,coords_m=x)
    savemat(ROOT/"联合精度"/"绝对功率的三个分量.mat",maps,do_compression=True)
    base=list(csv.DictReader((OLD/"权重与分区"/"预算区域功率.csv").open(encoding="utf-8-sig")))
    powers=[]
    for j,k in enumerate(["R3mm","R055mm"]):
        row=next(r for r in base if r["design"]=="legacy" and r["family"]=="-1" and r["n_per_family"]=="768000" and r["region"]==k)
        pb=w["b_aperture_w"][j]; ps=float(row["mean_w"]); se=float(row["mc_se_w"])
        powers.append(dict(radius=k,ballistic_w=pb,scattered_w=ps,joint_w=pb+ps,scatter_SE_w=se,
                           scatter_RSE_pct=100*se/ps,joint_RSE_pct=100*se/(pb+ps),scatter_integral_pct=100*ps/(pb+ps)))
    write_csv("联合精度/联合双孔径功率.csv",powers)
    return region_maps,rows,powers



def cpu():
    protocol=json.loads((ROOT/"等CPU"/"确认协议.json").read_text(encoding="utf-8"))
    rows=[]; results={}
    for method in [0,protocol["selected"]]:
        files=sorted((ROOT/"等CPU").glob(f"confirm_{method}_*.mat"))
        assert len(files)==3
        d=[readmat(f)["data"] for f in files]
        a=np.stack([v["r"]["map_w"] for v in d])
        c=np.stack([v["r"]["conditional_map_w"] for v in d])
        total_cpu=sum(v["CPU_s"] for v in d)
        N=int(d[0]["p"]["packets"])
        pool=np.vstack([v["r"]["score_w"]*N for v in d])
        results[method]=(pool,total_cpu)
        for grid in [288,144,96]:
            out=rebin(a,grid)
            for region,mask in masks(grid).items():
                norm,se=stats_maps(out,mask)
                rse=se/norm
                rows.append(dict(method=method,N_per_seed=N,grid=grid,region=region,L2_rse_pct=100*rse,
                    aggregate_cpu_s=total_cpu,L2_cpu_efficiency=1/(total_cpu*rse*rse),
                    circle3_mean_w=pool[:,1].mean(),circle3_rse_pct=100*pool[:,1].std(ddof=1)/np.sqrt(len(pool))/pool[:,1].mean(),
                    circle3_ess=pool[:,1].sum()**2/np.square(pool[:,1]).sum(),
                    circle3_max_history_share=pool[:,1].max()/pool[:,1].sum(),
                    outer_max_history_share=pool[:,5].max()/pool[:,5].sum(),
                    conditional_map_power_fraction=c.sum()/a.sum(),
                    early_selected_collisions=sum(v["r"].get("selected_early_collisions",0) for v in d)))
    base,selected=results[0],results[protocol["selected"]]
    ratio=selected[1]/base[1]
    for r in rows: r["candidate_over_baseline_actual_CPU"]=ratio
    write_csv("等CPU/三种子等CPU对照.csv",rows)
    a,b=base[0],selected[0]
    bounds=[]
    for j,name in enumerate(REGIONS):
        ma,mb=a[:,j].mean(),b[:,j].mean()
        conservative_se=a[:,j].std(ddof=1)/np.sqrt(len(a))+b[:,j].std(ddof=1)/np.sqrt(len(b))
        diff=100*(mb-ma)/ma
        half=100*1.96*conservative_se/ma
        bounds.append(dict(region=name,baseline_w=ma,candidate_w=mb,difference_pct=diff,
                     conservative_lo95_pct=diff-half,conservative_hi95_pct=diff+half))
    write_csv("等CPU/区域功率等预算差异.csv",bounds)
    # Same seed labels at unequal N neither ensure parent pairing nor independence.
    return rows


def medium():
    w=readmat(ROOT/"联合精度"/"wave_638002.mat")["d"]
    pair=[("native24","joined24"),("joined24","joined48"),("joined48","joined96"),
          ("joined48","beta44_48"),("joined48","beta43_48")]
    cache={}
    for name in sorted(set(sum([list(p) for p in pair],[]))):
        files=sorted((ROOT/"代理场").glob(name+"_*.mat"))
        assert len(files)==3
        d=[readmat(f) for f in files]
        assert all(abs(z["r"]["closure_rel"])<1e-10 for z in d)
        cache[name]=(np.stack([z["r"]["map_w"] for z in d]),
                     np.vstack([z["r"]["score_w"]*z["batch"]["N"] for z in d]),
                     [z["batch"]["seed"] for z in d])
    rows=[]
    diag=[]
    for baseline,alternative in pair:
        a,pa,sa=cache[baseline];b,pb,sb=cache[alternative]
        assert sa==sb
        d=pb-pa
        for j,reg in enumerate(REGIONS):
            mu=pa[:,j].mean()
            v=d[:,j].mean()/mu
            se=((d[:,j]-v*pa[:,j])/mu).std(ddof=1)/np.sqrt(len(d))
            e=np.abs(d[:,j]).sum()**2/np.square(d[:,j]).sum()
            ci=np.asarray([v-1.96*se,v+1.96*se])
            rse=pa[:,j].std(ddof=1)/np.sqrt(len(pa))/mu
            rows.append(dict(base=baseline,candidate=alternative,region=reg,difference_nw=1e9*d[:,j].mean(),
                point_pct=100*v,delta_ESS=e,base_RSE_pct=100*rse,
                lo95_pct=100*ci[0] if e>=10 else np.nan,hi95_pct=100*ci[1] if e>=10 else np.nan,
                local_equivalence=e>=10 and rse<=.10 and np.max(np.abs(ci))<=.05))
        old=a+w["ballistic_w"]
        new=b+w["ballistic_w"]
        md=np.stack([moments(q,w["x_m"]) for q in new])-np.stack([moments(q,w["x_m"]) for q in old])
        center_rms=np.sqrt(np.square(md[:,:2]).sum(1).mean())/DX
        old_mom=moments(old.mean(0),w["x_m"])
        diag.append(dict(base=baseline,candidate=alternative,scatter_L2_diff_pct=100*np.linalg.norm((b-a).mean(0))/np.linalg.norm(a.mean(0)),
            joint_L2_diff_pct=100*np.linalg.norm((b-a).mean(0))/np.linalg.norm(old.mean(0)),
            joint_centroid_RMS_diff_pixel=center_rms,
            joint_width_mean_dx_pct=100*md[:,2].mean()/old_mom[2],
            joint_width_mean_dy_pct=100*md[:,3].mean()/old_mom[3],
            centroid_x_diff_SE_pixel=md[:,0].std(ddof=1)/np.sqrt(3)/DX,
            centroid_y_diff_SE_pixel=md[:,1].std(ddof=1)/np.sqrt(3)/DX))
    write_csv("代理场/新种子配对等效性.csv",rows)
    write_csv("代理场/敏感性与联合空间量.csv",diag)
    return rows


def plots(control_rows,joint_rows,cpu_rows):
    import matplotlib
    matplotlib.use("Agg")
    from matplotlib import pyplot as plt
    plt.rcParams.update({"font.sans-serif":["Microsoft YaHei","SimHei"],"axes.unicode_minus":False})
    f,ax=plt.subplots(1,3,figsize=(13,4.4),layout="constrained")
    grids=[96,144,288]
    def control_series(key):
        return [next(q[key] for q in control_rows if q["budget_per_seed"]==65536 and q["grid"]==k and q["region"]=="whole") for k in grids]
    for j,(k,l) in enumerate([("paired_dynamic_L2_rse_pct","直接动态"),("cv_L2_rse_pct","差分＋静态参考")]):
        ax[0].bar(np.arange(3)+(j-.5)*.35,control_series(k),.35,label=l)
    ax[0].set(xticks=range(3),xticklabels=[f"{n}²" for n in grids],title="控制变量全图精度",ylabel="L2 相对标准误（%）")
    for j,(k,l) in enumerate([("scatter_L2_rse_pct","散射光"),("joint_L2_rse_pct","联合光场")]):
        ax[1].bar(np.arange(3)+(j-.5)*.35,[next(q[k] for q in joint_rows if q["grid"]==n and q["region"]=="whole") for n in grids],.35,label=l)
    ax[1].set(xticks=range(3),xticklabels=[f"{n}²" for n in grids],title="实际预算 768,000／种子",ylabel="L2 相对标准误（%）")
    ax[1].axhline(5,ls="--",color=".5",label="联合图 5% 参考")
    methods=sorted(set(row["method"] for row in cpu_rows))
    for j,m in enumerate(methods):
        vals=[next(q["L2_rse_pct"] for q in cpu_rows if q["grid"]==288 and q["region"]==region and q["method"]==m)
              for region in ["whole","center","outer"]]
        ax[2].bar(np.arange(3)+(j-.5)*.35,vals,.35,label=("冻结估计器" if m==0 else "选择性条件估计"))
    ax[2].set(xticks=range(3),xticklabels=["全图","中心","外围"],title="实际 CPU 对照",ylabel="L2 相对标准误（%）")
    for a in ax: a.grid(axis="y",alpha=.2);a.legend()
    f.savefig(ROOT/"三类精度对照.png",dpi=160)


if __name__=="__main__":
    t=control()
    bias=region_bias()
    joint,centers,ap=application()
    cp=cpu()
    med=medium()
    plots(t,joint,cp)
    print("PASS raw MAT aggregation for all experiments")

