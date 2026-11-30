"""Independently validate full-depth proposal using fresh parent seeds."""
import numpy as np
from u3_review import ROOT, REGIONS, csv_write, load_run


def scores(paths):
    rows = []
    for path in paths:
        r,b=load_run(path)
        assert abs(r["closure_rel"])<1e-10
        rows.append(r["score_w"]*b["N"])
    return np.vstack(rows)


def main():
    groups = (653101,653102,653103)
    baseline = [p for f in groups for p in sorted((ROOT/"原始分批").glob(f"family{f}_block*.mat"))[2:]]
    candidate = sorted((ROOT/"权重与分区").glob("region_all_*.mat"))
    confirm = sorted((ROOT/"权重与分区").glob("region_confirm_*.mat"))
    assert len(candidate)==6 and len(confirm)==3
    a,b,c=scores(baseline),scores(candidate),scores(confirm)
    data=[]
    for cohort, x in [("initial_32768x3",b),("fresh_16384x3",c),("combined_independent",np.vstack((b,c)))]:
        for j,name in enumerate(REGIONS):
            ma,mx=a[:,j].mean(),x[:,j].mean()
            se=np.hypot(a[:,j].std(ddof=1)/np.sqrt(len(a)),x[:,j].std(ddof=1)/np.sqrt(len(x)))
            data.append(dict(cohort=cohort,region=name,raw_candidate_n=len(x),reference_n=len(a),
                             reference_w=ma,candidate_w=mx,relative_pct=100*(mx-ma)/ma,
                             independent_se_w=se,lo95_w=mx-ma-1.96*se,hi95_w=mx-ma+1.96*se,
                             z=(mx-ma)/se))
    csv_write("权重与分区/追加种子确认.csv",data)
    print("PASS disjoint initial, confirmation and reference parent cohorts")


if __name__=="__main__":
    main()

