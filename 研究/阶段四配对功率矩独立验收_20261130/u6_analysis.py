"""Independent-group inference on MATLAB's frozen full-window power moments."""
from dataclasses import dataclass
import csv
import json
from pathlib import Path

import numpy as np
from scipy.io import loadmat, savemat
from scipy.stats import t as student

ROOT = Path(__file__).resolve().parent
RAW = ROOT / "原始"
OUT = ROOT / "结果"
PROTOCOL = json.loads((ROOT/"冻结协议.json").read_text(encoding="utf-8"))
OLD = ROOT.parent / "动态散射阶段四短序列_20261129" / "结果"


def mat(file):
    return loadmat(file, simplify_cells=True)


def csv_to(file, rows):
    if rows:
        with (OUT/file).open("w", newline="", encoding="utf-8-sig") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)


def power_moments(image, x):
    X, Y = np.meshgrid(x, x)
    core = np.maximum(abs(X), abs(Y)) <= .003
    weighted = image[None] * np.stack((np.ones_like(X), X, Y, X**2, Y**2, X*Y))
    return np.stack((weighted.sum((1,2)), weighted[:,core].sum(1)))


def widths(m):
    power = m[0]
    if not power > 0:
        raise ValueError("Nonpositive zeroth moment.")
    c = m[1:3] / power
    square = m[3:5] / power - c*c
    if not np.all(square>0):
        raise ValueError("Nonpositive central moment.")
    g = np.zeros((2, 6))
    for i in range(2):
        g[i, 0] = (-m[3+i]/power + 2*c[i]**2)/power
        g[i, 1+i] = -2*c[i]/power
        g[i, 3+i] = 1/power
    return 2*np.sqrt(square), g/np.sqrt(square[:, None])


def principal(m):
    v = m[3:5]/m[0] - (m[1:3]/m[0])**2
    cross = m[5]/m[0] - (m[1]*m[2])/m[0]**2
    c = np.array([[v[0],cross],[cross,v[1]]])
    vals, vecs = np.linalg.eigh(c)
    return (2*np.sqrt(vals[1]), 2*np.sqrt(vals[0]),
            (np.degrees(np.arctan2(vecs[1,1],vecs[0,1]))+90)%180-90)


@dataclass
class Group:
    name: str
    samples: np.ndarray
    weight: float

    @property
    def n(self):
        return len(self.samples)

    @property
    def mean(self):
        return self.weight*self.samples.mean(axis=0)

    def covariance(self, region):
        return self.weight**2*np.cov(self.samples[:,region,:], rowvar=False, ddof=1)/self.n


def valid_blocks(kind, ident, groups, blocks):
    rows = []
    for g in range(1,groups+1):
        group = []
        for k in range(1,blocks+1):
            path = RAW / f"{kind}_{ident}_{g}_{k:02d}.mat"
            if not path.is_file():
                return None
            r = mat(path)["row"]
            assert (r["kind"], r["j"], r["group"], r["block"]) == (kind,ident,g,k)
            assert abs(r["closure"]) < 1e-10
            assert abs(r["mom"][0,0]-r["power_w"][0])<1e-16
            if kind=="paired":
                assert abs(r["static_closure"]) < 1e-10
            group.append(r)
        rows.append(group)
    assert len({r["seed"] for group in rows for r in group})==groups*blocks
    return rows


def group_values(rows, fn):
    return np.stack([np.mean([fn(r) for r in block],axis=0) for block in rows])


def total_cpu(rows, key):
    return sum(r[key] for group in rows for r in group)


def statistic(base, groups, region):
    m = base[region] + sum((g.mean[region] for g in groups), np.zeros(6))
    w, grad = widths(m)
    covs = np.stack([g.covariance(region) for g in groups])
    var = np.einsum("qi,bij,qj->bq", grad, covs, grad)
    var = np.maximum(0,var)
    # Omit independent groups one at a time within each covariance component.
    jk_var = np.zeros(2)
    estimated_bias = np.zeros(2)
    for g in groups:
        loo = m + g.weight * (g.samples[:,region,:].mean(0)-g.samples[:,region,:])/(g.n-1)
        loo_w = np.stack([widths(part)[0] for part in loo])
        jk_var += (g.n-1)/g.n*np.sum((loo_w-loo_w.mean(axis=0))**2,axis=0)
        estimated_bias += (g.n-1)*(loo_w.mean(0)-w)
    h = np.maximum(1e-18,np.abs(m)*1e-5)
    numer = np.column_stack([(widths(m+np.eye(6)[k]*h[k])[0]-widths(m-np.eye(6)[k]*h[k])[0])/(2*h[k])
                             for k in range(6)])
    np.testing.assert_allclose(numer,grad,rtol=3e-4,atol=2e-8)
    return dict(m=m,w=w,grad=grad,parts=var,cov=covs.sum(0), cov_parts=covs,
                dof=np.array([g.n-1 for g in groups]),jk=np.sqrt(jk_var),
                bias=estimated_bias, numeric_gradient=numer)


def exam_one(base, cases, j, region, meta, covariance):
    region_label = ("全窗","中心")[region]
    stats = {name:statistic(base,groups,region) for name,(groups,_) in cases.items()}
    ref=stats.get("直接768k")
    output=[]
    for name,s in stats.items():
        covariance[f"s{j}_{region}_{list(cases).index(name)}"] = s
        variance=s["parts"].sum(0)
        for i,axis in enumerate("xy"):
            w=s["w"][i]
            rse=100*np.sqrt(variance[i])/w
            pct=lo=hi=dfs=np.nan
            equivalent=False
            # The 256k prefix and 768k use common blocks, so compare only independent candidates.
            if ref is not None and name in ("直接16k","配对16k","配对65k"):
                wr=ref["w"][i]
                pct=100*(w/wr-1)
                terms=np.r_[s["parts"][:,i]/wr**2, ref["parts"][:,i]*(w/wr**2)**2]
                degrees=np.r_[s["dof"],ref["dof"]]
                dfs=terms.sum()**2/np.sum(terms**2/degrees)
                half=100*student.ppf(.975,dfs)*np.sqrt(terms.sum())
                lo,hi=pct-half,pct+half
                ref_rse=100*np.sqrt(ref["parts"][:,i].sum())/wr
                equivalent=lo>=-2 and hi<=2 and ref_rse<=1
            cpu=cases[name][1]
            major,minor,angle=principal(s["m"])
            output.append(dict(snapshot=j,seed=meta["p"]["wave_seed"],frame=meta["frame"],t_s=meta["t"],
                               region=region_label,method=name,axis=axis,width_mm=1000*w,rse_pct=rse,
                               jackknife_rse_pct=100*s["jk"][i]/w,jackknife_bias_pct=100*s["bias"][i]/w,
                               delta_pct=pct,lo95_pct=lo,hi95_pct=hi,dof=dfs,
                               pass_rse=bool(rse<=2),equivalent=bool(equivalent),
                               cpu_s=cpu,relative_variance_times_cpu=(rse/100)**2*cpu,
                               major_width_mm=1000*major,minor_width_mm=1000*minor,azimuth_deg=angle))
    return output


def evaluate():
    old_maps=mat(OLD/"静态参考功率和种子图.mat")["reference_seed_maps"]
    results=[]; diagnostics=[]; cov={}; state=[]
    for entry in PROTOCOL["snapshots"]:
        j=entry["id"]
        snapshot=RAW/f"snapshot{j}.mat"
        if not snapshot.is_file():
            continue
        meta=mat(snapshot)
        assert (meta["p"]["wave_seed"],meta["frame"])==(entry["wave"],entry["frame"])
        x=meta["x_m"]
        base=power_moments(meta["ballistic"],x)
        old_static=np.stack([power_moments(a,x) for a in old_maps])
        fresh_static=valid_blocks("static",0,5,4)
        if fresh_static is None:
            static=[Group("历史静态",old_static,1.)]
        else:
            total=3*768000+5*4*128000
            static=[Group("历史静态",old_static,3*768000/total),
                    Group("新静态",group_values(fresh_static,lambda r:r["mom"]),5*4*128000/total)]
        bands={}
        light=valid_blocks("paired",j,6,4)
        ref8=valid_blocks("reference",j,2,8)
        ref24=valid_blocks("reference",j,2,24)
        if light:
            first=[[g[0]] for g in light]
            d16=group_values(first,lambda r:r["mom"])
            z16=group_values(first,lambda r:r["mom"]-r["static_mom"])
            za=group_values(light,lambda r:r["mom"]-r["static_mom"])
            cpu16=total_cpu(first,"cpu_dynamic")
            bands["直接16k"]=([Group("直接16k",d16,1.)],cpu16)
            bands["配对16k"]=(static+[Group("配对16k",z16,1.)],cpu16+total_cpu(first,"cpu_static"))
            bands["配对65k"]=(static+[Group("配对65k",za,1.)],total_cpu(light,"cpu_dynamic")+total_cpu(light,"cpu_static"))
            cov[f"s{j}_repeats"]={"direct16":d16,"pairs16":z16,"pairs65":za}
            # Shape coverage is reported against the same optical reference.
            c=base[0,1:3]/base[0,0]
            maj,mn,ang=principal(base[0])
            diagnostics.append(dict(snapshot=j,seed=entry["wave"],frame=entry["frame"],
                 centroid_offset_mm=1000*np.linalg.norm(c),ballistic_major_width_mm=1000*maj,
                 ballistic_minor_width_mm=1000*mn,ballistic_axis_ratio=maj/mn,azimuth_deg=ang))
        for ref, label in ((ref8,"直接256k"),(ref24,"直接768k")):
            if ref:
                independent=np.stack([r["mom"] for group in ref for r in group])
                bands[label]=([Group(label,independent,1.)],total_cpu(ref,"cpu_dynamic"))
        if bands:
            for region in range(2):
                results.extend(exam_one(base,bands,j,region,meta,cov))
        state.append(dict(snapshot=j,low=light is not None,ref256=ref8 is not None,ref768=ref24 is not None))
    csv_to("宽度估计与独立参考.csv",results)
    csv_to("光学漂移与畸变覆盖.csv",diagnostics)
    if cov:
        savemat(OUT/"功率矩与完整协方差.mat",cov,do_compression=True)
    checks=[r for r in results if r["method"]=="配对65k" and r["region"]=="全窗"]
    complete=len(state)==6 and all(all(row[k] for k in ("low","ref256","ref768")) for row in state) and fresh_static is not None
    gate=complete and len(checks)==12 and all(r["pass_rse"] and r["equivalent"] for r in checks)
    verdict=dict(complete=complete,passed=gate,snapshots=state,
                 axes_rse_pass=sum(r["pass_rse"] for r in checks),
                 axes_equivalent=sum(r["equivalent"] for r in checks),
                 new_static_complete=fresh_static is not None if state else False)
    (OUT/"验收判定.json").write_text(json.dumps(verdict,ensure_ascii=False,indent=2),encoding="utf-8")
    print(json.dumps(verdict,ensure_ascii=False))


if __name__=="__main__":
    evaluate()

