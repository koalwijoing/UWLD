"""Use archived key A and newly traced key B rather than rerunning a full movie at high budget."""
from u5_statistics import ROOT, OLD, CV, OUT, mat, save_table, moment, jackknife
import csv
import numpy as np


def row(label, seed, time, N, maps, B, direct, se_power, cpu_s):
    joint=maps+B["map_w"]
    x=B["x_m"]
    fine=moment(joint.mean(0),x)
    _,est=jackknife(joint,x)
    se=maps.std(axis=0,ddof=1)/np.sqrt(3)
    return dict(key=label,wave_seed=seed,t_s=time,N_per_seed=N,cpu_s=cpu_s,
           scatter_R3_W=direct[1],R3_RSE_pct=100*se_power[1]/direct[1],
           scatter_L2_SE_pct=100*np.linalg.norm(se)/np.linalg.norm(maps.mean(0)),
           joint_L2_SE_pct=100*np.linalg.norm(se)/np.linalg.norm(joint.mean(0)),
           centroid_max_SE_px=max(est[:2])/(.024/288),
           width_RSE_max_pct=max(100*est[2:]/fine[2:]),
           joint_R3_RSE_pct=100*se_power[1]/(B["aperture_w"][1]+direct[1]))


def run():
    a=mat(ROOT/"原始帧"/"wave638000_frame001.mat")["B"]
    q=mat(CV/"联合精度"/"wave_638000.mat")["d"]
    np.testing.assert_allclose(a["map_w"],q["ballistic_w"],atol=1e-18)
    nm=mat(OLD/"权重与分区"/"各预算原始种子图和标准误.mat")
    with (OLD/"权重与分区"/"预算区域功率.csv").open(encoding="utf-8-sig") as f:
        powers=[r for r in csv.DictReader(f) if r["family"]=="-1" and r["design"]=="legacy"]
    rows=[]
    for N in [256000,768000]:
        data=[next(r for r in powers if r["region"]==k and int(r["n_per_family"])==N) for k in ["window","R3mm","R055mm"]]
        power=np.array([float(r["mean_w"]) for r in data])
        se=np.array([float(r["mc_se_w"]) for r in data])
        rows.append(row("A archival exact snapshot",638000,0.,N,nm[f"legacy_{N}_g288"],a,power,se,float(data[0]["cpu_s"])))
    maps=[]
    scores=[]
    cpu=0.
    for seed in [656301,656302,656303]:
        files=sorted((ROOT/"关键帧").glob(f"key_{seed}_*.mat"))
        assert len(files)==16
        d=np.zeros((288,288))
        n=0
        s=[]
        for f in files:
            r=mat(f)
            b=r["B"];N=r["batch"]["N"];n+=N
            cpu+=r["batch"]["CPU_s"]
            d+=N*r["r"]["map_w"]
            s.append(r["r"]["score_w"][:,:3]*N)
        assert n==256000
        maps.append(d/n)
        scores.append(np.concatenate(s,axis=0))
    assert abs(mat(ROOT/"原始帧"/"wave638001_frame020.mat")["B"]["map_w"]-b["map_w"]).max()<1e-18
    s=np.vstack(scores)
    power=s.mean(0)
    se=s.std(0,ddof=1)/np.sqrt(len(s))
    rows.append(row("B fresh end snapshot",638001,.76,256000,np.stack(maps),b,power,se,cpu))
    # Estimate the low-budget change at same optical snapshot with independent MC reference.
    q=mat(ROOT/"原始帧"/"wave638001_frame020.mat")
    low=np.vstack([16384*d["score_w"][:,:3] for d in q["rays"]])
    delta=low[:,1].mean()-power[1]
    seDelta=np.hypot(low[:,1].std(ddof=1)/np.sqrt(len(low)),se[1])
    print("Key B 3 mm light-vs-256k point / interval nW:",1e9*np.array([delta,delta-1.96*seDelta,delta+1.96*seDelta]))
    save_table("结果/高低预算关键快照.csv",rows)
    save_table("结果/末帧大预算独立对照.csv",[
        dict(seed=638001,t_s=.76,low_per_seed=16384,high_per_seed=256000,
            scatter_R3_difference_W=delta,lo95_W=delta-1.96*seDelta,hi95_W=delta+1.96*seDelta,
            relative_pct=100*delta/power[1],lo95_pct=100*(delta-1.96*seDelta)/power[1],
            hi95_pct=100*(delta+1.96*seDelta)/power[1])
    ])
    print("PASS archived and fresh key snapshots matched to their original ballistic waves")


if __name__=="__main__":
    run()

