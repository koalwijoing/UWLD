"""Audit the aperture contribution accounting on same-seed paths."""
from collections import defaultdict

import numpy as np
from scipy.stats import norm

from u6_analysis import RAW, csv_to, mat

NAMES=("普通MC","仅首次自由程分层","末段旧提议","末段分区提议",
       "全程分区16步","全程分区32步")
REGIONS=("全窗","3mm","0.55mm")
PAIRS=((0,1),(1,2),(2,3),(3,4),(4,5),(2,4))


def audit():
    metrics=[]; differences=[]; parents=[]; strata=[]
    for j in (1,4,6):
        stack=defaultdict(list)
        handles=[RAW/f"audit_{j}_{group}.mat" for group in range(1,4)]
        if not all(path.is_file() for path in handles):
            continue
        for i,path in enumerate(handles,1):
            b=mat(path)["b"]
            for a,run in enumerate(b):
                assert np.allclose(run["analog_score_w"]+run["conditional_score_w"],run["score_w"],
                                   rtol=2e-14,atol=1e-20)
                if a>1:
                    np.testing.assert_array_equal(run["first_flight_m"],b[1]["first_flight_m"])
                    np.testing.assert_array_equal(run["launch_weight"],b[1]["launch_weight"])
                if a in (2,3,4):
                    np.testing.assert_array_equal(run["status"],b[1]["status"])
                    np.testing.assert_array_equal(run["order"],b[1]["order"])
                    np.testing.assert_array_equal(run["position_m"],b[1]["position_m"])
                for k,region in enumerate(REGIONS):
                    q=run["score_w"][:,k]
                    stack[a,k].extend(8192*q)
                    total=q.sum()
                    order=np.argsort(q)
                    top=order[-1]
                    effective=total**2/np.dot(q,q) if total>0 else np.nan
                    top1=q[order[-int(np.ceil(.01*len(q))):]].sum()
                    metrics.append(dict(snapshot=j,seed_group=i,variant=NAMES[a],region=region,
                      power_W=total,analog_W=run["analog_score_w"][:,k].sum(),
                      conditional_W=run["conditional_score_w"][:,k].sum(),ESS=effective,
                      maxshare=q[top]/total if total>0 else np.nan,
                      top1pct_share=top1/total if total>0 else np.nan,
                      closure=run["closure_rel"],same_exit_count=int(np.sum(run["status"]==b[4]["status"])),
                      same_order_count=int(np.sum(run["order"]==b[4]["order"])),
                      max_position_diff_um=1e6*np.linalg.norm(run["position_m"]-b[4]["position_m"],axis=1).max()))
                    for stratum in np.unique(run["first_stratum"]):
                        mask=run["first_stratum"]==stratum
                        strata.append(dict(snapshot=j,seed_group=i,variant=NAMES[a],region=region,
                            stratum=stratum,parents=int(mask.sum()),first_flight_mean_m=run["first_flight_m"][mask].mean(),
                            launch_weight_mean=run["launch_weight"][mask].mean(),power_W=q[mask].sum()))
                    leaf=run["strongest_conditional"][top,k]
                    parents.append(dict(snapshot=j,seed_group=i,variant=NAMES[a],region=region,
                        parent_no=top+1,score_W=q[top],first_flight_m=run["first_flight_m"][top],
                        first_stratum=run["first_stratum"][top],physical_exit_order=run["order"][top],
                        strongest_conditional_W=leaf[0], mie_density_per_sr=leaf[1],proposal_density_per_sr=leaf[2],
                        conditional_path_m=leaf[3],collision_x_m=leaf[4],collision_y_m=leaf[5],
                        collision_z_m=leaf[6],collision_number=leaf[7]))
        for left,right in PAIRS:
            for k,region in enumerate(REGIONS):
                # Parents are matched within each independent packet group.
                a=np.asarray(stack[left,k]); b=np.asarray(stack[right,k]); delta=b-a
                lhs=a.mean(); rhs=b.mean(); e=delta.std(ddof=1)/np.sqrt(len(delta))
                if e==0 and np.all(delta==0):
                    interpretation="逐父包相等"
                elif e>0:
                    interpretation="普通近似区间剔除零" if abs(delta.mean())>norm.ppf(.975)*e else "近似区间包含零"
                else:
                    interpretation="不可估计"
                q=norm.ppf(.975)*e
                differences.append(dict(snapshot=j,region=region,left=NAMES[left],right=NAMES[right],
                  lower_w=delta.mean()-q,delta_w=delta.mean(),upper_w=delta.mean()+q,relative_pct=100*delta.mean()/lhs,
                  left_W=lhs,right_W=rhs,se_W=e,interpretation=interpretation))
    for name,rows in (("候选估计器贡献与ESS.csv",metrics),("候选估计器配对差.csv",differences),
                      ("候选估计器最大父包.csv",parents),("首次自由程分层贡献.csv",strata)):
        csv_to(name,rows)
    print("Audited groups:",len(metrics)//(6*3))


if __name__=="__main__":
    audit()


