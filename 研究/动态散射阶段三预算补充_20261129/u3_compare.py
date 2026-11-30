"""Replay comparisons from the same parent IDs, with independent seed families."""
from pathlib import Path
import numpy as np
from scipy.io import loadmat
from u3_review import ROOT, REGIONS, csv_write, load_run


def compare(a, b, source, case, baseline):
    assert a.shape == b.shape
    records = []
    d = b-a
    for j, name in enumerate(REGIONS):
        ref = a[:, j].mean()
        diff = d[:, j].mean()
        dr = diff/ref
        influence = (d[:, j]-dr*a[:, j])/ref
        se = influence.std(ddof=1)/np.sqrt(len(a))
        m2 = (d[:, j]**2).sum()
        ess = np.abs(d[:, j]).sum()**2/m2 if m2 else 0.
        base_rse = a[:, j].std(ddof=1)/np.sqrt(len(a))/ref
        lower, upper = dr-1.96*se, dr+1.96*se
        records.append(dict(source=source, baseline=baseline, candidate=case, region=name, parents=len(a),
                            base_power_w=ref, candidate_power_w=b[:, j].mean(), base_rse_pct=100*base_rse,
                            difference_nw=1e9*diff, difference_pct=100*dr, difference_ess=ess,
                            lo95_pct=100*lower if ess>=10 else np.nan,
                            hi95_pct=100*upper if ess>=10 else np.nan,
                            pass_local_5pct=bool(ess>=10 and base_rse<=.10 and lower>=-.05 and upper<=.05)))
    return records


def equal_trajectory(a, b):
    for f in ("first_flight_m","first_stratum","launch_weight","position_m","order","status"):
        np.testing.assert_array_equal(a[f],b[f])


def region_check():
    result = []
    for design in ("region60","region_all"):
        aa, bb = [], []
        for family in [653101,653102,653103]:
            for block in [1,2]:
                ref=ROOT/"原始分批"/f"family{family}_block{block:03d}.mat"
                alt=ROOT/"权重与分区"/f"{design}_{family}_block{block:03d}.mat"
                a, ra=load_run(ref)
                b, rb=load_run(alt)
                assert ra["seed"]==rb["seed"] and ra["N"]==rb["N"]
                equal_trajectory(a,b)
                aa.append(a["score_w"]*ra["N"])
                bb.append(b["score_w"]*rb["N"])
        result+=compare(np.vstack(aa),np.vstack(bb),"angular proposal",design,"legacy")
    csv_write("权重与分区/等父历史方向配对.csv",result)
    print("PASS equal parent transport in matched proposal pilot")


def independent_large_check():
    """Exclude the six parent chunks shared with each proposal pilot."""
    aa = []
    bb = []
    for family in (653101,653102,653103):
        for f in sorted((ROOT/"原始分批").glob(f"family{family}_block*.mat"))[2:]:
            r,b=load_run(f)
            assert b["start"]>=32768
            aa.append(r["score_w"]*b["N"])
        for f in sorted((ROOT/"权重与分区").glob(f"region_all_{family}_block*.mat")):
            r,b=load_run(f)
            bb.append(r["score_w"]*b["N"])
    a,b=np.vstack(aa),np.vstack(bb)
    out=[]
    for j,name in enumerate(REGIONS):
        mu,nu=a[:,j].mean(),b[:,j].mean()
        se=np.hypot(a[:,j].std(ddof=1)/np.sqrt(len(a)),b[:,j].std(ddof=1)/np.sqrt(len(b)))
        out.append(dict(region=name,reference_N=len(a),candidate_N=len(b),
                        reference_w=mu,candidate_w=nu,difference_w=nu-mu,independent_se_w=se,
                        lo95_w=nu-mu-1.96*se,hi95_w=nu-mu+1.96*se,z=(nu-mu)/se))
    csv_write("权重与分区/全程分区与独立高预算参考.csv",out)
    print("PASS disjoint high-budget parent reference comparison written")

def trace_data(name):
    rows = []
    ids = []
    for f in sorted((ROOT/"代理场配对").glob(name+"_*.mat")):
        r,b=load_run(f)
        assert abs(r["closure_rel"])<1e-10
        assert abs(r["map_w"].sum()-r["score_w"][:,0].sum())<1e-16
        rows.append(r["score_w"]*b["N"])
        ids.append((b["family"],b["block"],b["seed"],b["N"]))
    assert len(rows)==6, f"required six blocks for {name}"
    return np.vstack(rows),ids


def medium_check():
    cases = [("native24","joined24"),("joined24","joined48"),("joined48","joined96"),
             ("joined48","beta44_48"),("joined48","beta43_48")]
    table = []
    for base,variant in cases:
        a, ai = trace_data(base)
        b, bi = trace_data(variant)
        assert ai==bi
        table+=compare(a,b,"stage3 add-on",variant,base)
    csv_write("代理场配对/增加预算后配对区间.csv",table)
    print("PASS 36 medium blocks; 3 mm local equivalence:",
          sum(t["pass_local_5pct"] for t in table if t["region"]=="R3mm"),"/5")


if __name__=="__main__":
    region_check()
    independent_large_check()
    medium_check()

