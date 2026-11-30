"""Analyze phase-four MATLAB snapshots, with independent reference and paired MC covariance."""
from pathlib import Path
import argparse
import csv
import json
import numpy as np
from scipy.io import loadmat, savemat
from scipy.stats import norm, t as students_t

ROOT=Path(__file__).resolve().parent
OLD=ROOT.parent/"动态散射阶段三预算补充_20261129"
CV=ROOT.parent/"动态散射估计器与应用验收_20261129"
OUT=ROOT/"结果"
RADII=("window","R3mm","R055mm")
DX=.024/288


def mat(f):
    return loadmat(f,simplify_cells=True)


def save_table(path,rows):
    assert rows
    with (ROOT/path).open("w",encoding="utf-8-sig",newline="") as f:
        w=csv.DictWriter(f,fieldnames=rows[0])
        w.writeheader()
        w.writerows(rows)


def moment(a,x):
    X,Y=np.meshgrid(x,x)
    v=a.sum()
    cx=(X*a).sum()/v
    cy=(Y*a).sum()/v
    return np.array([cx,cy,2*np.sqrt((a*(X-cx)**2).sum()/v),2*np.sqrt((a*(Y-cy)**2).sum()/v)])


def jackknife(maps,x):
    m=moment(maps.mean(0),x)
    r=np.stack([moment(np.delete(maps,i,axis=0).mean(0),x) for i in range(len(maps))])
    return m,np.sqrt((len(maps)-1)/len(maps)*np.square(r-r.mean(0)).sum(0))


def large_bank(directory,patterns):
    family_maps=[]; sums=np.zeros(3); squares=np.zeros(3)
    n=0; family_means=[]
    for pattern in patterns:
        files=sorted(directory.glob(pattern))
        assert len(files)>=47,pattern
        d=np.zeros((288,288));k=0;family_score=np.zeros(3)
        for f in files:
            a=mat(f); p=a["batch"]; r=a["r"]
            N=int(p["N"])
            assert abs(r["closure_rel"])<1e-10
            assert abs(r["map_w"].sum()-r["score_w"][:,0].sum())<1e-17
            scored=r["score_w"][:,:3]*N
            family_score+=scored.sum(0)
            squares+=np.square(scored).sum(0)
            d+=N*r["map_w"]; k+=N
        assert k==768000
        sums+=family_score;n+=k;family_maps.append(d/k);family_means.append(family_score/k)
    var=(squares-sums*sums/n)/(n-1)
    return np.stack(family_maps),sums/n,np.sqrt(var/n),n,np.stack(family_means)


def static_inputs():
    maps,power,se,n,m=large_bank(CV/"正式配对",[f"family{k}_*.mat" for k in (653101,653102,653103)])
    mx,px,sex,nx,meansx=large_bank(CV/"静态参考",[f"ref_{k}_*.mat" for k in (655101,655102,655103)])
    truth=[]
    for j,region in enumerate(RADII):
        d=px[j]-power[j]
        ss=np.hypot(sex[j],se[j])
        truth.append(dict(region=region,legacy_N=n,region_all_N=nx,legacy_W=power[j],region_all_W=px[j],
                          relative_pct=100*d/power[j],lo95_pct=100*(d-1.96*ss)/power[j],hi95_pct=100*(d+1.96*ss)/power[j],
                          legacy_seed_min_W=m[:,j].min(),legacy_seed_max_W=m[:,j].max(),
                          all_seed_min_W=meansx[:,j].min(),all_seed_max_W=meansx[:,j].max()))
    save_table("结果/静态独立两估计器补查.csv",truth)
    s=[mat(ROOT/"静态基线"/f"matched_{seed}.mat")["q"] for seed in [656101,656102,656103]]
    c=mat(ROOT/"静态基线"/"无湍流弹道.mat")["cleanBallistic"]
    savemat(OUT/"静态参考功率和种子图.mat",dict(reference_seed_maps=maps,reference_power_W=power,
                                                   reference_power_SE_W=se,reference_seed_power_W=m,
                                                   all_region_static_maps=mx,all_region_power_W=px,
                                                   all_region_power_SE_W=sex),do_compression=True)
    return maps,power,se,s,c


def stats_frame(wave,frame,run,matched,ref_map,ref_power,ref_se,calc_tw,corrected):
    B=run["B"]["map_w"]
    ap=run["B"]["aperture_w"]
    x=run["B"]["x_m"]
    rays=run["rays"]
    N=int(run["p"]["packets"])
    assert len(rays)==3
    S=np.stack([r["map_w"] for r in rays])
    cp=sum(np.atleast_1d(run["CPU_s"]))
    for m,s in zip(rays,matched):
        np.testing.assert_array_equal(m["first_flight_m"],s["first_flight_m"])
        np.testing.assert_array_equal(m["launch_weight"],s["launch_weight"])
        assert abs(m["closure_rel"])<1e-10
        assert abs(m["score_w"][:,0].sum()-m["map_w"].sum())<1e-16
    D=np.vstack([N*r["score_w"][:,:3] for r in rays])
    delta=np.vstack([N*(r["score_w"][:,:3]-s["score_w"][:,:3]) for r,s in zip(rays,matched)])
    direct=D.mean(0)
    direct_se=D.std(0,ddof=1)/np.sqrt(len(D))
    dp=delta.mean(0)
    de=delta.std(0,ddof=1)/np.sqrt(len(delta))
    cv=ref_power+dp
    se=np.hypot(de,ref_se)
    Rmap=ref_map.mean(0)
    C=B+S
    meanS=S.mean(0)
    meanC=C.mean(0)
    centered,cent_se=jackknife(C,x)
    se_map=S.std(0,ddof=1)/np.sqrt(len(rays))
    scatter_l2=100*np.linalg.norm(se_map)/np.linalg.norm(meanS)
    joint_l2=100*np.linalg.norm(se_map)/np.linalg.norm(meanC)
    res=dict(wave_seed=wave,frame=frame,t_s=run["t"],parents_per_seed=N,mc_seed_count=len(rays),CPU_s=cp,
        r3_scatter_cv_W=cv[1],r3_scatter_cv_RSE_pct=100*se[1]/cv[1],r3_scatter_cv_SE_W=se[1],
        r3_scatter_direct_W=direct[1],r3_scatter_direct_RSE_pct=100*direct_se[1]/direct[1],
        r055_scatter_cv_W=cv[2],r055_scatter_cv_RSE_pct=100*se[2]/cv[2],
        joint_L2_pct=joint_l2,scatter_L2_pct=scatter_l2,centroid_x_px=centered[0]/DX,centroid_y_px=centered[1]/DX,
        centroid_x_SE_px=cent_se[0]/DX,centroid_y_SE_px=cent_se[1]/DX,
        width_x_m=centered[2],width_y_m=centered[3],width_x_RSE_pct=100*cent_se[2]/centered[2],
        width_y_RSE_pct=100*cent_se[3]/centered[3],joint_R3_W=cv[1]+ap[1],joint_R055_W=cv[2]+ap[2],
        joint_R3_RSE_pct=100*se[1]/(cv[1]+ap[1]),joint_R055_RSE_pct=100*se[2]/(cv[2]+ap[2]),
        C_minus_B_R3_W=dp[1],C_minus_B_R055_W=dp[2],C_minus_B_R3_SE_W=de[1],C_minus_B_R055_SE_W=de[2],
        direct_scatter_map_power_W=meanS.sum(),cv_scatter_window_W=cv[0],ref_window_W=ref_power[0],
        C_minus_B_joint_map_L2_pct=100*np.linalg.norm(meanS-Rmap)/np.linalg.norm(B+Rmap))
    for region,mask in (("center",np.maximum(abs(x[:,None]),abs(x[None,:]))<=.003),
                        ("outer",np.maximum(abs(x[:,None]),abs(x[None,:]))>.008)):
        res["joint_L2_"+region+"_pct"]=100*np.linalg.norm(se_map[mask])/np.linalg.norm(meanC[mask])
    gates=dict(r3_power_pass=res["r3_scatter_cv_RSE_pct"]<=5,
       joint_L2_pass=joint_l2<=5,centroid_pass=max(cent_se[:2])/DX<=.1,
       width_pass=max(res["width_x_RSE_pct"],res["width_y_RSE_pct"])<=2,
       joint_power_pass=max(res["joint_R3_RSE_pct"],res["joint_R055_RSE_pct"])<=1)
    res.update(gates);res["all_numeric_gates"]=all(gates.values())
    for tag,joint,apower in [("A",calc_tw["A"],calc_tw["A_pow"]),("B",B+Rmap,ap+ref_power),("C",meanC,ap+cv)]:
        c=moment(joint,x)
        corrected.append(dict(wave_seed=wave,frame=frame,t_s=run["t"],case=tag,
              window_power_W=apower[0],power_R3_W=apower[1],power_R055_W=apower[2],
              cx_m=c[0],cy_m=c[1],wx_m=c[2],wy_m=c[3]))
    return res, delta[:,1:], [B,meanS,meanC,B+Rmap,se_map]


def series_checks(all_cases, covariance, rows):
    bands=[]; times=[]
    for wave, covs in covariance.items():
        selected=[r for r in rows if r["wave_seed"]==wave]
        total=len(selected)
        H=np.eye(total)-np.ones((total,total))/total
        for j,label in enumerate(RADII[1:]):
            cov=covs[j]
            di=np.sqrt(np.diag(cov))
            cor=cov/di[:,None]/di[None,:]
            lag1=np.diag(cor,1)
            dif=np.array([r["C_minus_B_"+("R3" if j==0 else "R055")+"_W"] for r in selected])
            variance=float(np.var(dif))
            noise_term=float(np.trace(H@cov)/total)
            # rank-one common reference cancels when subtracting each sequence mean.
            bands.append(dict(wave_seed=wave,region=label,MC_cov_lag1_median=np.median(lag1),
                MC_cov_lag1_min=np.min(lag1),MC_cov_lag1_max=np.max(lag1),
                observed_dispersion_W2=variance,estimated_MC_dispersion_W2=noise_term,
                noise_subtracted_dispersion_W2=variance-noise_term))
        for case in "ABC":
            q=[r for r in all_cases if r["wave_seed"]==wave and r["case"]==case]
            xy=np.array([[r["cx_m"],r["cy_m"]] for r in q])
            for j,region in enumerate(("R3","R055")):
                a=np.array([r[f"power_{region}_W"] for r in q])
                ac=np.var(a)
                cov_element=covs[j]
                normalized_power_MC=0 if case!="C" else np.trace(H@cov_element)/total/np.mean(a)**2
                lag_one=np.corrcoef(a[:-1],a[1:])[0,1] if np.max(a)>np.min(a) else np.nan
                times.append(dict(wave_seed=wave,case=case,region=region,frames=total,
                     mean_W=np.mean(a),scintillation_index=np.var(a)/np.mean(a)**2,
                     estimated_MC_scintillation=normalized_power_MC,
                     autocorrelation_lag_1=lag_one,centroid_jitter_RMS_m=np.sqrt(np.square(xy-xy.mean(0)).sum(1).mean()),
                     width_x_m=np.mean([r["wx_m"] for r in q]),width_y_m=np.mean([r["wy_m"] for r in q])))
    save_table("结果/跨帧MC误差与时间波动.csv",bands)
    save_table("结果/ABC时序闪烁与质心统计.csv",times)


def temporal_check(B,x):
    b50=mat(ROOT/"关键帧"/"弹道50fps共享相位.mat")["ballistic"]
    np.testing.assert_allclose(B,b50[:,:,::2],atol=1e-18)
    middles=b50[:,:,1::2]
    interpolation=(B[:,:,1:]+B[:,:,:-1])*.5
    diff=middles-interpolation
    stats=[]
    for j in range(middles.shape[2]):
        c1=moment(middles[:,:,j],x)
        c2=moment(interpolation[:,:,j],x)
        stats.append(dict(t_s=(2*j+1)/50,wave_seed=638000,
            l2_relative_error_pct=100*np.linalg.norm(diff[:,:,j])/np.linalg.norm(middles[:,:,j]),
            centroid_difference_px=np.linalg.norm(c1[:2]-c2[:2])/DX,
            width_relative_difference_pct=100*np.max(abs((c1[2:]-c2[2:])/c1[2:]))))
    save_table("结果/25和50fps相位连续性.csv",stats)


def assemble():
    R,ref,se,matched,c=static_inputs()
    seeds=[638000,638001,638002]
    nframes=20
    whole=np.zeros((5,288,288,nframes,len(seeds)))
    rows=[]; all_cases=[]; noise={}
    A=c["map_w"]+R.mean(0)
    independent=dict(A=A,A_pow=c["aperture_w"]+ref)
    for k,s in enumerate(seeds):
        sequence=[]
        for f in range(1,nframes+1):
            run=mat(ROOT/"原始帧"/f"wave{s}_frame{f:03d}.mat")
            row,delta,maps=stats_frame(s,f,run,matched,R,ref,se,independent,all_cases)
            rows.append(row);sequence.append(delta)
            whole[:,:,:,f-1,k]=maps
        d=np.stack(sequence,axis=1)
        noise[s]=np.stack([np.cov(d[:,:,i],rowvar=False)/len(d) for i in range(2)])
    x=run["B"]["x_m"]
    save_table("结果/60帧精度与功率.csv",rows)
    save_table("结果/ABC逐帧功率与形态.csv",all_cases)
    series_checks(all_cases,noise,rows)
    temporal_check(whole[0,:,:,:,0],x)
    cutoff=norm.ppf(1-.05/(2*len(rows)))
    crossing=[]
    for r in rows:
        d,se_r=r["C_minus_B_R3_W"],r["C_minus_B_R3_SE_W"]
        crossing.append(dict(seed=r["wave_seed"],frame=r["frame"],t_s=r["t_s"],difference_nW=d*1e9,
             SE_nW=se_r*1e9,approx95_lo_nW=(d-1.96*se_r)*1e9,approx95_hi_nW=(d+1.96*se_r)*1e9,
             simultaneous_lo_nW=(d-cutoff*se_r)*1e9,simultaneous_hi_nW=(d+cutoff*se_r)*1e9,
             simultaneous_resolved=bool(abs(d)>cutoff*se_r)))
    save_table("结果/C与B的3mm差额.csv",crossing)
    savemat(OUT/"连续光场与统计.mat",dict(ballistic=whole[0],scatter=whole[1],Cmap=whole[2],Bmap=whole[3],
            joint_SE_W=whole[4],Amap=A,ballistic_clean=c["map_w"],static_scatter=R.mean(0),x_m=x,
            wave_seeds=seeds,t_s=np.arange(nframes)/25,MC_power_delta_cov_W2=np.stack(list(noise.values()))),
            do_compression=True)
    gate=dict(frame_count=len(rows),pass_frames=sum(r["all_numeric_gates"] for r in rows),
              simultaneous_resolved3mm_count=sum(q["simultaneous_resolved"] for q in crossing))
    (OUT/"20帧验收.json").write_text(json.dumps(gate,indent=2),encoding="utf-8")
    print(gate)
    return gate


if __name__=="__main__":
    assemble()

