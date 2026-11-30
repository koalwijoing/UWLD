"""Read-only block-level reanalysis of the original -2.11% aperture discrepancy."""
from collections import defaultdict
import re

import numpy as np
from scipy.stats import t as student

from u6_analysis import ROOT, csv_to, mat

HISTORY=ROOT.parent/"动态散射阶段三预算补充_20261129"
PRIOR=ROOT.parent/"动态散射估计器与应用验收_20261129"
REGIONS=("全窗","3mm","0.55mm")


def collect(archive, group):
    filename=archive.stem
    m=re.match(r"^(.*?\d+)(?:_block|_)(\d+)$",filename)
    family=m.group(1) if m else filename
    d=mat(archive)
    r=d["r"] if "r" in d else d["result"]
    n=int(d["batch"]["N"])
    strata=r["first_stratum"].astype(int)
    q=np.array([.70,.15,.10,.05])
    z=np.array([0,4.85,4.98,5.02,np.inf])
    expected=np.exp(-.5*z[:-1])*(-np.expm1(-.5*np.diff(z)))/q
    np.testing.assert_allclose(r["launch_weight"],expected[strata-1],atol=2e-15)
    np.testing.assert_allclose(r["score_w"],r["analog_score_w"]+r["conditional_score_w"],atol=1e-20)
    stats=[]
    for i,k in enumerate(REGIONS):
        samples=r["score_w"][:,i]
        total=samples.sum()
        stats.append(dict(cohort=group,family=family,region=k,parents=n,block_power_W=total,
                          ordinary_W=r["analog_score_w"][:,i].sum(),conditional_W=r["conditional_score_w"][:,i].sum(),
                          stratum1_W=samples[strata==1].sum(),stratum2_W=samples[strata==2].sum(),
                          stratum3_W=samples[strata==3].sum(),stratum4_W=samples[strata==4].sum(),
                          max_parent_W=samples.max(),ESS=total**2/np.dot(samples,samples) if total>0 else np.nan))
    return stats


def estimate(rows):
    n=np.array([r["parents"] for r in rows],float)
    v=np.array([r["block_power_W"] for r in rows])
    mean=np.dot(n,v)/n.sum()
    se=np.sqrt(len(n)/(len(n)-1)*np.square(n*(v-mean)).sum())/n.sum()
    return mean,se,len(n)-1


def compare(a,b):
    p,sa,da=estimate(a)
    q,sb,db=estimate(b)
    change=q/p-1
    variance=np.array([sb**2/p**2,q*q*sa*sa/p**4])
    df=variance.sum()**2/np.sum(variance**2/np.array([db,da]))
    half=student.ppf(.975,df)*np.sqrt(variance.sum())
    return np.array([change,change-half,change+half])*100


def main():
    pools=defaultdict(list)
    for seed in [653101,653102,653103]:
        pools["末段参考"].extend(sorted((HISTORY/"原始分批").glob(f"family{seed}_block*.mat"))[2:])
    for pat in ("region_all_*.mat","region_confirm_*.mat"):
        pools["原全程候选"]+=sorted((HISTORY/"权重与分区").glob(pat))
    pools["追加全程候选"]=list(sorted((PRIOR/"偏差审查").glob("confirm_*.mat")))
    data=[r for name,paths in pools.items() for path in paths for r in collect(path,name)]
    csv_to("历史候选偏差逐块复核.csv",data)
    results=[]
    for region in REGIONS:
        marg=[r for r in data if r["region"]==region]
        a=[r for r in marg if r["cohort"]=="末段参考"]
        pool=[[r for r in marg if r["cohort"]==c] for c in ("原全程候选","追加全程候选")]
        for name,b in zip(("原全程候选","追加全程候选","合并全程候选"),(*pool,pool[0]+pool[1])):
            point,lo,hi=compare(a,b)
            families=set(r["family"] for r in b)
            influence=[compare(a,[r for r in b if r["family"]!=family])[0] for family in families]
            results.append(dict(cohort=name,region=region,blocks_reference=len(a),blocks_candidate=len(b),
                                families_candidate=len(families),relative_pct=point,block_lo95_pct=lo,
                                block_hi95_pct=hi,leave_one_family_min_pct=min(influence),
                                leave_one_family_max_pct=max(influence),
                                smallest_candidate_block_ess=min(r["ESS"] for r in b)))
    csv_to("历史候选偏差分块区间.csv",results)
    print("Independent raw archival blocks:",len(data)//3)


if __name__=="__main__":
    main()

