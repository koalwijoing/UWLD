"""Check archived weights, collision partition and physical settings."""
from u4_analysis import ROOT, OLD, readmat
import json
import numpy as np

files=(sorted((OLD/"原始分批").glob("family*_block*.mat")) +
       sorted((OLD/"权重与分区").glob("region_all_*.mat")) +
       sorted((OLD/"权重与分区").glob("region_confirm_*.mat")) +
       sorted((ROOT/"偏差审查").glob("confirm_*.mat")))
reference=readmat(files[0])["batch"]["config"]
keys=("distance_m","wavelength_m","input_w","waist_m","absorption","scattering","water_index",
      "grid","window_m","layers","fov_deg","main_radius_m","comparison_radius_m","particle_n","particle_k",
      "diameter_m","turbulence_spectrum","wave_seed","subharmonic_levels","velocity_mode")
max_energy=0.; max_condition=0.; N=0; max_weight_ratio=0.
for f in files:
    d=readmat(f);batch=d["batch"]; p=batch["config"]
    for k in keys: np.testing.assert_array_equal(p[k],reference[k])
    r=d.get("r",d.get("result"))
    N+=int(batch["N"])
    assert np.all(np.isin(r["status"],[1,2]))
    assert np.all(r["position_m"][r["status"]==1,2]==p["distance_m"])
    assert np.all(r["position_m"][r["status"]==2,2]==0.)
    seen=r["is_terminal_last_collision"].astype(bool)
    assert not np.any(r["analog_score_w"][seen])
    np.testing.assert_allclose(r["conditional_score_w"]+r["analog_score_w"],r["score_w"],atol=1e-21)
    assert np.count_nonzero(r["conditional_score_w"][r["order"]==0])==0
    assert np.count_nonzero(r["analog_score_w"][r["order"]==0])==0
    if f.name.startswith(("region_all","region_confirm","confirm_")):
        assert not np.any(r["analog_score_w"])
    analog=r["analog_score_w"].max(1)>0
    assert np.all(r["direction"][analog,2]>=np.cos(np.pi*p["fov_deg"]/180)-1e-14)
    top=r["strongest_conditional"]
    positive=top[:,:,0]>0
    p_q=top[:,:,1][positive]/top[:,:,2][positive]
    if p_q.size:
        is_full=f.name.startswith(("region_all","region_confirm","confirm_"))
        bound=1/(.15 if is_full else .20)
        assert max(p_q)<=bound+1e-10
        max_weight_ratio=max(max_weight_ratio,p_q.max())
    max_energy=max(max_energy,abs(r["closure_rel"]))
    max_condition=max(max_condition,abs(r["map_w"].sum()-r["score_w"][:,0].sum()))
obj=dict(comparison_file_count=len(files),parents=N,matched_config_fields=keys,
         closure_rel_max=max_energy,map_power_residual_w=max_condition,max_candidate_p_over_q=max_weight_ratio)
(ROOT/"偏差审查"/"源码与原始计分核验.json").write_text(json.dumps(obj,indent=2),encoding="utf-8")
print("PASS physical configuration, exit/FOV, analog-conditional partition and weight bound",N)

