% fx_dev2: dark field, natural invalid_center scan, compatibility with uwld_localize
cfgM1 = struct('method',"M1",'config_id',"M1_base",'border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'roi_radius',9,'fit_max_iter',200,'fit_max_fun_evals',800, ...
    'fit_width_init_px',2.0,'fit_abs_param_limit',6.0,'fixed_col0',71.5,'fixed_row0',71.5);
cfgM2 = cfgM1; cfgM2.method = "M2"; cfgM2.config_id = "M2_base";
cfgM3 = cfgM1; cfgM3.method = "M3"; cfgM3.config_id = "M3_base";
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
makeSynth = @(colc, rowc, sc, sr, amp, bg) bg + amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2));

% --- half-pixel phase with tight param limit ---
img = makeSynth(71.5, 71.5, 2.0, 2.0, 500, 12);
for lim = [0.2 0.1 0.06 0.05 0.04]
    cfgT = cfgM3; cfgT.fit_abs_param_limit = lim;
    [pred, diag] = lsb_localize(img, cfgT);
    fprintf('tight lim=%.3f: valid=%d reason=%s exit=%d widths=(%.6f,%.6f)\n', lim, pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px);
end
% --- natural invalid_center scan: wide sigma, spot outside image ---
fprintf('--- wide/outside scan ---\n');
reasons = strings(0,1);
for sc = [2.0 4.0 8.0 12.0]
    for off = [-30 -20 -12 -8 -5 -3 -1]
        img = makeSynth(off, 71.5, sc, sc, 500, 12);
        [pred, diag] = lsb_localize(img, cfgM3);
        reasons(end+1,1) = pred.failure_reason;
        fprintf('sc=%4.1f colc=%6.1f valid=%d reason=%-18s pred=(%8.3f,%7.3f) clip=%d roiCols=[%d %d] exit=%d widths=(%.2f,%.2f)\n', ...
            sc, off, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.roi_clipped, diag.roi_cols(1), diag.roi_cols(2), diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px);
    end
end
fprintf('reasons seen: %s\n', strjoin(unique(reasons), ', '));

% --- dark field ---
fprintf('--- dark field 100 frames ---\n');
stream = RandStream('mrg32k3a','Seed',650671);
counts = struct('M1',0,'M2',0,'M3',0);
fails = struct('M1',strings(0,1),'M2',strings(0,1),'M3',strings(0,1));
for f = 1:100
    img = 12 + 4*randn(stream,S,S);
    for k = 1:3
        cfgs = {cfgM1, cfgM2, cfgM3}; c = cfgs{k};
        [pred, diag] = lsb_localize(img, c);
        m = char(c.method);
        if pred.valid, counts.(m) = counts.(m) + 1; else fails.(m)(end+1,1) = pred.failure_reason; end
        if f <= 3
            fprintf('f%d %s valid=%d thr=%.3f bg=%.3f sd=%.3f\n', f, m, pred.valid, diag.threshold_e, diag.background_e, diag.border_noise_sd_e);
        end
    end
end
for k = 1:3
    m = char({cfgM1,cfgM2,cfgM3}{k}.method);
    fprintf('%s dark false alarms = %d/100\n', m, counts.(m));
    if ~isempty(fails.(m)), fprintf('   fail reasons: %s\n', strjoin(unique(fails.(m)), ', ')); end
end

% --- compatibility with uwld_localize ---
fprintf('--- compatibility ---\n');
pitch = 1/6000;
x = ((1:144)-72.5)*pitch;
mv = matfile('E:/UWLD/数据集/UWLD-Sim-v0.1/sequences/L6_seed638000.mat');
cw = mv.clean_w;
specs = struct();
specs(1).name = 'synth_center'; specs(1).img = makeSynth(68.3, 74.6, 2.1, 2.4, 9.7e-7, 0);
specs(2).name = 'synth_medium'; specs(2).img = makeSynth(50.7, 90.2, 1.9, 2.6, 9.7e-6, 0);
specs(3).name = 'synth_stressbg'; specs(3).img = makeSynth(68.3, 74.6, 2.1, 2.4, 9.7e-7, 0) + ...
    4e-8 + 2.5e-9*(cc-71.5) + 1.5e-9*(rr-71.5);
specs(4).name = 'train_clean_w_f001'; specs(4).img = cw(:,:,1);
for i = 1:numel(specs)
    for dose = ["high","medium","low"]
        cfgProd = struct('noise_enabled',false,'dose',dose);
        out = uwld_localize(specs(i).img, x, cfgProd, 1);
        est = out.estimates_m(2,:);
        colP = est(1)/pitch + 71.5; rowP = est(2)/pitch + 71.5;
        [p1, d1] = lsb_localize(out.image_e, cfgM1);
        [p1s, d1s] = lsb_localize(double(single(out.image_e)), cfgM1);
        fprintf('%s/%s: prod_valid=%d lsb_valid=%d colP=%.9f rowP=%.9f pred=(%.9f,%.9f) dcol=%.3e drow=%.3e dBG=%.3e dTHR=%.3e single_dcol=%.3e single_drow=%.3e single_dTHR=%.3e single_valid=%d\n', ...
            specs(i).name, dose, all(isfinite(est)), p1.valid, colP, rowP, p1.col0, p1.row0, p1.col0-colP, p1.row0-rowP, d1.background_e-out.background_e, d1.threshold_e-out.threshold_e, ...
            p1s.col0-p1.col0, p1s.row0-p1.row0, d1s.threshold_e-d1.threshold_e, p1s.valid);
        if i == 1 && dose == "high"
            fprintf('   prod bg=%.9f thr=%.9f sd=%.9f | lsb bg=%.9f thr=%.9f sd=%.9f\n', out.background_e, out.threshold_e, out.border_noise_sd_e, d1.background_e, d1.threshold_e, d1.border_noise_sd_e);
            fprintf('   out.error_px(2)=%.9f ; my err from truth=%.9f\n', out.error_px(2), hypot(p1.col0-71.5, p1.row0-71.5));
        end
    end
end
