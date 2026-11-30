"""Evaluate the conditional 100-frame run on the frozen power and width criteria."""
import csv
import json
from pathlib import Path

import numpy as np
from scipy.io import savemat

import u6_analysis as study

ROOT = study.ROOT/"100帧独立扩展"
RAW = ROOT/"原始"
OUT = ROOT/"结果"
PREVIOUS = study.ROOT.parent/"动态散射阶段四短序列_20261129"


def write_csv(name, rows):
    if rows:
        with (OUT/name).open("w", newline="", encoding="utf-8-sig") as handle:
            w=csv.DictWriter(handle,fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)


def jackknife_c(maps, x, n):
    axis=np.stack(np.meshgrid(x,x))
    def centroid(a):
        return (a[None]*axis).sum((1,2))/a.sum()
    loo=np.stack([centroid(maps.mean(0)+(maps.mean(0)-d)/(n-1)) for d in maps])
    return np.sqrt((n-1)/n*np.square(loo-loo.mean(0)).sum(0))/(x[1]-x[0])


def bank(x):
    d=study.mat(PREVIOUS/"结果"/"静态参考功率和种子图.mat")
    rmap=d["reference_seed_maps"]
    previous=np.stack([study.power_moments(pic,x) for pic in rmap])
    new=study.valid_blocks("static",0,5,4)
    assert new
    fresh=study.group_values(new,lambda r:r["mom"])
    scale=3*768000/(3*768000+5*4*128000)
    static=[study.Group("历史静态",previous,scale),study.Group("新增静态",fresh,1-scale)]
    fresh_power=study.group_values(new,lambda r:r["power_w"][:3])
    previous_power=d["reference_seed_power_W"]
    mu=scale*previous_power.mean(0)+(1-scale)*fresh_power.mean(0)
    M=scale**2*np.cov(previous_power,rowvar=False)/len(previous_power)
    M+=(1-scale)**2*np.cov(fresh_power,rowvar=False)/len(fresh_power)
    return rmap.mean(0),static,mu,M


def data_at(seed, frame, config):
    base=(PREVIOUS/"原始帧"/f"wave{seed}_frame{frame:03d}.mat" if frame<=20
          else RAW/f"main_{seed}_{frame:03d}.mat")
    if not base.is_file():
        return None
    r=study.mat(base)
    assert r["frame"]==frame and r["p"]["wave_seed"]==seed
    assert abs(r["t"]-(frame-1)/25)<1e-15
    assert int(r["p"]["packets"])==config["parents_per_group"]
    sources=list(r["rays"])
    seeds=list(r["families"])
    plus=RAW/f"supplement_{seed}_{frame:03d}.mat"
    if plus.is_file():
        u=study.mat(plus)
        assert np.allclose(r["B"]["map_w"],u["B"]["map_w"],rtol=0,atol=1e-18)
        sources+=list(u["rays"])
        seeds+=list(u["families"])
    return r["B"], sources, seeds


def moments_width(m):
    return study.widths(m[0])[0],study.widths(m[1])[0]


def main():
    gate=json.loads((study.OUT/"验收判定.json").read_text(encoding="utf-8"))
    assert gate["complete"] and gate["passed"], "Frozen moment gate did not pass."
    cfg=json.loads((ROOT/"冻结协议.json").read_text(encoding="utf-8"))
    light=study.mat(PREVIOUS/"原始帧"/"wave638000_frame001.mat")["B"]
    x=light["x_m"]
    static_map, static, ref_power, shared_cov=bank(x)
    ref_width=np.sum([g.mean for g in static],axis=0)
    clean=study.mat(PREVIOUS/"静态基线"/"无湍流弹道.mat")["cleanBallistic"]
    a=study.power_moments(clean["map_w"],x)
    N=cfg["parents_per_group"]
    static_samples={}
    for seed in cfg["mc_seeds"]+cfg["supplement_mc_seeds"]:
        old=PREVIOUS/"静态基线"/f"matched_{seed}.mat"
        newer=RAW/f"static_{seed}.mat"
        path=old if old.is_file() else newer
        if path.is_file():
            q=study.mat(path)["q"]
            static_samples[seed]=q
    stats=[]; histories=[]; updates=[]; comparison=[]; temporal_metrics=[]
    for seed in cfg["wave_seeds"]:
        records=[]; maps=[]; quantities=[]; quality=[]; times=[]; counts=[]; time_groups={}
        pilot={}
        for frame in range(1,101):
            data=data_at(seed,frame,cfg)
            if data is None: break
            b, rays, families=data
            ballistic=b["map_w"]
            t=(frame-1)/25
            P0=b["aperture_w"]
            y=study.power_moments(ballistic,x)
            z=[]; direct=[]
            for i,(g,ray) in enumerate(zip(families,rays)):
                q=static_samples[g]
                assert np.array_equal(ray["first_flight_m"],q["first_flight_m"])
                dyn=ray["map_w"]
                z.append(study.power_moments(dyn-q["map_w"],x))
                direct.append(dyn)
                delta=(ray["score_w"][:,:3]-q["score_w"][:,:3])*N
                if g not in time_groups:
                    time_groups[g]={}
                time_groups[g][frame]=delta[:,1:]
                if i<3 and seed==cfg["wave_seeds"][0] and frame in cfg["temporal_25_frames"]:
                    pilot.setdefault(frame,[]).append((dyn,ray["score_w"][:,:3]*N))
            D=np.stack(direct); n=len(D)
            z=np.stack(z)
            sq=static+[study.Group("动态配对",z,1)]
            full=study.statistic(y,sq,0)
            cvfull=full["w"]
            cvcenter=study.statistic(y,sq,1)["w"]
            width_rse=100*np.sqrt(full["parts"].sum(0))/cvfull
            smap=D.mean(0)
            C=ballistic+smap
            se_map=D.std(0,ddof=1)/np.sqrt(n)
            se_l2=100*np.linalg.norm(se_map)/np.linalg.norm(C)
            centroid_rse=jackknife_c(D+ballistic,x,n)
            dp=np.vstack([N*(r["score_w"][:,:3]-static_samples[g]["score_w"][:,:3])
                          for g,r in zip(families,rays)])
            delta=dp.mean(0)
            cpower=P0+ref_power+delta
            var_p=dp.var(0,ddof=1)/len(dp)+np.diag(shared_cov)
            sc_rse=100*np.sqrt(var_p[1])/(ref_power[1]+delta[1])
            aperture_rse=100*np.sqrt(var_p[1:])/cpower[1:]
            limit=np.array([5,5,.1,2,1])
            digit=np.array([sc_rse,se_l2,max(centroid_rse),max(width_rse),max(aperture_rse)])
            passed=np.all(digit<=limit)
            need=np.any(digit>.9*limit) and n==3
            if need: updates.append([seed,frame])
            quality.append(dict(seed=seed,frame=frame,t_s=t,mc_groups=n,pass_all=bool(passed),near_gate=bool(need),
                  scatter_R3_RSE_pct=sc_rse,joint_L2_pct=se_l2,cx_SE_px=centroid_rse[0],cy_SE_px=centroid_rse[1],
                  width_x_RSE_pct=width_rse[0],width_y_RSE_pct=width_rse[1],
                  joint_R3_RSE_pct=aperture_rse[0],joint_R055_RSE_pct=aperture_rse[1]))
            for tag,power,pic,wi,core in (
                    ("A",clean["aperture_w"]+ref_power,clean["map_w"]+static_map,*moments_width(a+ref_width)),
                    ("B",P0+ref_power,ballistic+static_map,*moments_width(y+ref_width)),
                    ("C",cpower,C,cvfull,cvcenter)):
                m=study.power_moments(pic,x)[0]
                c=m[1:3]/m[0]
                quantities.append(dict(seed=seed,frame=frame,t_s=t,case=tag,window_W=power[0],
                         R3_W=power[1],R055_W=power[2],cx_m=c[0],cy_m=c[1],
                         full_wx_m=wi[0],full_wy_m=wi[1],center_wx_m=core[0],center_wy_m=core[1]))
            maps.append([ballistic,smap,C])
            records.append(se_map)
            times.append(t)
            counts.append(n)
        if not times:
            continue
        for tag in "ABC":
            subset=[a for a in quantities if a["case"]==tag]
            xy=np.array([[r["cx_m"],r["cy_m"]] for r in subset])
            for col in ("R3_W","R055_W"):
                p=np.array([r[col] for r in subset])
                histories.append(dict(seed=seed,case=tag,aperture=col,frames=len(p),mean_W=p.mean(),
                            std_W=p.std(),scintillation=p.var()/p.mean()**2,
                            centroid_jitter_RMS_m=np.sqrt(np.mean(np.sum((xy-xy.mean(0))**2,axis=1)))))
        validate_cov=counts and len(counts)==100
        if validate_cov:
            count=np.array(counts)
            mc_cov=np.zeros((2,len(count),len(count)))
            for traces in time_groups.values():
                ids=np.array(sorted(traces))-1
                sub=np.stack([traces[k+1] for k in ids])
                for col in range(2):
                    S=np.atleast_2d(np.cov(sub[:,:,col]))/N
                    mc_cov[col][np.ix_(ids,ids)] += S/np.outer(count[ids],count[ids])
            J=np.eye(len(count))-1./len(count)
            for col,key in enumerate(("R3_W","R055_W")):
                ps=[np.array([r[key] for r in quantities if r["case"]==tag]) for tag in "BC"]
                d=ps[1]-ps[0]
                corrected=d.var()-np.trace(J@mc_cov[col])/len(count)
                comparison.append(dict(seed=seed,region=key,physical_proxy_mean_delta_W=d.mean(),
                    measured_DT_variance_W2=d.var(),MC_temporal_variance_W2=np.trace(J@mc_cov[col])/len(count),
                    residual_temporal_variance_W2=corrected,shared_static_power_var_W2=shared_cov[col+1,col+1]))
            archive={"ballistic":np.asarray(maps)[:,0],"dynamic_scatter":np.asarray(maps)[:,1],
                     "joint_dynamic":np.asarray(maps)[:,2],"static_scatter_for_maps":static_map,
                     "ballistic_no_turbulence":clean["map_w"],"joint_SE_W":np.asarray(records),
                     "t_s":np.array(times),"x_m":x,"mc_cov_delta_power_W2":mc_cov,
                     "static_power_cov_W2":shared_cov,"mc_groups":np.array(counts)}
            savemat(OUT/f"序列{seed}_绝对像素功率.mat",archive,do_compression=True)
        stats.extend(quality)
        write_csv(f"序列{seed}_ABC功率与形态.csv",quantities)
        if seed==cfg["wave_seeds"][0]:
            same=cfg["temporal_same_index"]
            same_path=RAW/f"temporal_{seed}_{same:03d}.mat"
            target=(same+1)//2
            if same_path.is_file() and target in pilot:
                r=study.mat(same_path)
                source=data_at(seed,target,cfg)[0]["map_w"]
                np.testing.assert_allclose(r["B"]["map_w"],source,rtol=0,atol=1e-18)
                for ray,(image,ps) in zip(r["rays"],pilot[target]):
                    np.testing.assert_allclose(ray["map_w"],image,rtol=0,atol=1e-18)
                    np.testing.assert_allclose(ray["score_w"][:,:3]*N,ps,rtol=0,atol=1e-18)
                (OUT/"50fps共享时刻核验.json").write_text(json.dumps(
                    {"t_s":r["t"],"three_MC_groups_matched":True},indent=2),encoding="utf-8")
            for f50 in cfg["temporal_mid_indices"]:
                path=RAW/f"temporal_{seed}_{f50:03d}.mat"
                pair=(f50//2,f50//2+1)
                if not path.is_file() or any(k not in pilot for k in pair):
                    continue
                m50=study.mat(path)
                a1, a2=(np.stack([r[0] for r in pilot[f]]) for f in pair)
                o50=np.stack([r["map_w"] for r in m50["rays"]])
                res=o50-(a1+a2)/2
                low_ps, high_ps=(np.vstack([r[1] for r in pilot[f]]) for f in pair)
                p50=np.vstack([r["score_w"][:,:3]*N for r in m50["rays"]])
                contrast=p50-(low_ps+high_ps)/2
                temporal_metrics.append(dict(seed=seed,t_s=m50["t"],frame25_a=pair[0],frame25_b=pair[1],
                    dynamic_scatter_L2_relative_pct=100*np.linalg.norm(res.mean(0))/np.linalg.norm(o50.mean(0)),
                    dynamic_scatter_difference_L2_SE_pct=100*np.linalg.norm(res.std(0,ddof=1)/np.sqrt(len(res)))/np.linalg.norm(o50.mean(0)),
                    R3_delta_nW=1e9*contrast[:,1].mean(),R3_SE_nW=1e9*contrast[:,1].std(ddof=1)/np.sqrt(len(contrast)),
                    R055_delta_nW=1e9*contrast[:,2].mean(),R055_SE_nW=1e9*contrast[:,2].std(ddof=1)/np.sqrt(len(contrast))))
    write_csv("逐帧验收与MC组数.csv",stats)
    write_csv("三工况闪烁与质心.csv",histories)
    write_csv("跨帧协方差与散射差.csv",comparison)
    write_csv("动态散射25及50fps对照.csv",temporal_metrics)
    with (ROOT/"待补帧.csv").open("w",newline="",encoding="utf-8") as handle:
        csv.writer(handle).writerows(updates)
    print(f"Nominal frames: {len(stats)}; all gates passed: {sum(r['pass_all'] for r in stats)}; "
          f"additional-budget frames: {len(updates)}; temporal controls: {len(temporal_metrics)}")


if __name__=="__main__":
    main()




