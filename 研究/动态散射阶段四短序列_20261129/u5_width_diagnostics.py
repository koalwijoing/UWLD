"""Secondary diagnostics of whole-window width uncertainty, without changing the gate."""
from u5_statistics import ROOT, OLD, OUT, mat, save_table
import numpy as np


def values(maps,features):
    return np.einsum("ij,...j->...i",features,maps.reshape(*maps.shape[:-2],-1),optimize=True)


def widths(m,cov):
    total=m[0]
    c=m[1:3]/total
    var=m[3:5]/total-c*c
    assert total>0 and np.all(var>0)
    out=2*np.sqrt(var)
    grad=np.zeros((2,5))
    for k in range(2):
        grad[k,0]=(-m[3+k]/total+2*c[k]*c[k])/total
        grad[k,1+k]=-2*c[k]/total
        grad[k,3+k]=1/total
        grad[k]/=np.sqrt(var[k])
    se=np.sqrt(np.einsum("ij,jk,ik->i",grad,cov,grad))
    return out,se


def mean_cov(a):
    return a.mean(0),np.cov(a,rowvar=False,ddof=1)/len(a)


def run():
    ref=mat(OUT/"静态参考功率和种子图.mat")["reference_seed_maps"]
    static=np.stack([mat(ROOT/"静态基线"/f"matched_{i}.mat")["q"]["map_w"] for i in [656101,656102,656103]])
    rows=[]
    main=lambda v: (100*v[1]/v[0])
    key_high=mat(OLD/"权重与分区"/"各预算原始种子图和标准误.mat")["legacy_768000_g288"]
    high_m={638000:key_high}
    sums=[]
    for seed in [656301,656302,656303]:
        files=sorted((ROOT/"关键帧").glob(f"key_{seed}_*.mat"))
        accum=np.zeros((288,288))
        n=0
        for f in files:
            d=mat(f)
            N=d["batch"]["N"]
            accum+=N*d["r"]["map_w"]
            n+=N
        assert n==256000
        sums.append(accum/n)
    high_m[638001]=np.stack(sums)
    for seed in [638000,638001,638002]:
        for f in range(1,21):
            d=mat(ROOT/"原始帧"/f"wave{seed}_frame{f:03d}.mat")
            B=d["B"]["map_w"]
            x=d["B"]["x_m"]
            X,Y=np.meshgrid(x,x)
            is_outer=np.maximum(abs(X),abs(Y))>.008
            is_core=np.maximum(abs(X),abs(Y))<=.003
            features=np.stack([np.ones_like(X),X,Y,X**2,Y**2]).reshape(5,-1)
            S=np.stack([r["map_w"] for r in d["rays"]])
            b=values(B,features)
            m,c=mean_cov(values(S,features))
            mr,cr=mean_cov(values(ref,features))
            md,cd=mean_cov(values(S-static,features))
            direct=widths(b+m,c)
            cv=widths(b+mr+md,cr+cd)
            core=features*is_core.ravel()
            q,k=mean_cov(values(S,core))
            cen=widths(values(B,core)+q,k)
            m2=values(S,features)[:,4]
            z=values(S,features*is_outer.ravel())[:,4]
            frac=np.var(z,ddof=1)/np.var(m2,ddof=1)
            high_y=np.nan
            if (seed,f) in [(638000,1),(638001,20)]:
                h,hs=mean_cov(values(high_m[seed],features))
                high_y=widths(b+h,hs)[0][1]
            rows.append(dict(wave_seed=seed,frame=f,t_s=d["t"],direct_width_y_m=direct[0][1],
             direct_y_rse_pct=main(direct)[1],cv_width_y_m=cv[0][1],cv_moment_y_rse_pct=main(cv)[1],
             center_direct_width_y_m=cen[0][1],center_direct_y_rse_pct=main(cen)[1],
             high_budget_direct_width_y_m=high_y,
             cv_minus_high_budget_width_y_pct=100*(cv[0][1]-high_y)/high_y,
             outer_y2_variance_over_total=frac))
    save_table("结果/宽度误差溯源与配对矩诊断.csv",rows)
    print("Width diagnostics:",sum(r["cv_moment_y_rse_pct"]<=2 for r in rows),
          "of 60 below 2%, outer y^2 variance ratio median",
          np.median([r["outer_y2_variance_over_total"] for r in rows]))


if __name__=="__main__":
    run()

