"""Diagnose finite-sampling variance from ordinary receivers and conditional candidates."""
import json

import numpy as np
from scipy.stats import t

from p6_analysis import ROOT,CONFIG,coarse,load,write


def diagnostic():
    extra=json.loads((ROOT/"增补取样诊断协议.json").read_text(encoding="utf-8"))
    seed=int(extra["wave_seed"])
    groups=extra["mc_seeds"]
    wave=load(f"wave_{seed}_001.mat")
    x=wave["x_m"].reshape(144,2).mean(1)
    r=np.maximum(abs(x[:,None]),abs(x[None,:]))
    grids={"全窗":np.ones_like(r,dtype=bool),"中心方区":r<=.003,"外围方区":r>.008}
    compare=[]
    terms=[]
    for depth in [extra["reference_depth_m"], *extra["candidates_m"]]:
        if depth==extra["reference_depth_m"]:
            sample=[load(f"legacy_{seed}_001_{i}.mat") for i in groups]
        else:
            sample=[load(f"depth_{round(depth*100):03d}_{i}.mat") for i in groups]
        a=np.stack([coarse(row["map_w"]) for row in sample])
        power=np.stack([row["score_w"].sum(0) for row in sample])
        if depth==extra["reference_depth_m"]:
            p0=power
        deltas=power-p0
        rse=power.std(0,ddof=1)/np.sqrt(len(power))/power.mean(0)
        intervals=t.ppf(.975,len(power)-1)*deltas.std(0,ddof=1)/np.sqrt(len(power))
        half=wave["p"]["window_m"]/2
        analog=[]
        conditional=[]
        for f in sample:
            e=f["events"]; e=e[e[:,18]>0]
            pair=[]
            for kind in (1,2):
                q=e[e[:,2]==kind]
                pair.append(np.histogram2d(q[:,5],q[:,4],bins=144,range=[[-half,half],[-half,half]],
                                           weights=q[:,17])[0])
            analog.append(pair[0]); conditional.append(pair[1])
        A=np.stack(analog); B=np.stack(conditional)
        np.testing.assert_allclose(A+B,a,rtol=1e-10,atol=1e-16)
        for name,mask in grids.items():
            P=a[:,mask]
            Va=np.var(A[:,mask],axis=0,ddof=1).sum()
            Vb=np.var(B[:,mask],axis=0,ddof=1).sum()
            V=np.var(P,axis=0,ddof=1).sum()
            terms.append(dict(depth_m=depth,region=name,analog_power_share=A[:,mask].mean(0).sum()/P.mean(0).sum(),
                   analog_variance_over_total=Va/V,conditional_variance_over_total=Vb/V,
                   covariance_twice_over_total=(V-Va-Vb)/V,
                   relative_L2_pct=100*np.sqrt(V/len(P))/np.linalg.norm(P.mean(0))))
        for j,k in enumerate(("全窗口","R3mm","R055mm")):
            m=p0[:,j].mean()
            lo=(deltas[:,j].mean()-intervals[j])/m*100
            hi=(deltas[:,j].mean()+intervals[j])/m*100
            compare.append(dict(depth_m=depth,region=k,mean_W=power[:,j].mean(),rse_pct=100*rse[j],
                paired_difference_pct=deltas[:,j].mean()/m*100,lo95_pct=lo,hi95_pct=hi,
                within_5pct=bool(lo>=-5 and hi<=5),cpu_s=sum(q["cpu_s"] for q in sample)))
    write("末段覆盖与方差分解.csv",terms)
    write("末段覆盖功率配对.csv",compare)


if __name__=="__main__":
    diagnostic()

