"""Verify 256k and 768k control pairs using the original dynamic parent blocks."""
from u4_analysis import ROOT, OLD, REGIONS, readmat, write_csv, rebin, masks, stats_maps
import csv
import numpy as np
from scipy.io import savemat


def main():
    D="dynamic"; S="static"
    checkpoints=(256000,768000)
    groups={n:[] for n in checkpoints}
    for seed in (653101,653102,653103):
        files=sorted((ROOT/"正式配对").glob(f"family{seed}_block*.mat"))
        assert len(files)==48
        n=0; sums_d=[]; sums_s=[]
        map_d=np.zeros((288,288)); map_s=map_d.copy()
        cost_d=0.;cost_s=0.
        for f in files:
            ss=readmat(f)
            ds=readmat(OLD/"原始分批"/f.name)
            r=ss["r"]; d=ds["result"]; b=ss["batch"]
            assert b["seed"]==ds["batch"]["seed"] and b["N"]==ds["batch"]["N"] and b["start"]==n
            np.testing.assert_array_equal(r["first_flight_m"],d["first_flight_m"])
            np.testing.assert_array_equal(r["launch_weight"],d["launch_weight"])
            N=b["N"]; n+=N
            cost_d+=b["CPU_s"]; cost_s+=b["static_cpu_s"]
            map_d+=d["map_w"]*N; map_s+=r["map_w"]*N
            sums_d.append(d["score_w"]*N); sums_s.append(r["score_w"]*N)
            if n in checkpoints:
                groups[n].append({D:map_d.copy()/n,S:map_s.copy()/n,"pD":np.vstack(sums_d),
                                  "pS":np.vstack(sums_s),"cost_d":cost_d,"cost_s":cost_s})
    ref=readmat(ROOT/"配对差分"/"独立参考与带符号差分.mat")["reference"]
    p_ref={}
    for r in csv.DictReader((ROOT/"配对差分"/"控制变量接收功率.csv").open(encoding="utf-8-sig")):
        if int(r["budget_per_seed"])==65536:
            p_ref[r["region"]]=(float(r["static_ref_w"]),float(r["ref_se_w"]))
    archive={}
    records=[]
    rows=[]
    for n, g in groups.items():
        a=np.stack([r[D] for r in g]);b=np.stack([r[S] for r in g])
        pa=np.vstack([r["pD"] for r in g]);pb=np.vstack([r["pS"] for r in g])
        dc=sum(r["cost_d"] for r in g);sc=sum(r["cost_s"] for r in g)
        for size in [96,144,288]:
            A,B,R=(rebin(x,size) for x in (a,b,ref))
            delta=A-B
            cv=R.mean(0)+delta.mean(0)
            k=f"N{n}_{size}"
            archive[k+"_delta"]=delta
            archive[k+"_CV"]=cv
            for area,mask in masks(size).items():
                ma,sa=stats_maps(A,mask)
                _,sb=stats_maps(B,mask)
                _,sr=stats_maps(R,mask)
                _,sd=stats_maps(delta,mask)
                se=np.hypot(sd,sr)
                rows.append(dict(N_per_seed=n,grid=size,region=area,direct_RSE_pct=100*sa/ma,
                    cv_RSE_pct=100*se/np.linalg.norm(cv[mask]),covariance_correlation=(sa**2+sb**2-sd**2)/(2*sa*sb),
                    cv_SE_ratio_to_direct=se/sa,relative_CPU_efficiency_excluding_ref=(sa/se)**2*dc/(dc+sc),
                    direct_cpu_s=dc,static_pairs_cpu_s=sc,negative_corrected_pixels=int((cv[mask]<0).sum())))
        for j,k in enumerate(REGIONS):
            y,z=pa[:,j],pb[:,j]
            q=y-z
            mu,rs=p_ref[k]
            cv=mu+q.mean()
            se_direct=y.std(ddof=1)/np.sqrt(len(y))
            se_cv=np.hypot(q.std(ddof=1)/np.sqrt(len(q)),rs)
            diff=mu-z.mean()
            diff_se=np.hypot(z.std(ddof=1)/np.sqrt(len(z)),rs)
            ci=(diff+np.array([-1,1])*1.96*diff_se)/y.mean()*100
            records.append(dict(N_per_seed=n,region=k,direct_w=y.mean(),cv_w=cv,
                paired_diff_w=q.mean(),paired_rho=np.corrcoef(y,z)[0,1],direct_se_w=se_direct,cv_se_w=se_cv,
                direct_RSE_pct=100*se_direct/y.mean(),cv_RSE_pct=100*se_cv/cv,
                cv_minus_direct_lo95_pct=ci[0],cv_minus_direct_hi95_pct=ci[1],
                efficiency_excluding_ref=(se_direct/se_cv)**2*dc/(dc+sc),paired_eval_cpu_s=dc+sc))
    write_csv("正式配对/正式预算差分空间精度.csv",rows)
    write_csv("正式配对/正式预算差分圆孔功率.csv",records)
    savemat(ROOT/"正式配对"/"带符号差分与修正图.mat",archive,do_compression=True)
    print("PASS all 144 archived dynamic and static blocks matched by seed and first path")


if __name__=="__main__":
    main()

