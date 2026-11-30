% fx_dev1: probe uncertain behaviours before writing fixture script
cfgM1 = struct('method',"M1",'config_id',"M1_base",'border_pixels',8,'noise_sd_factor',4, ...
    'peak_fraction',0.06,'roi_radius',9,'fit_max_iter',200,'fit_max_fun_evals',800, ...
    'fit_width_init_px',2.0,'fit_abs_param_limit',6.0,'fixed_col0',71.5,'fixed_row0',71.5);
cfgM2 = cfgM1; cfgM2.method = "M2"; cfgM2.config_id = "M2_base";
cfgM3 = cfgM1; cfgM3.method = "M3"; cfgM3.config_id = "M3_base";
pitch_mm = 1/6;
S = 144;
[cc, rr] = meshgrid(0:S-1, 0:S-1);
makeSynth = @(colc, rowc, sc, sr, amp, bg) bg + amp*exp(-((cc-colc).^2)/(2*sc^2) - ((rr-rowc).^2)/(2*sr^2));
truthList = [37.4 91.7; 40.2 30.4; 120.8 30.4; 40.2 110.6; 120.8 110.6];
for i = 1:size(truthList,1)
    colc = truthList(i,1); rowc = truthList(i,2);
    img = makeSynth(colc, rowc, 1.8, 2.6, 500, 12);
    for cfg = {cfgM1, cfgM2, cfgM3}
        c = cfg{1};
        [pred, diag] = lsb_localize(img, c);
        fprintf('%s truth=(%.2f,%.2f) valid=%d pred=(%.6f,%.6f) dx=%.6f dy=%.6f reason=%s bg=%.6f sd=%.6f thr=%.6f peak=%.3f\n', ...
            c.method, colc, rowc, pred.valid, pred.col0, pred.row0, pred.col0-colc, pred.row0-rowc, pred.failure_reason, ...
            diag.background_e, diag.border_noise_sd_e, diag.threshold_e, diag.peak_e);
        if c.method == "M3"
            fprintf('   M3 widths col=%.6f row=%.6f exit=%d evals=%d iters=%d\n', diag.fit_width_col_px, diag.fit_width_row_px, diag.fit_exitflag, diag.fit_fun_evals, diag.fit_iterations);
        end
    end
end
% forced non-convergence
img = makeSynth(71.4, 74.2, 1.8, 2.6, 500, 12);
cfgBad = cfgM3; cfgBad.fit_max_iter = 1; cfgBad.fit_max_fun_evals = 2;
[pred, diag] = lsb_localize(img, cfgBad);
fprintf('forced nonconv: valid=%d reason=%s exitflag=%d evals=%d\n', pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_fun_evals);
% saturated tiny limits
for lim = [0.2 0.05 0.02]
    cfgT = cfgM3; cfgT.fit_abs_param_limit = lim;
    [pred, diag] = lsb_localize(img, cfgT);
    fprintf('lim=%.2f: valid=%d reason=%s exit=%d sat=%d p? widths=(%.3f,%.3f)\n', lim, pred.valid, pred.failure_reason, diag.fit_exitflag, diag.fit_param_saturated, diag.fit_width_col_px, diag.fit_width_row_px);
end
% edge spot scan for invalid_center
fprintf('--- edge scan ---\n');
for sc = [1.6 2.2 3.0]
    for off = [-3.0 -2.0 -1.0 -0.5 -0.2 0.2 0.5]
        img = makeSynth(off, 71.5, sc, sc, 500, 12);
        [pred, diag] = lsb_localize(img, cfgM3);
        fprintf('sc=%.1f colc=%.2f valid=%d reason=%s pred=(%.3f,%.3f) roi_clip=%d roi=[%d %d]x[%d %d] exit=%d widths=(%.2f,%.2f)\n', ...
            sc, off, pred.valid, pred.failure_reason, pred.col0, pred.row0, diag.roi_clipped, diag.roi_rows(1), diag.roi_rows(2), diag.roi_cols(1), diag.roi_cols(2), diag.fit_exitflag, diag.fit_width_col_px, diag.fit_width_row_px);
    end
end
