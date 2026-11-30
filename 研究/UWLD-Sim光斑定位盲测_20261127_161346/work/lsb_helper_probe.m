function lsb_helper_probe(root)
if nargin<1, root=pwd; end
addpath(root,'-begin');
ds='E:\UWLD\数据集\UWLD-Sim-v0.1';
mf = matfile(fullfile(ds,'sequences','L6_seed638000.mat'));
L = readtable(fullfile(ds,'labels.csv'),'TextType','string','Encoding','UTF-8');
sub = L(L.level==6 & L.wave_seed==638000,:);
base = struct('method','M1','config_id','probe','border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'roi_radius',6,'fit_max_iter',400,'fit_max_fun_evals',900, ...
    'fit_width_init_px',0,'fit_abs_param_limit',0);
R = table();
frames = 1:5:100;
for f = frames
  for d = 1:3
    img = double(mf.camera_e(:,:,f,d));
    truth = [sub.truth_col0(sub.frame0==f-1), sub.truth_row0(sub.frame0==f-1)];
    for variant = ["M1","M2","M3r6","M3r9"]
      cfg = base;
      switch variant
        case "M1", cfg.method='M1';
        case "M2", cfg.method='M2'; cfg.config_id='M2_f06';
        case "M3r6", cfg.method='M3'; cfg.roi_radius=6; cfg.config_id='M3_r6';
        case "M3r9", cfg.method='M3'; cfg.roi_radius=9; cfg.config_id='M3_r9';
      end
      t0=tic; [pred,diag]=lsb_localize(img,cfg); tm=toc(t0)*1000;
      err = NaN; if pred.valid, err=hypot(pred.col0-truth(1),pred.row0-truth(2)); end
      R=[R; table(string(variant),d,f,pred.valid,pred.failure_reason,diag.fit_exitflag,diag.fit_fun_evals,err,tm, ...
        'VariableNames',{'variant','dose','frame1','valid','reason','exitflag','fun','err_px','runtime_ms'})]; %#ok<AGROW>
    end
  end
end
writetable(R,fullfile(root,'work','helper_probe.csv'),'Encoding','UTF-8');
for variant = ["M1","M2","M3r6","M3r9"]
  s = R(R.variant==variant,:);
  fprintf('VAR %-5s valid=%d/%d med_err=%.4f med_t=%.2f\n',variant,nnz(s.valid),height(s),median(s.err_px(s.valid)),median(s.runtime_ms));
  for d=1:3
    s2=s(s.dose==d,:); fprintf('  dose%d valid=%d/%d med_err=%.4f reasons=%s\n',d,nnz(s2.valid),height(s2),median(s2.err_px(s2.valid)),strjoin(unique(s2.reason(~s2.valid)),','));
  end
end
fprintf('HELPER_PROBE_OK\n');
end
